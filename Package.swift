// swift-tools-version: 6.4
import PackageDescription

// Swift-Typography, which the trait FontResolution adds, does not compile for WebAssembly. There the
// token bridge uses the portable `DesignTokensCore`, everywhere else the `DesignTokens` module.
let designTokens: [Target.Dependency] = [
    .product(name: "DesignTokens", package: "Swift-Styles",
             condition: .when(platforms: [.macOS, .iOS, .visionOS, .tvOS, .watchOS, .macCatalyst, .linux, .windows, .android])),
    .product(name: "DesignTokensCore", package: "Swift-Styles", condition: .when(platforms: [.wasi])),
]

/// Every platform Swift-Typography builds for.
let typography = Target.Dependency.product(name: "Typography", package: "Swift-Typography",
    condition: .when(platforms: [.macOS, .iOS, .visionOS, .tvOS, .watchOS, .macCatalyst, .linux]))

let package = Package(
    name: "Swift-Composition-Graphics",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "CompositionCore", targets: ["CompositionCore"]),
        .library(name: "CompositionMarkup", targets: ["CompositionMarkup"]),
        .library(name: "CompositionLayout", targets: ["CompositionLayout"]),
        .library(name: "CompositionSVG", targets: ["CompositionSVG"]),
        .library(name: "CompositionPDF", targets: ["CompositionPDF"]),
        .library(name: "CompositionOutlines", targets: ["CompositionOutlines"]),
        .library(name: "CompositionTokens", targets: ["CompositionTokens"]),
        .library(name: "CompositionTemplates", targets: ["CompositionTemplates"]),
        .library(name: "CompositionDiagrams", targets: ["CompositionDiagrams"]),
        .executable(name: "composition-render", targets: ["CompositionRenderTool"]),
    ],
    dependencies: [
        // 0.3.5 is the first DiagramKit whose document style has fills.
        .package(url: "https://github.com/ThorFuchs/Swift-DiagramKit.git", from: "0.3.5"),
        // The `DesignTokens` module. Its `Theme`, `TokenValue` and `resolve(context:)` exist only with
        // the trait FontResolution, so every package that uses them has to request it itself.
        // The range includes Swift-Styles 1, so that its first stable release fits this package.
        .package(url: "https://github.com/ThorFuchs/Swift-Styles.git", "0.2.1"..<"2.0.0",
                 traits: ["FontResolution"]),
        // 0.2.1 is the first with the rounded diagram profile. Swift-Styles needs Swift-Color 0.2 and, through Swift-Typography, Swift-Fonts 0.3.
        // 0.2.1 has the shapes of the tile patterns.
        .package(url: "https://github.com/ThorFuchs/Swift-Color.git", from: "0.2.1"),
        // Glyph outlines for CompositionOutlines; already in the graph through Swift-Styles, same range.
        .package(url: "https://github.com/ThorFuchs/Swift-Typography.git", from: "0.3.1"),
        .package(url: "https://github.com/ThorFuchs/Swift-Fonts.git", from: "0.3.1"),
    ],
    targets: [
        .target(
            name: "CompositionCore",
            resources: [.copy("Resources/R0")]
        ),
        .target(name: "CompositionMarkup"),
        .target(name: "CompositionLayout", dependencies: ["CompositionMarkup"]),
        .target(name: "CompositionSVG", dependencies: ["CompositionLayout"]),
        .target(name: "CompositionPDF", dependencies: [
            "CompositionLayout",
            .product(name: "Fonts", package: "Swift-Fonts", condition: .when(platforms: [.macOS, .iOS, .visionOS, .tvOS, .watchOS, .macCatalyst])),
        ]),
        .target(name: "CompositionOutlines", dependencies: ["CompositionLayout", "CompositionSVG", typography]),
        .target(name: "CompositionTokens", dependencies: [
            "CompositionLayout",
            .product(name: "ColorKit", package: "Swift-Color"),
        ] + designTokens),
        .target(name: "CompositionTemplates", dependencies: ["CompositionCore", "CompositionMarkup"]),
        .target(name: "CompositionDiagrams", dependencies: [
            "CompositionCore", "CompositionMarkup", "CompositionLayout", "CompositionSVG", "CompositionPDF", "CompositionTemplates",
            .product(name: "DiagramKit", package: "Swift-DiagramKit"),
            .product(name: "ColorKit", package: "Swift-Color"), .product(name: "Paint", package: "Swift-Color"),
        ]),
        // Not a product: the measured inventory of the example catalogue, for the tool and the tests.
        .target(name: "CompositionReadiness", dependencies: [
            "CompositionCore", "CompositionLayout", "CompositionTemplates", "CompositionDiagrams",
            .product(name: "DiagramKit", package: "Swift-DiagramKit"),
        ]),
        .executableTarget(name: "CompositionRenderTool", dependencies: [
            "CompositionReadiness",
            "CompositionTemplates", "CompositionCore", "CompositionMarkup", "CompositionLayout", "CompositionSVG", "CompositionPDF", "CompositionTokens", "CompositionOutlines",
        ] + designTokens),
        .testTarget(name: "CompositionCoreTests", dependencies: ["CompositionCore"], resources: [.copy("Fixtures")]),
        .testTarget(name: "CompositionReadinessTests", dependencies: ["CompositionReadiness", "CompositionTokens", "CompositionCore", "CompositionTemplates", "CompositionLayout", "CompositionMarkup", "CompositionDiagrams", "CompositionPDF",
                                                                         .product(name: "DiagramKit", package: "Swift-DiagramKit")]),
        .testTarget(
            name: "CompositionLayoutTests",
            dependencies: ["CompositionMarkup", "CompositionLayout", "CompositionSVG", "CompositionPDF", "CompositionTokens", "CompositionTemplates", "CompositionCore", "CompositionDiagrams",
                           .product(name: "DesignTokens", package: "Swift-Styles"), .product(name: "ColorKit", package: "Swift-Color"),
                           // Inter, for the rounded theme.
                           .product(name: "FontPackSans", package: "Swift-Fonts")],
            resources: [.copy("Widgets"), .copy("Golden")]
        ),
        .testTarget(name: "CompositionOutlinesTests", dependencies: [
            "CompositionOutlines", "CompositionLayout", "CompositionSVG", "CompositionDiagrams", "CompositionTokens",
            .product(name: "DiagramKit", package: "Swift-DiagramKit"),
            .product(name: "FontPackSans", package: "Swift-Fonts"),
        ]),
    ]
)
