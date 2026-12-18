// SPDX-License-Identifier: Apache-2.0
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// The shared lookup and address policy. A name alone never authorizes a
/// connection. Check every answer and pin the socket to a checked address.
public enum PublicAddress {
    private static let local = ["localhost", "local", "localdomain", "internal", "intranet",
                                "lan", "home.arpa", "test", "invalid"]

    public static func isPublicName(_ host: String) -> Bool {
        guard host.wholeMatch(of: /[a-zA-Z0-9_.-]+/) != nil else { return false }
        let name = (host.hasSuffix(".") ? String(host.dropLast()) : host).lowercased()
        let labels = name.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, !labels.contains(""), let first = labels.last?.first,
              first.isLetter else { return false }
        return !local.contains { name == $0 || name.hasSuffix("." + $0) }
    }

    /// Return network-order bytes for a bare literal. Never trim or resolve.
    public static func parse(_ literal: String) -> [UInt8]? {
        guard (1...45).contains(literal.utf8.count),
              literal.wholeMatch(of: /[0-9A-Fa-f:.]+/) != nil else { return nil }
        // Some platforms accept ambiguous leading zeros in a dotted tail.
        if literal.contains(".") {
            let tail = literal.suffix(from: literal.lastIndex(of: ":").map { literal.index(after: $0) } ?? literal.startIndex)
            let octets = tail.split(separator: ".", omittingEmptySubsequences: false)
            guard octets.count == 4, octets.allSatisfy({ UInt8($0).map(String.init) == String($0) }) else { return nil }
        }
        let ipv6 = literal.contains(":")
        var bytes = [UInt8](repeating: 0, count: ipv6 ? 16 : 4)
        let parsed = literal.withCString { inet_pton(ipv6 ? AF_INET6 : AF_INET, $0, &bytes) }
        return parsed == 1 ? bytes : nil
    }

    public static func isPublic(_ bytes: [UInt8]) -> Bool {
        switch bytes.count {
        case 4:
            switch (bytes[0], bytes[1], bytes[2]) {
            case (0, _, _), (10, _, _), (100, 64...127, _), (127, _, _),
                 (169, 254, _), (172, 16...31, _), (192, 0, 0), (192, 0, 2),
                 (192, 168, _), (198, 18...19, _), (198, 51, 100), (203, 0, 113),
                 (224..., _, _):
                return false
            default:
                return true
            }
        case 16:
            // Only IPv4-mapped and well-known NAT64 /96 have a fixed tail.
            // Local-use NAT64 is outside 2000::/3 and has no known mapping.
            if bytes.starts(with: [0,0,0,0,0,0,0,0,0,0,255,255]) ||
                bytes.starts(with: [0,0x64,0xff,0x9b,0,0,0,0,0,0,0,0]) {
                return isPublic(Array(bytes.suffix(4)))
            }
            guard (0x20...0x3f).contains(bytes[0]) else { return false }
            switch (bytes[0], bytes[1], bytes[2], bytes[3]) {
            case (0x20, 0x01, 0...1, _), (0x20, 0x01, 0x0d, 0xb8),
                 (0x20, 0x02, _, _), (0x3f, 0xff, 0...15, _):
                return false
            default:
                return true
            }
        default:
            return false
        }
    }

    /// Reject the complete answer set if any entry is missing, malformed or private.
    public static func checkedAnswers(_ literals: [String]) -> [[UInt8]]? {
        guard !literals.isEmpty else { return nil }
        var answers: [[UInt8]] = []
        for literal in literals {
            guard let bytes = parse(literal), isPublic(bytes) else { return nil }
            answers.append(bytes)
        }
        return answers
    }
}
