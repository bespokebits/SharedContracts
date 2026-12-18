// SPDX-License-Identifier: Apache-2.0
import Foundation
import SettingsDocument
import Testing

private struct Delivery: Codable {
    let deliveredTask: Bool
    let projectId: String?

    enum CodingKeys: CodingKey { case deliveredTask, projectId }
    func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: CodingKeys.self)
        try fields.encode(deliveredTask, forKey: .deliveredTask)
        try fields.encode(projectId, forKey: .projectId)
    }
}

private struct Views: Codable {
    struct Filter: Codable {
        let pattern: String
        let match: String
        let enabled: Bool
    }
    struct View: Codable {
        let name: String
        let sources: [String]
        let filters: [Filter]
    }
    let views: [View]
    let everyView: [Filter]
    let all: [Filter]
    let bookmarks: [Filter]
}

private func fixture(_ name: String) throws -> Data {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
    return try Data(contentsOf: url)
}

private enum Invalid: Error { case destination }
private let delivery = SettingsContract<Delivery>(
    app: "sammy", module: "package-tracking", secretNames: [], maximumBytes: 16_384
) { value in
    guard value.deliveredTask == (value.projectId != nil),
          value.projectId.map({ UUID(uuidString: $0) != nil }) ?? true else { throw Invalid.destination }
}
private let views = SettingsContract<Views>(
    app: "influx", module: "views", secretNames: [], maximumBytes: 1_048_576
) { value in
    guard value.views.count <= 256 else { throw Invalid.destination }
}

@Test func bothAppsReadTheirOwnDocument() throws {
    let packageFile = try fixture("package-delivery.v1")
    let viewsFile = try fixture("views.v1")
    #expect(try delivery.read(packageFile).projectId == "12345678-1234-4123-8123-123456789abc")
    #expect(try views.read(viewsFile).views.first?.filters.first?.pattern == "spoiler")
    #expect(throws: SettingsContract<Delivery>.Failure.invalidDocument) { try delivery.read(viewsFile) }
    #expect(throws: SettingsContract<Views>.Failure.invalidDocument) { try views.read(packageFile) }
}

@Test func nullIsRequiredWhenOffAndValidationErrorsAreSanitized() throws {
    let off = #"{"format":"bespokebits.settings/1","app":"sammy","module":"package-tracking","secrets":[],"settings":{"deliveredTask":false,"projectId":null}}"#
    #expect(try delivery.read(Data(off.utf8)).projectId == nil)
    for (original, changed) in [(#","projectId":null"#, ""), ("false", "true"), ("false", "0"),
        ("sammy", "influx"), ("settings/1", "settings/2"), ("package-tracking", "views"),
        ("[]", #"["other"]"#), (#""settings":"#, #""extra":1,"settings":"#)] {
        let data = Data(off.replacingOccurrences(of: original, with: changed).utf8)
        #expect(throws: SettingsContract<Delivery>.Failure.invalidDocument) { try delivery.read(data) }
    }
    #expect(throws: SettingsContract<Delivery>.Failure.tooLarge) {
        try delivery.read(Data(repeating: 32, count: 16_385))
    }
}

@Test func nestedUnknownFieldsCannotBeSilentlyDropped() throws {
    let file = String(decoding: try fixture("views.v1"), as: UTF8.self)
    let extra = file.replacingOccurrences(of: #""pattern":"#, with: #""url":"unexpected","pattern":"#)
    #expect(throws: SettingsContract<Views>.Failure.invalidDocument) { try views.read(Data(extra.utf8)) }
}

@Test func onlyTheDeclaredNamesInOrderAreAccepted() throws {
    let file = String(decoding: try fixture("package-delivery.v1"), as: UTF8.self)
    func read(_ names: [String], expected: [String]) throws -> Delivery {
        let settings = SettingsContract<Delivery>(app: "sammy", module: "package-tracking",
            secretNames: expected, maximumBytes: 16_384) { _ in }
        let encoded = String(decoding: try JSONEncoder().encode(names), as: UTF8.self)
        return try settings.read(Data(file.replacingOccurrences(of: "[]", with: encoded).utf8))
    }
    let expected = ["first", "second"]
    #expect(try read(expected, expected: expected).deliveredTask)
    #expect(throws: SettingsContract<Delivery>.Failure.invalidDocument) {
        try read(["second", "first"], expected: expected)
    }
    for invalid in [["first", "FIRST"], ["projectId"], ["not a name"]] {
        #expect(throws: SettingsContract<Delivery>.Failure.invalidDocument) { try read(invalid, expected: invalid) }
    }
}

@Test func settingsIdentifiersMatchServerDeclarations() throws {
    struct Example: Decodable {
        let module: String
        let key: String
        let names: [String]
        let accepted: Bool
    }

    let cases = try JSONDecoder().decode([Example].self, from: fixture("identifiers.v1"))
    for (index, example) in cases.enumerated() {
        let reader = SettingsContract<[String: Bool]>(
            app: "sammy", module: example.module, secretNames: example.names, maximumBytes: 16_384
        ) { _ in }
        let settings = [example.key: true]
        let data = try JSONSerialization.data(withJSONObject: [
            "app": "sammy", "module": example.module, "format": "bespokebits.settings/1",
            "settings": settings, "secrets": example.names
        ] as [String: Any])
        if example.accepted {
            #expect(try reader.read(data) == settings)
        } else {
            #expect(throws: SettingsContract<[String: Bool]>.Failure.invalidDocument, "case \(index)") {
                try reader.read(data)
            }
        }
    }
}
