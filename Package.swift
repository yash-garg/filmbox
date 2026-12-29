// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Filmbox",
    platforms: [
        .macOS(.v15),
    ],
    products: [
        .library(name: "FilmboxCore", targets: ["FilmboxCore"]),
        .executable(name: "FilmboxApp", targets: ["FilmboxApp"]),
    ],
    targets: [
        .target(
            name: "FilmboxCore",
            path: "Sources/FilmboxCore"
        ),
        .executableTarget(
            name: "FilmboxApp",
            dependencies: ["FilmboxCore"],
            path: "Sources/FilmboxApp",
            resources: [
                .process("Resources"),
            ]
        ),
        .testTarget(
            name: "FilmboxCoreTests",
            dependencies: ["FilmboxCore"],
            path: "Tests/FilmboxCoreTests"
        ),
    ]
)
