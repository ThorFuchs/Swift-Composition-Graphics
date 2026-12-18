// swift-tools-version: 6.4
import PackageDescription
let package = Package(
    name: "Swift-Composition-Graphics",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [.library(name: "CompositionCore", targets: ["CompositionCore"])],
    dependencies: [
        .package(url: "https://github.com/ThorFuchs/Swift-DiagramKit.git", from: "0.1.0"),
    ],
    targets: [
        .target(
            name: "CompositionCore",
            dependencies: [.product(name: "DiagramKit", package: "Swift-DiagramKit")],
            resources: [.copy("Resources/R0")]
        ),
        .testTarget(name: "CompositionCoreTests", dependencies: ["CompositionCore"], resources: [.copy("Fixtures")])
    ]
)
