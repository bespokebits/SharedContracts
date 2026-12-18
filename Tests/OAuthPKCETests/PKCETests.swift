// SPDX-License-Identifier: Apache-2.0
import Foundation
import OAuthPKCE
import Testing

// Public example in RFC 7636 Appendix B, also checked by the OAuth server.
private let verifier = "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"
private let challenge = "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"
private let digest = Data([19, 211, 30, 150, 26, 26, 216, 236, 47, 22, 177, 12, 76, 152, 46, 8,
                           118, 168, 120, 173, 109, 241, 68, 86, 110, 225, 137, 74, 203, 112, 249, 195])

@Test func encodesUnpaddedS256() throws {
    let proof = try PKCE(verifier: verifier) { input in
        #expect(input == Data(verifier.utf8))
        return digest
    }
    #expect(proof.challenge == challenge)
    #expect(proof.verifier == verifier)
    #expect(!String(describing: proof).contains(verifier))
    #expect(!String(reflecting: proof).contains(verifier))
    let entropy = Data([116, 24, 223, 180, 151, 153, 224, 37, 79, 250, 96, 125, 216, 173, 187, 186,
                        22, 212, 37, 77, 105, 214, 191, 240, 91, 88, 5, 88, 83, 132, 141, 121])
    let fromBytes = try PKCE(entropy: entropy) { _ in digest }
    #expect(fromBytes.verifier == verifier)
}

@Test func enforcesVerifierAndDigestBoundaries() throws {
    let maximum = String(repeating: "._~-", count: 32)
    _ = try PKCE(verifier: maximum) { _ in digest }
    for input in [String(verifier.dropLast()), maximum + "a", verifier + "\n",
                  verifier + "=", verifier + "é", verifier + "\0", verifier + "/"] {
        #expect(throws: PKCE.Invalid.verifier) {
            try PKCE(verifier: input) { _ in Issue.record("Hashed an invalid verifier"); return digest }
        }
    }
    for count in [0, 31, 33] {
        let bytes = Data(repeating: 0, count: count)
        #expect(throws: PKCE.Invalid.digest) { try PKCE(verifier: verifier) { _ in bytes } }
        #expect(throws: PKCE.Invalid.entropy) { try PKCE(entropy: bytes) { _ in digest } }
    }
}

#if canImport(CryptoKit)
@Test func systemSHA256MatchesRFC() throws {
    let proof = try PKCE(verifier: verifier)
    #expect(proof.challenge == challenge)
}
#endif
