// swift-tools-version: 6.0
// SPDX-License-Identifier: Apache-2.0
import PackageDescription

// Wave 2 direct-consumer client (Swift-Typography#22, issue #10). An isolated SwiftPM graph
// that puts Swift-Composition-Graphics, by path, on exactly one revision per package of the
// typography platform. It is not part of the root package and nothing depends on it; the
// root manifest's ranges stay as they are. Root revision pins here override the ranges the
// packages declare for each other. `verify.sh` resolves it fresh and records the result.
let package = Package(
    name: "Wave2CompositionClient",
    platforms: [.macOS(.v15), .iOS(.v18)],
    dependencies: [
        .package(name: "Swift-Composition-Graphics", path: "../.."),
        .package(url: "https://github.com/ThorFuchs/Swift-Fonts.git", revision: "4173189ef95056d3b37779f17cb385736a3fc991"),
        .package(url: "https://github.com/ThorFuchs/Swift-Typography.git", revision: "119a54f6582539db2d00733ba2d2c924aabbff6d"),
        .package(url: "https://github.com/ThorFuchs/Swift-Color.git", exact: "0.1.1"),
        .package(url: "https://github.com/ThorFuchs/Swift-DesignTokens.git", revision: "219b5643d31b863bd5968ae2c147f9481a11013c"),
        .package(url: "https://github.com/ThorFuchs/Swift-DiagramKit.git", exact: "0.3.1"),
        // Already in the graph through Swift-Typography (same range); declared only so the
        // tests can digest the face bytes the renderers load.
        .package(url: "https://github.com/apple/swift-crypto.git", "5.2.0"..<"6.0.0"),
    ],
    targets: [
        .testTarget(name: "Wave2CompositionTests", dependencies: [
            .product(name: "CompositionLayout", package: "Swift-Composition-Graphics"),
            .product(name: "CompositionSVG", package: "Swift-Composition-Graphics"),
            .product(name: "CompositionPDF", package: "Swift-Composition-Graphics"),
            .product(name: "CompositionTokens", package: "Swift-Composition-Graphics"),
            .product(name: "CompositionDiagrams", package: "Swift-Composition-Graphics"),
            .product(name: "Fonts", package: "Swift-Fonts"),
            .product(name: "Typography", package: "Swift-Typography"),
            .product(name: "DesignTokens", package: "Swift-DesignTokens"),
            .product(name: "ColorKit", package: "Swift-Color"),
            .product(name: "DiagramKit", package: "Swift-DiagramKit"),
            .product(name: "Crypto", package: "swift-crypto"),
        ]),
        // The repository's own CompositionLayoutTests (TokenThemeTests, GoldenTests, the
        // DiagramKit adapter tests …) on the candidate graph, through a symbolic link to
        // Tests/CompositionLayoutTests: the same sources, resources and golden files.
        .testTarget(name: "RepositoryLayoutTests", dependencies: [
            .product(name: "CompositionMarkup", package: "Swift-Composition-Graphics"),
            .product(name: "CompositionLayout", package: "Swift-Composition-Graphics"),
            .product(name: "CompositionSVG", package: "Swift-Composition-Graphics"),
            .product(name: "CompositionPDF", package: "Swift-Composition-Graphics"),
            .product(name: "CompositionTokens", package: "Swift-Composition-Graphics"),
            .product(name: "CompositionTemplates", package: "Swift-Composition-Graphics"),
            .product(name: "CompositionCore", package: "Swift-Composition-Graphics"),
            .product(name: "CompositionDiagrams", package: "Swift-Composition-Graphics"),
            .product(name: "DesignTokens", package: "Swift-DesignTokens"),
            .product(name: "DiagramKit", package: "Swift-DiagramKit"),
        ], resources: [.copy("Widgets"), .copy("Golden")]),
    ],
    swiftLanguageModes: [.v6]
)
