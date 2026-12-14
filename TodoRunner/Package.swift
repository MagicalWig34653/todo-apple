// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "TodoRunner",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "TodoRunner", targets: ["TodoRunner"]),
        .executable(name: "todo-runner", targets: ["todo-runner"]),
    ],
    dependencies: [
        // Local speech recognition (Core ML). The model is downloaded once, explicitly, by `todo-runner voice-setup`.
        .package(url: "https://github.com/argmaxinc/WhisperKit.git", from: "1.1.1"),
        .package(path: "../TodoCore"),
    ],
    targets: [
        .target(name: "TodoRunner", dependencies: [.product(name: "TodoDates", package: "TodoCore")]),
        // WhisperKit lives in its own target so the runner core stays free of the Core ML dependency.
        .target(name: "TodoRunnerWhisper", dependencies: ["TodoRunner", .product(name: "WhisperKit", package: "WhisperKit")]),
        .executableTarget(name: "todo-runner", dependencies: ["TodoRunner", "TodoRunnerWhisper"]),
        // TodoCore only for tests: one date table runs against the app decoder and the runner decoder.
        .testTarget(name: "TodoRunnerTests", dependencies: ["TodoRunner", "TodoRunnerWhisper",
            .product(name: "TodoCore", package: "TodoCore"), .product(name: "TodoDates", package: "TodoCore")]),
    ]
)
