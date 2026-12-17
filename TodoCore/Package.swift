// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "TodoCore",
    platforms: [.iOS(.v17), .macOS(.v14), .watchOS(.v10)],
    products: [
        .library(name: "TodoCore", targets: ["TodoCore"]),
        // The date rule alone, for the Mac runner, which does not use the client library.
        .library(name: "TodoDates", targets: ["TodoDates"]),
    ],
    targets: [
        .target(name: "TodoDates"),
        .target(name: "TodoCore", dependencies: ["TodoDates"]),
        .testTarget(name: "TodoCoreTests", dependencies: ["TodoCore"], resources: [.copy("Fixtures")]),
    ]
)
