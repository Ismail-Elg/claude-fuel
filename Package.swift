// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Fuel",
    platforms: [.macOS(.v14)],
    dependencies: [.package(url: "https://github.com/sparkle-project/Sparkle", from: "2.11.1")],
    targets: [
        .executableTarget(
            name: "Fuel",
            dependencies: ["Sparkle"],
            // Where the app keeps Sparkle.framework.
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
    ]
)
