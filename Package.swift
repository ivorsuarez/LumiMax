// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LumiMax",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "LumiMax", targets: ["LumiMax"])
    ],
    targets: [
        .executableTarget(
            name: "LumiMax",
            path: "Sources/LumiMax",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Metal"),
                .linkedFramework("MetalKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("IOKit"),
                .linkedFramework("ServiceManagement")
            ]
        )
    ]
)
