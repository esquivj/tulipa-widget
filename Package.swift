// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "TokenWidget",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "TokenLedger", targets: ["TokenLedger"]),
        .library(name: "LedgerCollector", targets: ["LedgerCollector"]),
        .library(name: "RhythmKit", targets: ["RhythmKit"]),
        .executable(name: "ledger", targets: ["ledger"]),
        .executable(name: "contact-sheet", targets: ["contact-sheet"]),
    ],
    targets: [
        .target(name: "TokenLedger"),
        .target(name: "LedgerCollector", dependencies: ["TokenLedger"]),
        .target(name: "RhythmKit", dependencies: ["TokenLedger"]),
        .executableTarget(name: "ledger", dependencies: ["TokenLedger", "LedgerCollector"]),
        .executableTarget(name: "contact-sheet", dependencies: ["TokenLedger", "RhythmKit"]),
        .testTarget(name: "TokenLedgerTests", dependencies: ["TokenLedger"]),
        .testTarget(name: "LedgerCollectorTests", dependencies: ["TokenLedger", "LedgerCollector"]),
        .testTarget(name: "RhythmKitTests", dependencies: ["TokenLedger", "RhythmKit"]),
    ]
)
