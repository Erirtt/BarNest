// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "ServiceMonitor",
    platforms: [
        .macOS("26.0")
    ],
    targets: [
        .executableTarget(
            name: "ServiceMonitor",
            path: "Sources/ServiceMonitor"
        )
    ]
)
