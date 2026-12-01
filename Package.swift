// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "NaiwaPointer",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "NaiwaPointer", targets: ["NaiwaPointer"])
    ],
    targets: [
        .executableTarget(
            name: "NaiwaPointer",
            path: "Sources/NaiwaPointer",
            resources: [
                .process("Resources")
            ]
        )
    ]
)
