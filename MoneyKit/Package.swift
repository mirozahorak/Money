// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MoneyKit",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "MoneyKit", targets: ["MoneyKit"])
    ],
    targets: [
        .target(
            name: "MoneyKit",
            resources: [.copy("Catalog/Resources/currencies.json")]
        ),
        .testTarget(
            name: "MoneyKitTests",
            dependencies: ["MoneyKit"]
        )
    ]
)
