// swift-tools-version: 6.0
// SPDX-License-Identifier: Apache-2.0
import PackageDescription

// A client that declares nothing but Swift-Composition-Graphics (issue #12). It names neither
// Swift-Styles nor the trait FontResolution, so it builds only while Swift-Composition-Graphics
// requests the trait itself. `../verify.sh consumer` resolves it fresh and checks the graph.
let package = Package(
    name: "CompositionConsumer",
    platforms: [.macOS(.v15), .iOS(.v18)],
    dependencies: [.package(name: "Swift-Composition-Graphics", path: "../..")],
    targets: [
        .testTarget(name: "ConsumerTests", dependencies: [
            .product(name: "CompositionTokens", package: "Swift-Composition-Graphics"),
            .product(name: "CompositionLayout", package: "Swift-Composition-Graphics"),
            .product(name: "CompositionSVG", package: "Swift-Composition-Graphics"),
            .product(name: "CompositionDiagrams", package: "Swift-Composition-Graphics"),
        ]),
    ],
    swiftLanguageModes: [.v6]
)
