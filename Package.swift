// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Tickerbird",
    platforms: [.macOS(.v14)],
    targets: [.executableTarget(name: "Tickerbird", path: "Sources/Tickerbird")]
)
