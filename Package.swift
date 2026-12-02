// swift-tools-version: 6.0

// Patchwork Dispatch on Linux: SwiftUI is Cacao, and SceneKit is swift-scene's.
//
// The iOS app is PatchworkDispatch.swiftpm, whose manifest needs Xcode or Swift Playgrounds. This one builds the same
// sources with `swift build`. SwiftPM only takes paths inside the package, which is why it's at the repository's root.
// See Docs/Linux.md.

import PackageDescription

/// The iOS package, whose sources and tests are shared.
let app = "PatchworkDispatch.swiftpm"

let package = Package(
    name: "PatchworkDispatch",
    products: [
        .executable(name: "PatchworkDispatch", targets: ["PatchworkDispatch"]),
        .library(name: "Rules", targets: ["Rules"]),
    ],
    dependencies: [
        // Pinned, as both move daily: move them on purpose.
        .package(url: "https://github.com/PureSwift/Cacao.git", revision: "a59f3a702c0655a6c49f33aa217a03b073856797"),
        .package(url: "https://github.com/PureSwift/swift-scene.git", revision: "6149f20c47198627c78768c1e96804f0b6f97c42"),
        // Cacao draws with it: the scene's textures are painted with it too.
        .package(url: "https://github.com/PureSwift/Silica.git", from: "3.1.0"),
    ],
    targets: [
        // The puzzle rules: no SceneKit, SwiftUI or clock. Builds anywhere, the static musl SDK included.
        .target(
            name: "Rules",
            path: "\(app)/Sources/Rules"
        ),
        // The game: the iOS app's sources, with its UIKit files behind `#if canImport(UIKit)`, and the Linux ones
        // from Sources/Linux in their place.
        .executableTarget(
            name: "PatchworkDispatch",
            dependencies: [
                "Rules",
                .product(name: "SwiftUI", package: "Cacao"),
                .product(name: "CacaoHost", package: "Cacao"),
                .product(name: "SceneKit", package: "swift-scene"),
                .product(name: "Silica", package: "Silica"),
                .product(name: "SilicaCairo", package: "Silica", condition: .when(platforms: [.linux])),
            ],
            path: ".",
            // Everything else at the root, and the iOS app's icon and Settings credits: Linux shows credits in the game.
            exclude: [
                "Docs",
                "Tools",
                "LICENSE",
                "PRIVACY.md",
                "README.md",
                "\(app)/Package.swift",
                "\(app)/Sources/Rules",
                "\(app)/Tests",
                "\(app)/Sources/AppModule/Assets.xcassets",
                "\(app)/Sources/AppModule/Settings.bundle",
            ],
            sources: [
                "\(app)/Sources/AppModule/PatchworkDispatchApp.swift",
                "\(app)/Sources/AppModule/Game",
                "\(app)/Sources/AppModule/HUD",
                "\(app)/Sources/AppModule/Scene",
                "Sources/Linux",
            ],
            resources: [
                .copy("\(app)/Sources/AppModule/Resources/Models"),
                .copy("\(app)/Sources/AppModule/Resources/Sounds"),
            ]
        ),
        .testTarget(
            name: "RulesTests",
            dependencies: ["Rules"],
            path: "\(app)/Tests/RulesTests"
        ),
    ],
    swiftLanguageModes: [.v6]
)
