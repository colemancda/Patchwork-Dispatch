// swift-tools-version: 6.0

// WARNING:
// This is an app package for Swift Playgrounds and Xcode. AppleProductTypes exists only there, so
// `swift build` on the command line cannot read this file; use xcodebuild or open the package.

import PackageDescription
import AppleProductTypes

let package = Package(
    name: "PatchworkDispatch",
    platforms: [
        .iOS("17.0")
    ],
    products: [
        .iOSApplication(
            name: "Patchwork Dispatch",
            targets: ["AppModule"],
            bundleIdentifier: "com.colemancda.PatchworkDispatch",
            teamIdentifier: "4W79SG34MW",
            displayVersion: "1.0",
            bundleVersion: "2",
            appIcon: .asset("AppIcon"),
            accentColor: .presetColor(.orange),
            supportedDeviceFamilies: [
                .pad,
                .phone
            ],
            supportedInterfaceOrientations: [
                .portrait,
                .landscapeRight,
                .landscapeLeft,
                .portraitUpsideDown(.when(deviceFamilies: [.pad]))
            ]
        )
    ],
    targets: [
        // The puzzle rules: no SceneKit, SwiftUI or clock, so they can be tested on their own.
        .target(
            name: "Rules",
            path: "Sources/Rules"
        ),
        .executableTarget(
            name: "AppModule",
            dependencies: ["Rules"],
            path: "Sources/AppModule",
            resources: [
                .copy("Resources/Models"),
                .copy("Resources/Sounds"),
                // The credits, on the app's page in the Settings app.
                .copy("Settings.bundle"),
                // Why the app reads user defaults, as the App Store requires: the saved progress.
                .copy("PrivacyInfo.xcprivacy")
            ]
        ),
        .testTarget(
            name: "RulesTests",
            dependencies: ["Rules"],
            path: "Tests/RulesTests"
        )
    ]
)
