// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "keyboard-dim",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "KeyboardDimCore"),
        .executableTarget(name: "keyboard-dim", dependencies: ["KeyboardDimCore"]),
        .testTarget(name: "KeyboardDimCoreTests", dependencies: ["KeyboardDimCore"]),
    ]
)
