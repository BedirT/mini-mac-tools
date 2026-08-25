// swift-tools-version: 6.2

import PackageDescription

let package = Package(
  name: "Grain",
  platforms: [.macOS(.v14)],
  products: [
    .executable(name: "Grain", targets: ["Grain"])
  ],
  targets: [
    .executableTarget(
      name: "Grain",
      exclude: ["Analysis"],
      swiftSettings: [
        .defaultIsolation(MainActor.self),
        .enableUpcomingFeature("StrictConcurrency"),
      ]
    ),
    .testTarget(
      name: "GrainTests",
      dependencies: ["Grain"]
    ),
  ]
)
