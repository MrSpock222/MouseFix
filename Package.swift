// swift-tools-version:5.9
//
// MouseFix – a re-implementation of the feature set and UI of Mac Mouse Fix
// (https://github.com/noah-nuebling/mac-mouse-fix, © Noah Nuebling, MMF License).
// See README.md for attribution details.

import PackageDescription

let package = Package(
    name: "MouseFix",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "MouseFix", targets: ["MouseFix"]),
    ],
    targets: [
        /// Thin C layer around private macOS APIs (symbolic hot keys, IOHIDEvent, SkyLight).
        /// All symbols are resolved at runtime via dlsym, so nothing private is linked.
        .target(
            name: "CMouseFixPrivate",
            path: "Sources/CMouseFixPrivate"
        ),
        .executableTarget(
            name: "MouseFix",
            dependencies: ["CMouseFixPrivate"],
            path: "Sources/MouseFix",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Carbon"),
                .linkedFramework("IOKit"),
                .linkedFramework("ServiceManagement"),
            ]
        ),
    ]
)
