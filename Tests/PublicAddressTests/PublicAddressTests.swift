// SPDX-License-Identifier: Apache-2.0
import Foundation
import PublicAddress
import Testing

private struct Contract: Decodable {
    struct Cases: Decodable {
        let allow: [String]
        let deny: [String]
    }
    let names: Cases
    let addresses: Cases
}

@Test func exampleLookups() throws {
    let url = try #require(Bundle.module.url(forResource: "v1", withExtension: "json", subdirectory: "Fixtures"))
    let fixture = try JSONDecoder().decode(Contract.self, from: Data(contentsOf: url))
    for allowed in [true, false] {
        for name in allowed ? fixture.names.allow : fixture.names.deny {
            #expect(PublicAddress.isPublicName(name) == allowed)
        }
        for address in allowed ? fixture.addresses.allow : fixture.addresses.deny {
            let bytes = try #require(PublicAddress.parse(address))
            #expect(PublicAddress.isPublic(bytes) == allowed)
        }
    }
}

// Check each second octet for the private, shared and link-local prefixes.
// The mapped and well-known translation forms must give the same result.
@Test func networkBoundaries() {
    for (first, excluded) in [(10, 0...255), (100, 64...127), (169, 254...254),
                              (172, 16...31), (192, 168...168)] {
        for second in 0...255 {
            let bytes: [UInt8] = [UInt8(first), UInt8(second), 30, 1]
            let allowed = !excluded.contains(second)
            #expect(PublicAddress.isPublic(bytes) == allowed)
            #expect(PublicAddress.isPublic(Array(repeating: 0, count: 10) + [255, 255] + bytes) == allowed)
            #expect(PublicAddress.isPublic([0, 100, 255, 155] + Array(repeating: 0, count: 8) + bytes) == allowed)
        }
    }
}

@Test func noAmbiguousLiterals() {
    for input in ["", "example.org", "1.2.3", "01.1.1.1", "0x1010101", "1.1.1.1:80",
                  "1.1.1.1\n", "1.1.1.1\0suffix", "[2001:200::1]", "2001:200::1%en0",
                  "2001::1::2", "::ffff:01.1.1.1", "2001:200::1\0", "1.1.1.１"] {
        #expect(PublicAddress.parse(input) == nil)
    }
    for count in [0, 3, 5, 15, 17] {
        #expect(!PublicAddress.isPublic(Array(repeating: 1, count: count)))
    }
    #expect(!PublicAddress.isPublicName("example.org\0.invalid"))
    #expect(!PublicAddress.isPublicName("example.org\n"))
}

@Test func mixedAnswersFailAsAUnit() {
    #expect(PublicAddress.checkedAnswers([]) == nil)
    for rejected in ["127.0.0.1", "192.0.2.1", "64:ff9b:1:abcd::1.1.1.1", "bad", "2001:200::1%en0"] {
        #expect(PublicAddress.checkedAnswers(["1.1.1.1", rejected]) == nil)
        #expect(PublicAddress.checkedAnswers([rejected, "1.1.1.1"]) == nil)
    }
    let result = PublicAddress.checkedAnswers(["1.1.1.1", "2001:200::1"])
    #expect(result == [[1, 1, 1, 1], [32, 1, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1]])
}
