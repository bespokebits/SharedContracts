// SPDX-License-Identifier: Apache-2.0
import Foundation
import ServerSentEvents
import Testing

@Test func productionFeedFramesAtEverySplit() throws {
    struct Fixture: Decodable {
        struct Event: Decodable {
            let event: String
            let data: [String: String]
        }
        struct Limits: Decodable { let retryMilliseconds: Int }
        let stream: String
        let events: [Event]
        let limits: Limits
    }
    let url = try #require(Bundle.module.url(forResource: "rich-feed-events", withExtension: "json",
                                            subdirectory: "Fixtures"))
    let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
    var expected: [ServerSentEvent] = [.retry(milliseconds: fixture.limits.retryMilliseconds)]
    for event in fixture.events {
        let payload = try JSONEncoder().encode(event.data)
        expected.append(.event(name: event.event, data: String(decoding: payload, as: UTF8.self)))
    }
    expected.append(.comment("keepalive"))
    let bytes = Array(fixture.stream.utf8)
    for split in 0...bytes.count {
        var parser = ServerSentEventParser()
        var events = try parser.push(bytes[..<split])
        events += try parser.push(bytes[split...])
        #expect(events == expected)
    }
}

@Test func fragmentedBytesAndFrameBoundaries() throws {
    var parser = ServerSentEventParser()
    let stream = "\u{feff}event: update\r\nid: 13\rdata:  🗓\n:ping\ndata\r\ndata: last\r\r" +
        "event: lost\n\ndata:\n\nretry: 00047\nretry: -1\nretry: +1\nretry: １\nretry:\n" +
        "retry: 999999999999999999999999999999\nunknown\n\ndata: incomplete\n"
    var events: [ServerSentEvent] = []
    for byte in stream.utf8 {
        if let event = try parser.push(byte: byte) { events.append(event) }
    }
    #expect(events == [.comment("ping"), .event(name: "update", data: " 🗓\n\nlast"),
                       .event(name: "message", data: ""), .retry(milliseconds: 47)])
}

@Test func refusesUnterminatedLinesAndAggregateOverflow() throws {
    var parser = ServerSentEventParser()
    #expect(throws: ServerSentEventParser.TooLong.self) {
        try parser.push(repeatElement(UInt8(97), count: ServerSentEventParser.maxBytes + 1))
    }
    var aggregate = ServerSentEventParser(maxFrameBytes: 4)
    #expect(try aggregate.push("data:é\ndata:a\n\n".utf8) == [.event(name: "message", data: "é\na")])
    #expect(throws: ServerSentEventParser.TooLong.self) {
        try aggregate.push("data:é\ndata:ab\n".utf8)
    }
}

@Test func syncReaderDropsOnlyTheBadFrame() {
    for ending in ["\n", "\r\n", "\r"] {
        var parser = SSEStreamParser(maxLineBytes: 10, maxFrameBytes: 4)
        let lines = [": keep", "retry: 5", "data: ok", "", "data: 12345", "data: no", "",
                     "data: abc", "data: def", "data: no", "", "data: x", "", "data: cut", ""]
        let data = parser.feed(lines.joined(separator: ending).utf8)
        #expect(data == ["ok", "x"])
    }
}
