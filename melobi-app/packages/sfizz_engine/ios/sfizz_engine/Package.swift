// swift-tools-version: 5.9
import PackageDescription

// sfizz_engine.xcframework is prebuilt by tool/build_native.sh and opened
// directly from Dart. The Swift target only exists to carry the dependencies.
let package = Package(
    name: "sfizz_engine",
    platforms: [.iOS("15.0")],
    products: [
        .library(name: "sfizz-engine", targets: ["sfizz_engine_plugin", "sfizz_engine"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework")
    ],
    targets: [
        .target(
            name: "sfizz_engine_plugin",
            dependencies: [
                "sfizz_engine",
                .product(name: "FlutterFramework", package: "FlutterFramework"),
            ]
        ),
        .binaryTarget(name: "sfizz_engine", path: "Frameworks/sfizz_engine.xcframework"),
    ]
)
