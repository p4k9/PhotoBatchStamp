// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PhotoBatchStamp",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "PhotoBatchCore",
            targets: ["PhotoBatchCore"]
        ),
        .executable(
            name: "PhotoBatchStamp",
            targets: ["PhotoBatchStamp"]
        )
    ],
    targets: [
        .target(
            name: "PhotoBatchCore",
            path: "Sources/PhotoBatchCore"
        ),
        .executableTarget(
            name: "PhotoBatchStamp",
            dependencies: ["PhotoBatchCore"],
            path: "Sources/PhotoBatchStamp"
        ),
        .testTarget(
            name: "PhotoBatchCoreTests",
            dependencies: ["PhotoBatchCore"],
            path: "Tests/PhotoBatchCoreTests"
        )
    ]
)
