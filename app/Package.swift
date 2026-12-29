// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ScreenCut",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "ScreenCutCore", targets: ["ScreenCutCore"]),
        .library(name: "ScreenCutRender", targets: ["ScreenCutRender"]),
        .library(name: "ScreenCutCapture", targets: ["ScreenCutCapture"]),
        .executable(name: "ScreenCutApp", targets: ["ScreenCutApp"])
    ],
    targets: [
        .target(
            name: "ScreenCutCore",
            path: "Sources/ScreenCutCore"
        ),
        .target(
            name: "ScreenCutRender",
            dependencies: ["ScreenCutCore"],
            path: "Sources/ScreenCutRender"
        ),
        .target(
            name: "ScreenCutCapture",
            dependencies: ["ScreenCutCore"],
            path: "Sources/ScreenCutCapture"
        ),
        .executableTarget(
            name: "ScreenCutApp",
            dependencies: ["ScreenCutCore", "ScreenCutRender", "ScreenCutCapture"],
            path: "Sources/ScreenCutApp"
        ),
        .testTarget(
            name: "ScreenCutCoreTests",
            dependencies: ["ScreenCutCore"],
            path: "Tests/ScreenCutCoreTests"
        )
    ]
)
