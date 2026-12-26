// swift-tools-version: 6.2
import PackageDescription

let strictSettings: [SwiftSetting] = [
  .enableUpcomingFeature("ExistentialAny"),
  .enableUpcomingFeature("InternalImportsByDefault"),
]

let package = Package(
  name: "unfocused",
  platforms: [.macOS(.v26)],
  products: [
    // UI-free domain core (ADR 0005); the app and a future CLI both depend on it.
    .library(name: "UnfocusedCore", targets: ["UnfocusedCore"]),
    .executable(name: "Unfocused", targets: ["Unfocused"]),
    // Agent access over MCP/stdio (ADR 0007, ADR 0008).
    .executable(name: "unfocused-mcp", targets: ["unfocused-mcp"]),
    // Runs the Reasoner's example set against the real on-device model (`make reasoner-examples`).
    .executable(name: "reasoner-examples", targets: ["ReasonerExamples"]),
  ],
  dependencies: [
    .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.11.1")
  ],
  targets: [
    .target(
      name: "UnfocusedCore",
      dependencies: [.product(name: "GRDB", package: "GRDB.swift")],
      swiftSettings: strictSettings
    ),
    // The Reasoner on Apple's on-device model, kept apart from the UI-free Core.
    .target(
      name: "UnfocusedReasoner",
      dependencies: ["UnfocusedCore"],
      swiftSettings: strictSettings
    ),
    .executableTarget(
      name: "Unfocused",
      dependencies: ["UnfocusedCore", "UnfocusedReasoner", "UnfocusedChangeSignal"],
      swiftSettings: strictSettings
    ),
    // How `unfocused-mcp` tells the app that it wrote (ADR 0008); both ends of a Darwin notification.
    .target(
      name: "UnfocusedChangeSignal",
      swiftSettings: strictSettings
    ),
    // The protocol layer and tools of `unfocused-mcp`, kept in a library so tests can drive it.
    .target(
      name: "UnfocusedMCP",
      dependencies: ["UnfocusedCore"],
      swiftSettings: strictSettings
    ),
    .executableTarget(
      name: "unfocused-mcp",
      dependencies: ["UnfocusedCore", "UnfocusedMCP", "UnfocusedChangeSignal"],
      swiftSettings: strictSettings
    ),
    .executableTarget(
      name: "ReasonerExamples",
      dependencies: ["UnfocusedCore", "UnfocusedReasoner"],
      swiftSettings: strictSettings
    ),
    .testTarget(
      name: "UnfocusedCoreTests",
      dependencies: ["UnfocusedCore"],
      swiftSettings: strictSettings
    ),
    .testTarget(
      name: "UnfocusedChangeSignalTests",
      dependencies: ["UnfocusedChangeSignal"],
      swiftSettings: strictSettings
    ),
    .testTarget(
      name: "UnfocusedMCPTests",
      dependencies: ["UnfocusedCore", "UnfocusedMCP"],
      swiftSettings: strictSettings
    ),
  ]
)
