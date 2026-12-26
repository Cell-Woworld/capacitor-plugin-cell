// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CapacitorPluginCell",
    platforms: [.iOS(.v15)],
    products: [
        .library(
            name: "CapacitorPluginCell",
            targets: ["CapacitorPluginPlugin"])
    ],
    dependencies: [
        .package(url: "https://github.com/ionic-team/capacitor-swift-pm.git", from: "8.0.0"),
        .package(url: "https://github.com/weichsel/ZIPFoundation.git", from: "0.9.0")
    ],
    targets: [
        .binaryTarget(name: "CellKernel", path: "ios/Libs/CellKernel.xcframework"),
        .binaryTarget(name: "OnnxRuntime", path: "ios/Libs/onnxruntime.xcframework"),
        .target(
            name: "CKernel",
            path: "ios/Sources/CKernel",
            publicHeadersPath: "include"),
        .target(
            name: "CapacitorPluginPlugin",
            dependencies: [
                .product(name: "Capacitor", package: "capacitor-swift-pm"),
                .product(name: "Cordova", package: "capacitor-swift-pm"),
                .product(name: "ZIPFoundation", package: "ZIPFoundation"),
                "CKernel",
                "CellKernel",
                "OnnxRuntime",
            ],
            path: "ios/Sources/CapacitorPluginPlugin",
            exclude: [
                // ObjC registration files are for CocoaPods only;
                // SPM targets cannot mix Swift and ObjC sources.
                "CapacitorPluginPlugin.m",
                "GpsPlugin.m",
                "P2PBackground.m",
            ]),
        .testTarget(
            name: "CapacitorPluginPluginTests",
            dependencies: ["CapacitorPluginPlugin"],
            path: "ios/Tests/CapacitorPluginPluginTests")
    ]
)
