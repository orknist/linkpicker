// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LinkPicker",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "LinkPicker", targets: ["LinkPicker"])
    ],
    targets: [
        .target(
            name: "LinkPickerCore",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "LinkPicker",
            dependencies: ["LinkPickerCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "LinkPickerCoreTests",
            dependencies: ["LinkPickerCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
