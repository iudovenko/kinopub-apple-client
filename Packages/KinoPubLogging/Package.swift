// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "KinoPubLogging",
    platforms: [.macOS(.v26), .iOS(.v26), .tvOS(.v26)],
    products: [
        .library(
            name: "KinoPubLogging",
            targets: ["KinoPubLogging"])
    ],
    targets: [
        .target(
            name: "KinoPubLogging"),
        .testTarget(
            name: "KinoPubLoggingTests",
            dependencies: ["KinoPubLogging"])
    ]
  ,
  swiftLanguageModes: [.v5]
)
