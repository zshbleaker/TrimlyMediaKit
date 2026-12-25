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
        // Dynamic: an app embeds one framework, which the app, its extensions
        // and its other frameworks share, so that every type exists once. With
        // automatic linkage Xcode would name the framework after a hash.
        .library(name: "TrimlyMediaKit", type: .dynamic, targets: ["TrimlyMediaKit"]),
        .library(name: "TrimlyMediaKitTestSupport", targets: ["TrimlyMediaKitTestSupport"]),
    ],
    targets: [
        .target(name: "TrimlyMediaKit", swiftSettings: swiftSettings),
        .target(name: "TrimlyMediaKitTestSupport", swiftSettings: swiftSettings),
        .testTarget(name: "TrimlyMediaKitTests", dependencies: ["TrimlyMediaKit", "TrimlyMediaKitTestSupport"], swiftSettings: swiftSettings),
    ],
    swiftLanguageModes: [.v6]
)
