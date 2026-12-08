// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ClipVault",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "ClipVaultCore", targets: ["ClipVaultCore"]),
        .executable(name: "ClipVault", targets: ["ClipVault"]),
    ],
    targets: [
        .target(
            name: "ClipVaultCore",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "ClipVault",
            dependencies: ["ClipVaultCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "ClipVaultCoreTests",
            dependencies: ["ClipVaultCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
