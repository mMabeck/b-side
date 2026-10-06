// swift-tools-version: 6.2
import PackageDescription

// Apple Silicon (arm64) only — the app is built and run locally, no Intel support intended.
let package = Package(
    name: "BSide",
    platforms: [
        .macOS(.v26)
    ],
    products: [
        .executable(name: "BSide", targets: ["BSide"]),
        .library(name: "BSideKit", targets: ["BSideKit"]),
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift", from: "7.0.0"),
        // Vendored wrapper; the Ghostty pin is Vendor/libghostty/Ghostty.ref.
        // Run scripts/build-ghostty.sh once to produce its xcframework.
        .package(path: "Vendor/libghostty"),
    ],
    targets: [
        .executableTarget(
            name: "BSide",
            dependencies: ["BSideKit"]
        ),
        .executableTarget(
            name: "BSideSeed",
            dependencies: [
                "BSideKit",
                .product(name: "GRDB", package: "GRDB.swift"),
            ]
        ),
        .target(
            name: "BSideKit",
            dependencies: [
                .product(name: "GRDB", package: "GRDB.swift"),
                .product(name: "GhosttyTerminal", package: "libghostty"),
                .product(name: "GhosttyTheme", package: "libghostty"),
            ],
            resources: [
                .copy("Resources/highlightjs"),
            ]
        ),
        .testTarget(
            name: "BSideKitTests",
            dependencies: [
                "BSideKit",
                .product(name: "GhosttyTheme", package: "libghostty"),
            ]
        ),
    ]
)
