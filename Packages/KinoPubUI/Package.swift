// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
  name: "KinoPubUI",
  platforms: [.macOS(.v26), .iOS(.v26), .tvOS(.v26)],
  products: [
    .library(
      name: "KinoPubUI",
      targets: ["KinoPubUI", "KinoPubPlayer"])
  ],
  dependencies: [
    .package(name: "KinoPubBackend", path: "../KinoPubBackend"),
  ],
  targets: [
    .target(
      name: "KinoPubUI",
      dependencies: [
        .product(name: "KinoPubBackend", package: "KinoPubBackend"),
      ]),
    // Foundation-only player policies (sleep timer, gesture math); tested with `swift test`.
    .target(name: "KinoPubPlayer"),
    .testTarget(
      name: "KinoPubUITests",
      dependencies: ["KinoPubUI"]),
    .testTarget(
      name: "KinoPubPlayerTests",
      dependencies: ["KinoPubPlayer"])
  ]
  ,
  swiftLanguageModes: [.v5]
)
