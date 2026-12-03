// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "MacWin",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "macwin", targets: ["macwin"]),
    ],
    targets: [
        .target(name: "MacWinKit"),
        .executableTarget(name: "macwin", dependencies: ["MacWinKit"]),
        .executableTarget(name: "MacWinApp", dependencies: ["MacWinKit"]),
        .testTarget(name: "MacWinKitTests", dependencies: ["MacWinKit"], path: "tests/MacWinKitTests"),
    ]
)
