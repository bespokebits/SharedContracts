// SPDX-License-Identifier: Apache-2.0

public enum ServerSentEvent: Equatable, Sendable {
    case event(name: String, data: String)
    case comment(String)
    case retry(milliseconds: Int)
}

/// Incremental feed reader. Start a new parser on each connection. A partial
/// final event is never dispatched. On TooLong, discard the connection.
public struct ServerSentEventParser: Sendable {
    public struct TooLong: Error {}
    public static let maxBytes = 64 * 1024

    private let lineLimit: Int
    private let dataLimit: Int
    private var line: [UInt8] = []
    private var data: [UInt8] = []
    private var hasData = false
    private var name = ""
    private var firstLine = true
    private var afterCR = false
    private var discarding = false
    private var nonEmptyLine = false

    public init(maxLineBytes: Int = Self.maxBytes, maxFrameBytes: Int = Self.maxBytes) {
        lineLimit = max(1, maxLineBytes)
        dataLimit = max(1, maxFrameBytes)
    }

    public mutating func push(_ bytes: some Sequence<UInt8>) throws -> [ServerSentEvent] {
        var output: [ServerSentEvent] = []
        for byte in bytes {
            if let event = try push(byte: byte) { output.append(event) }
        }
        return output
    }

    public mutating func push(byte: UInt8) throws -> ServerSentEvent? {
        let skip = afterCR && byte == 10
        afterCR = byte == 13
        if skip { return nil }

        if byte != 10 && byte != 13 {
            nonEmptyLine = true
            guard !discarding else { return nil }
            guard line.count < lineLimit else { try overflow() }
            line.append(byte)
            return nil
        }

        defer {
            firstLine = false
            nonEmptyLine = false
            line.removeAll(keepingCapacity: true)
        }
        if discarding {
            if !nonEmptyLine { discarding = false }
            return nil
        }
        var field = line[...]
        if firstLine && field.starts(with: [0xef, 0xbb, 0xbf]) { field = field.dropFirst(3) }
        if field.isEmpty {
            defer { resetEvent() }
            guard hasData else { return nil }
            return .event(name: name.isEmpty ? "message" : name, data: String(decoding: data, as: UTF8.self))
        }

        let delimiter = field.firstIndex(of: 58) ?? field.endIndex
        var value = field[delimiter...].dropFirst()
        if value.first == 32 { value = value.dropFirst() }
        switch String(decoding: field[..<delimiter], as: UTF8.self) {
        case "":
            return .comment(String(decoding: value, as: UTF8.self))
        case "retry":
            if value.allSatisfy({ (48...57).contains($0) }),
               let delay = Int(String(decoding: value, as: UTF8.self)) {
                return .retry(milliseconds: delay)
            }
        case "event":
            name = String(decoding: value, as: UTF8.self)
        case "data":
            guard value.count + (hasData ? 1 : 0) <= dataLimit - data.count else { try overflow() }
            if hasData { data.append(10) }
            data.append(contentsOf: value)
            hasData = true
        default:
            break
        }
        return nil
    }

    private mutating func resetEvent() {
        name = ""
        data.removeAll(keepingCapacity: true)
        hasData = false
    }

    private mutating func overflow() throws -> Never {
        resetEvent()
        line.removeAll()
        discarding = true
        throw TooLong()
    }
}

/// Data-only reader for the sync stream. Drop the entire oversized event
/// through its blank line, then resume at the next frame.
public struct SSEStreamParser: Sendable {
    private var parser: ServerSentEventParser

    public init(maxLineBytes: Int = 64 * 1024, maxFrameBytes: Int = 1024 * 1024) {
        parser = ServerSentEventParser(maxLineBytes: maxLineBytes, maxFrameBytes: maxFrameBytes)
    }

    public mutating func feed(byte: UInt8) -> String? {
        guard case let .event(_, data) = try? parser.push(byte: byte) else { return nil }
        return data
    }

    public mutating func feed(_ chunk: some Sequence<UInt8>) -> [String] {
        chunk.compactMap { feed(byte: $0) }
    }
}
