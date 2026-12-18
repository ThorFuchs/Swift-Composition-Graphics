// swift-tools-version: 6.4
import PackageDescription
let package = Package(
    name: "Swift-Composition-Graphics",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [.library(name: "CompositionCore", targets: ["CompositionCore"])],
    targets: [
        .target(name: "CompositionCore", resources: [.copy("Resources/R0")]),
        .testTarget(name: "CompositionCoreTests", dependencies: ["CompositionCore"], resources: [.copy("Fixtures")])
    ]
)
