// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "NotesPublisher",
    platforms: [
        .macOS(.v15),
        .iOS(.v18)
    ],
    products: [
        .executable(name: "NotesPublisher", targets: ["NotesPublisher"])
    ],
    dependencies: [
        .package(url: "https://github.com/weichsel/ZIPFoundation.git", from: "0.9.0"),
    ],
    targets: [
        .executableTarget(
            name: "NotesPublisher",
            dependencies: [
                "ZIPFoundation"
            ],
            path: "Shared"
        )
    ]
)
