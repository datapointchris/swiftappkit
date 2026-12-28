// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "swiftappkit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "SwiftAppKit", targets: ["SwiftAppKit"]),
        .plugin(name: "GenerateClientFromOpenAPI", targets: ["GenerateClientFromOpenAPI"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-http-types", from: "1.9.0"),
        // Exact, because the plugin lists the files this release writes, and a patch release has changed that set.
        .package(url: "https://github.com/apple/swift-openapi-generator", exact: "1.14.4"),
        .package(url: "https://github.com/apple/swift-openapi-runtime", from: "1.13.4"),
        .package(url: "https://github.com/apple/swift-openapi-urlsession", from: "1.4.0"),
        .package(url: "https://github.com/datapointchris/swiftapplogin", .upToNextMinor(from: "0.1.0")),
    ],
    targets: [
        .target(
            name: "SwiftAppKit",
            dependencies: [
                .product(name: "AppLogin", package: "swiftapplogin"),
                .product(name: "HTTPTypes", package: "swift-http-types"),
                .product(name: "OpenAPIRuntime", package: "swift-openapi-runtime"),
                .product(name: "OpenAPIURLSession", package: "swift-openapi-urlsession"),
            ]
        ),
        .executableTarget(name: "openapi-null-unions-to-optionals"),
        .plugin(
            name: "GenerateClientFromOpenAPI",
            capability: .buildTool(),
            dependencies: [
                "openapi-null-unions-to-optionals",
                .product(name: "swift-openapi-generator", package: "swift-openapi-generator"),
            ]
        ),
        // The scenarios generate a client from the document beside them, through the plugin an app uses.
        .testTarget(
            name: "SwiftAppKitTests",
            dependencies: [
                "SwiftAppKit",
                .product(name: "AppLogin", package: "swiftapplogin"),
                .product(name: "HTTPTypes", package: "swift-http-types"),
                .product(name: "OpenAPIRuntime", package: "swift-openapi-runtime"),
            ],
            plugins: ["GenerateClientFromOpenAPI"]
        ),
    ]
)
