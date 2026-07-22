// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to
// build this Swift package and, for a Flutter plugin, enables Swift Package
// Manager support alongside the existing CocoaPods podspec.

import PackageDescription

let package = Package(
    name: "local_biometrics_manager",
    platforms: [
        .iOS("12.0")
    ],
    products: [
        .library(name: "local-biometrics-manager", targets: ["local_biometrics_manager"])
    ],
    dependencies: [],
    targets: [
        .target(
            name: "local_biometrics_manager",
            dependencies: []
        )
    ]
)
