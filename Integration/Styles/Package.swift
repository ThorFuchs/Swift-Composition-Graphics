// swift-tools-version: 6.1
// SPDX-License-Identifier: Apache-2.0
import PackageDescription

// Direct-consumer client on the released Swift-Style-Engine graph (issue #12). An isolated package that
// uses Swift-Composition-Graphics, by path, next to exactly the released versions it was qualified
// with. Nothing depends on it. `../verify.sh styles` resolves it fresh and checks the graph.
let package = Package(
    name: "CompositionStylesClient",
    platforms: [.macOS(.v15), .iOS(.v18)],
    dependencies: [
        .package(name: "Swift-Composition-Graphics", path: "../.."),
        .package(url: "https://github.com/ThorFuchs/Swift-Style-Engine.git", exact: "2.0.0", traits: ["FontResolution"]),
        .package(url: "https://github.com/ThorFuchs/Swift-Color.git", exact: "0.2.1"),
        .package(url: "https://github.com/ThorFuchs/Swift-Typography.git", exact: "0.3.1"),
        .package(url: "https://github.com/ThorFuchs/Swift-Fonts.git", exact: "0.3.1"),
        .package(url: "https://github.com/ThorFuchs/Swift-DiagramKit.git", .upToNextMinor(from: "0.3.5")),
        // Already in the graph through Swift-Typography (same range); declared only so the
        // tests can digest the face bytes the renderers load.
        .package(url: "https://github.com/apple/swift-crypto.git", "5.2.0"..<"6.0.0"),
    ],
    targets: [
        .testTarget(name: "StylesCompositionTests", dependencies: [
            .product(name: "CompositionLayout", package: "Swift-Composition-Graphics"),
            .product(name: "CompositionSVG", package: "Swift-Composition-Graphics"),
            .product(name: "CompositionPDF", package: "Swift-Composition-Graphics"),
            .product(name: "CompositionTokens", package: "Swift-Composition-Graphics"),
            .product(name: "CompositionDiagrams", package: "Swift-Composition-Graphics"),
            .product(name: "Fonts", package: "Swift-Fonts"),
            .product(name: "FontPackSans", package: "Swift-Fonts"),
            .product(name: "Typography", package: "Swift-Typography"),
            .product(name: "DesignTokens", package: "Swift-Style-Engine"),
            .product(name: "ColorKit", package: "Swift-Color"),
            .product(name: "DiagramKit", package: "Swift-DiagramKit"),
            .product(name: "Crypto", package: "swift-crypto"),
        ]),
        // The repository's own CompositionLayoutTests on this graph, through a symbolic link: the
        // same sources, resources and golden files.
        .testTarget(name: "RepositoryLayoutTests", dependencies: [
            .product(name: "CompositionMarkup", package: "Swift-Composition-Graphics"),
            .product(name: "CompositionLayout", package: "Swift-Composition-Graphics"),
            .product(name: "CompositionSVG", package: "Swift-Composition-Graphics"),
            .product(name: "CompositionPDF", package: "Swift-Composition-Graphics"),
            .product(name: "CompositionTokens", package: "Swift-Composition-Graphics"),
            .product(name: "CompositionTemplates", package: "Swift-Composition-Graphics"),
            .product(name: "CompositionCore", package: "Swift-Composition-Graphics"),
            .product(name: "CompositionDiagrams", package: "Swift-Composition-Graphics"),
            .product(name: "DesignTokens", package: "Swift-Style-Engine"),
            .product(name: "ColorKit", package: "Swift-Color"),
            .product(name: "DiagramKit", package: "Swift-DiagramKit"),
            .product(name: "FontPackSans", package: "Swift-Fonts"),
        ], resources: [.copy("Widgets"), .copy("Golden")]),
    ],
    swiftLanguageModes: [.v6]
)
