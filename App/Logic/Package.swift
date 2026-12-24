// swift-tools-version:6.0
import PackageDescription

// The part of the app that needs no screen, so that it can be tested anywhere:
//   swift test --package-path App/Logic
let package = Package(
    name: "DuskLogic",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "DuskLogic", targets: ["DuskLogic"])],
    targets: [
        .target(name: "DuskLogic"),
        .testTarget(name: "DuskLogicTests", dependencies: ["DuskLogic"]),
    ]
)
