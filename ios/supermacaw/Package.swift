// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "supermacaw",
    platforms: [.iOS(.v15)],
    products: [.library(name: "supermacaw", targets: ["supermacaw"])],
    dependencies: [.package(name: "FlutterFramework", path: "../FlutterFramework")],
    targets: [
        .target(name: "supermacaw",
                dependencies: [.product(name: "FlutterFramework", package: "FlutterFramework")],
                resources: [.copy("PrivacyInfo.xcprivacy")])
    ]
)
