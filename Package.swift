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
	dependencies: [
		.package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0"),
	],
	targets: [
		.target(
			name: "FilmboxCore",
			path: "Sources/FilmboxCore",
			resources: [
				.process("Resources"),
			]
		),
		.executableTarget(
			name: "FilmboxApp",
			dependencies: [
				"FilmboxCore",
				.product(name: "Sparkle", package: "Sparkle"),
			],
			path: "Sources/FilmboxApp",
			resources: [
				.process("Resources"),
			],
			linkerSettings: [
				.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"]),
			]
		),
		.testTarget(
			name: "FilmboxCoreTests",
			dependencies: ["FilmboxCore"],
			path: "Tests/FilmboxCoreTests"
		),
	]
)
