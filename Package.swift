// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "DownieLite",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "DownieLite", targets: ["DownieLite"])
    ],
    targets: [
        .executableTarget(
            name: "DownieLite",
            path: "Sources/DownieLite"
        )
    ]
)
