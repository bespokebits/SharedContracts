// SPDX-License-Identifier: Apache-2.0
import Foundation

// Object.prototype names that otherwise match the portable identifier grammar.
// Match these exactly, as the server does, before comparing names across lists.
private let reservedNames: Set<String> = [
    "constructor", "hasOwnProperty", "isPrototypeOf", "propertyIsEnumerable",
    "toLocaleString", "toString", "valueOf"
]

private func validIdentifiers(fields: Dictionary<String, Any>.Keys, secrets: [String]) -> Bool {
    var seen = Set<String>()
    for name in Array(fields) + secrets {
        guard name.wholeMatch(of: /[A-Za-z][A-Za-z0-9_]{0,63}/) != nil,
              !reservedNames.contains(name), seen.insert(name.lowercased()).inserted else { return false }
    }
    return true
}

/// A caller declares the destination and the complete set of secret names.
/// Only the module knows how to validate the values of its portable fields.
public struct SettingsContract<Settings: Codable & Sendable>: Sendable {
    public enum Failure: Error { case invalidDocument, tooLarge }

    private struct Envelope: Codable {
        let format: String
        let app: String
        let module: String
        let settings: Settings
        let secrets: [String]
    }

    private let app: String
    private let module: String
    private let secretNames: [String]
    private let maximumBytes: Int
    private let validate: @Sendable (Settings) throws -> Void

    public init(app: String, module: String, secretNames: [String], maximumBytes: Int,
                validate: @escaping @Sendable (Settings) throws -> Void) {
        self.app = app
        self.module = module
        self.secretNames = secretNames
        self.maximumBytes = maximumBytes
        self.validate = validate
    }

    /// Use a lossless wire type. Fields such as a nullable destination must
    /// encode an explicit null when that is what the contract requires.
    public func read(_ data: Data) throws -> Settings {
        guard data.count <= maximumBytes else { throw Failure.tooLarge }
        do {
            guard !data.contains(0), String(data: data, encoding: .utf8) != nil,
                  let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let fields = object["settings"] as? [String: Any],
                  let names = object["secrets"] as? [String],
                  names == secretNames,
                  module.wholeMatch(of: /[a-z][a-z0-9-]{0,63}/) != nil,
                  validIdentifiers(fields: fields.keys, secrets: names)
            else { throw Failure.invalidDocument }

            let file = try JSONDecoder().decode(Envelope.self, from: data)
            guard file.format == "bespokebits.settings/1", file.app == app,
                  file.module == module, file.secrets == secretNames else { throw Failure.invalidDocument }
            // Synthesized Decodable silently drops unknown fields. Compare
            // the JSON values after re-encoding, including nested arrays.
            let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(file))
            guard try JSONSerialization.data(withJSONObject: object, options: .sortedKeys)
                    == JSONSerialization.data(withJSONObject: encoded, options: .sortedKeys)
            else { throw Failure.invalidDocument }
            try validate(file.settings)
            return file.settings
        } catch {
            // Never forward a parser or module error containing input values.
            throw Failure.invalidDocument
        }
    }
}
