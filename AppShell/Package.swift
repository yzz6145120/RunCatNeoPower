// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "RunCatNeoPower",
    platforms: [.macOS(.v26)],
    dependencies: [
        .package(path: "../LocalPackage"),
    ],
    targets: [
        .executableTarget(
            name: "RunCatNeoPower",
            dependencies: [
                .product(name: "DataSource", package: "LocalPackage"),
                .product(name: "Model", package: "LocalPackage"),
                .product(name: "UserInterface", package: "LocalPackage"),
            ],
            swiftSettings: [
                .enableUpcomingFeature("ExistentialAny"),
            ]
        ),
    ]
)
