// swift-tools-version: 6.0
import PackageDescription
import Foundation

// Info.plist is embedded into the executable (__TEXT,__info_plist) so that
// macOS shows the Automation permission text even when run straight from Xcode.
let packageRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().path
let infoPlist = "\(packageRoot)/Support/Info.plist"

let package = Package(
    name: "Stylus",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "Stylus", targets: ["Stylus"])
    ],
    targets: [
        .executableTarget(
            name: "Stylus",
            path: "Sources/Stylus",
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", infoPlist
                ])
            ]
        )
    ],
    swiftLanguageModes: [.v5]
)
