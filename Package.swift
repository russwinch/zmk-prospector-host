// swift-tools-version:5.9
import PackageDescription

// HostCore is plain Foundation (it also builds and tests on Linux);
// the menu-bar app on top of it is macOS only.
var targets: [Target] = [
    .target(name: "HostCore"),
    .testTarget(name: "HostCoreTests", dependencies: ["HostCore"]),
]
#if os(macOS)
targets.append(.executableTarget(name: "ProspectorHost", dependencies: ["HostCore"]))
#endif

let package = Package(
    name: "ProspectorHost",
    platforms: [.macOS(.v13)],
    targets: targets
)
