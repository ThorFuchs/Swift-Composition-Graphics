// swift-tools-version: 6.4
import PackageDescription
let package = Package(
    name: "Swift-Composition-Graphics",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "CompositionCore", targets: ["CompositionCore"]),
        .library(name: "CompositionMarkup", targets: ["CompositionMarkup"]),
        .library(name: "CompositionLayout", targets: ["CompositionLayout"]),
        .library(name: "CompositionSVG", targets: ["CompositionSVG"]),
        .library(name: "CompositionPDF", targets: ["CompositionPDF"]),
        .library(name: "CompositionTokens", targets: ["CompositionTokens"]),
        .library(name: "CompositionTemplates", targets: ["CompositionTemplates"]),
        .library(name: "CompositionDiagrams", targets: ["CompositionDiagrams"]),
        .executable(name: "composition-render", targets: ["CompositionRenderTool"]),
    ],
    dependencies: [
        .package(url: "https://github.com/ThorFuchs/Swift-DiagramKit.git", .upToNextMinor(from: "0.3.0")),
        .package(url: "https://github.com/ThorFuchs/Swift-DesignTokens.git", from: "0.2.1"),
        .package(url: "https://github.com/ThorFuchs/Swift-Color.git", from: "0.1.0"),
        .package(url: "https://github.com/ThorFuchs/Swift-Fonts.git", from: "0.2.0"),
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
        .target(name: "CompositionTokens", dependencies: [
            "CompositionLayout",
            .product(name: "DesignTokens", package: "Swift-DesignTokens"),
            .product(name: "ColorKit", package: "Swift-Color"),
        ]),
        .target(name: "CompositionTemplates", dependencies: ["CompositionCore", "CompositionMarkup"]),
        .target(name: "CompositionDiagrams", dependencies: [
            "CompositionCore", "CompositionMarkup", "CompositionLayout", "CompositionSVG", "CompositionPDF", "CompositionTemplates",
            .product(name: "DiagramKit", package: "Swift-DiagramKit"),
        ]),
        .executableTarget(name: "CompositionRenderTool", dependencies: [
            "CompositionTemplates", "CompositionCore", "CompositionMarkup", "CompositionLayout", "CompositionSVG", "CompositionPDF", "CompositionTokens",
            .product(name: "DesignTokens", package: "Swift-DesignTokens"),
        ]),
        .testTarget(name: "CompositionCoreTests", dependencies: ["CompositionCore"], resources: [.copy("Fixtures")]),
        .testTarget(
            name: "CompositionLayoutTests",
            dependencies: ["CompositionMarkup", "CompositionLayout", "CompositionSVG", "CompositionPDF", "CompositionTokens", "CompositionTemplates", "CompositionCore", "CompositionDiagrams"],
            resources: [.copy("Widgets"), .copy("Golden")]
        ),
    ]
)
