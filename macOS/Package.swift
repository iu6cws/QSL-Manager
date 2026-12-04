// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "QSLManager",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "QSLManager", path: "Sources/QSLManager")
    ]
)
