// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "APU70Remote",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "APU70Core"),
        .executableTarget(name: "APU70Remote", dependencies: ["APU70Core"]),
        .executableTarget(name: "apu70ctl", dependencies: ["APU70Core"]),
        // XCTest/Testing が使えない環境（Command Line Tools のみ）向けの自己検証
        .executableTarget(name: "APU70SelfTest", dependencies: ["APU70Core"]),
    ]
)
