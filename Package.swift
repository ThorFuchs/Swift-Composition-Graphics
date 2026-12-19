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
        .executable(name: "composition-render", targets: ["CompositionRenderTool"]),
    ],
    dependencies: [
        .package(url: "https://github.com/ThorFuchs/Swift-DiagramKit.git", from: "0.2.0"),
    ],
    targets: [
        .target(
            name: "CompositionCore",
            dependencies: [.product(name: "DiagramKit", package: "Swift-DiagramKit")],
            resources: [.copy("Resources/R0")]
        ),
        .target(name: "CompositionMarkup"),
        .target(name: "CompositionLayout", dependencies: ["CompositionMarkup"]),
        .target(name: "CompositionSVG", dependencies: ["CompositionLayout"]),
        .target(name: "CompositionPDF", dependencies: ["CompositionLayout"]),
        .executableTarget(name: "CompositionRenderTool", dependencies: ["CompositionMarkup", "CompositionLayout", "CompositionSVG", "CompositionPDF"]),
        .testTarget(name: "CompositionCoreTests", dependencies: ["CompositionCore"], resources: [.copy("Fixtures")]),
        .testTarget(
            name: "CompositionLayoutTests",
            dependencies: ["CompositionMarkup", "CompositionLayout", "CompositionSVG", "CompositionPDF"],
            resources: [.copy("Widgets"), .copy("Golden")]
        ),
    ]
)
