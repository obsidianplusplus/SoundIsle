// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "SoundIsleCore",
    platforms: [.macOS("27.0")],
    products: [.library(name: "SoundIsleCore", targets: ["SoundIsleCore"])],
    targets: [
        .target(
            name: "SoundIsleCore",
            path: "App/Core",
            exclude: ["AppStore.swift", "PlayerController.swift", "PlaybackBookmark.swift", "CredentialVault.swift", "RuntimeDiagnostics.swift"],
            sources: ["Models.swift", "DemoCatalog.swift", "QQDeviceIdentity.swift", "QQRequestSigner.swift", "QQWebPolicy.swift", "QQMusicClient.swift"],
            swiftSettings: [.enableUpcomingFeature("NonisolatedNonsendingByDefault")]
        ),
        .testTarget(
            name: "SoundIsleCoreTests",
            dependencies: ["SoundIsleCore"],
            path: "Tests/CoreTests"
        )
    ]
)
