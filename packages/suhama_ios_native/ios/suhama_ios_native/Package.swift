// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "suhama_ios_native",
    platforms: [.iOS("15.0")],
    products: [
        .library(
            name: "suhama-ios-native",
            targets: ["suhama_ios_native"]
        )
    ],
    targets: [
        .binaryTarget(
            name: "SuhamaNcnn",
            path: "Frameworks/SuhamaNcnn.xcframework"
        ),
        .binaryTarget(
            name: "SuhamaOpenmp",
            path: "Frameworks/SuhamaOpenmp.xcframework"
        ),
        .target(
            name: "suhama_ios_native",
            dependencies: [
                "SuhamaNcnn",
                "SuhamaOpenmp"
            ],
            path: "Sources/suhama_ios_native"
        )
    ]
)
