// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ResolveKit",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [.library(name: "ResolveKit", targets: ["ResolveDomain", "ResolveData"])],
    targets: [
        .target(name: "ResolveDomain"),
        .target(name: "ResolveData", dependencies: ["ResolveDomain"]),
        .testTarget(name: "ResolveDomainTests", dependencies: ["ResolveDomain"]),
        .testTarget(name: "ResolveDataTests", dependencies: ["ResolveData"]),
    ]
)
