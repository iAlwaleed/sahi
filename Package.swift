// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Sahi",
    defaultLocalization: "ar",
    platforms: [.macOS(.v14)],
    dependencies: [
        // In-app updates.
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0"),
    ],
    targets: [
        // Pure logic. No UI, fully unit tested.
        .target(name: "SahiCore"),
        // Menu bar app.
        .executableTarget(
            name: "Sahi",
            dependencies: ["SahiCore", .product(name: "Sparkle", package: "Sparkle")],
            // Sparkle.framework lives in Contents/Frameworks of the bundle.
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
        .testTarget(name: "SahiCoreTests", dependencies: ["SahiCore"]),
    ]
)
