// swift-tools-version: 5.10
// TreidifyCore: the iOS app's API contract (Codable models), errors, deep links, formatting and validation.
// No UIKit/SwiftUI imports, so it builds and tests on macOS, iOS and Linux alike. The decoding tests run against
// JSON captured from the real Treidify server (Tests/TreidifyCoreTests/Fixtures).
import PackageDescription

let package = Package(
    name: "TreidifyCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "TreidifyCore", targets: ["TreidifyCore"])],
    targets: [
        .target(name: "TreidifyCore"),
        .testTarget(name: "TreidifyCoreTests", dependencies: ["TreidifyCore"], resources: [.copy("Fixtures")]),
    ]
)
