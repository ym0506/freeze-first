// swift-tools-version:5.9
import PackageDescription

let package = Package(
  name: "FreezeFirstCore",
  defaultLocalization: "en",
  platforms: [.iOS(.v17), .macOS(.v14)],
  products: [
    .library(name: "FreezeFirstCore", targets: ["FreezeFirstCore"]),
  ],
  targets: [
    .target(name: "FreezeFirstCore"),
    .testTarget(name: "FreezeFirstCoreTests", dependencies: ["FreezeFirstCore"]),
  ]
)
