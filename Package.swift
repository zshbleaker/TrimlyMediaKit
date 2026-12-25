// swift-tools-version: 6.2
import PackageDescription

// What "Approachable Concurrency" turns on in an Xcode project, so that a project
// which compiles these sources itself gets the same semantics.
let swiftSettings: [SwiftSetting] = [
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("MemberImportVisibility"),
]

let package = Package(
    name: "TrimlyMediaKit",
    platforms: [.iOS(.v26), .macOS(.v26), .tvOS(.v26), .visionOS(.v26)],
    products: [
        // Automatic linkage lets Xcode promote this target to one framework when
        // several dynamic libraries of an app use it, so that every type exists once.
        .library(name: "TrimlyMediaKit", targets: ["TrimlyMediaKit"]),
    ],
    targets: [
        .target(name: "TrimlyMediaKit", swiftSettings: swiftSettings),
        .testTarget(name: "TrimlyMediaKitTests", dependencies: ["TrimlyMediaKit"], swiftSettings: swiftSettings),
    ],
    swiftLanguageModes: [.v6]
)
