// SPDX-License-Identifier: Apache-2.0
import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif

/// An RFC 7636 S256 proof for one authorization attempt. Send the challenge
/// at authorization and keep the verifier private until code exchange.
public struct PKCE: Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    public enum Invalid: Error { case verifier, digest, entropy }
    public let verifier: String
    public let challenge: String
    public var description: String { "PKCE(redacted)" }
    public var debugDescription: String { description }

    /// Supply a trusted SHA-256 implementation on platforms without CryptoKit.
    public init(verifier: String, sha256: (Data) throws -> Data) throws {
        guard (43...128).contains(verifier.utf8.count),
              verifier.wholeMatch(of: /[a-zA-Z0-9._~-]+/) != nil else { throw Invalid.verifier }
        let digest = try sha256(Data(verifier.utf8))
        guard digest.count == 32 else { throw Invalid.digest }
        self.verifier = verifier
        challenge = Self.encode(digest)
    }

    /// The caller must supply 32 fresh cryptographically random bytes.
    public init(entropy: Data, sha256: (Data) throws -> Data) throws {
        guard entropy.count == 32 else { throw Invalid.entropy }
        try self.init(verifier: Self.encode(entropy), sha256: sha256)
    }

    private static func encode(_ bytes: Data) -> String {
        bytes.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    #if canImport(CryptoKit)
    public init(verifier: String) throws {
        try self.init(verifier: verifier) { Data(SHA256.hash(data: $0)) }
    }

    public init() throws {
        var random = SystemRandomNumberGenerator()
        let bytes = Data((0..<32).map { _ in UInt8.random(in: .min ... .max, using: &random) })
        try self.init(verifier: Self.encode(bytes))
    }
    #endif
}
