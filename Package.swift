// swift-tools-version: 6.4
// SPDX-License-Identifier: Apache-2.0
import PackageDescription

let package = Package(
    name: "SharedContracts",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "ServerSentEvents", targets: ["ServerSentEvents"]),
        .library(name: "OAuthPKCE", targets: ["OAuthPKCE"]),
        .library(name: "PublicAddress", targets: ["PublicAddress"]),
        .library(name: "SettingsDocument", targets: ["SettingsDocument"])
    ],
    targets: [
        .target(name: "ServerSentEvents"),
        .testTarget(name: "ServerSentEventsTests", dependencies: ["ServerSentEvents"],
                    resources: [.copy("Fixtures")]),
        .target(name: "OAuthPKCE"),
        .testTarget(name: "OAuthPKCETests", dependencies: ["OAuthPKCE"]),
        .target(name: "PublicAddress"),
        .testTarget(name: "PublicAddressTests", dependencies: ["PublicAddress"],
                    resources: [.copy("Fixtures")]),
        .target(name: "SettingsDocument"),
        .testTarget(name: "SettingsDocumentTests", dependencies: ["SettingsDocument"],
                    resources: [.copy("Fixtures")])
    ]
)
