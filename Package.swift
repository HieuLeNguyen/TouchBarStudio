// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "TouchBarStudio",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "TouchBarStudio",
            path: "Sources/TouchBarStudio"
        )
    ],
    swiftLanguageModes: [.v5]
)
