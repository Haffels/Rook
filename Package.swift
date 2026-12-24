// swift-tools-version:5.9
import PackageDescription
let package = Package(name: "Rook", platforms: [.macOS(.v13)],
    targets: [.executableTarget(name: "Rook", path: "Sources")])
