// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "DoorplateCore",
  platforms: [.macOS(.v14)],
  products: [
    .library(name: "DoorplateCore", targets: ["DoorplateCore"]),
    .executable(name: "doorplate-scan", targets: ["doorplate-scan"]),
    .library(name: "DoorplateMCP", targets: ["DoorplateMCP"]),
    .executable(name: "doorplate-mcp", targets: ["doorplate-mcp"]),
  ],
  targets: [
    .target(name: "DoorplateCore"),
    .executableTarget(name: "doorplate-scan", dependencies: ["DoorplateCore"]),
    .testTarget(name: "DoorplateCoreTests", dependencies: ["DoorplateCore"]),
    // MCP server for coding agents (spec 6.5); Foundation only, like Core.
    .target(name: "DoorplateMCP", dependencies: ["DoorplateCore"]),
    .executableTarget(name: "doorplate-mcp", dependencies: ["DoorplateMCP"]),
    .testTarget(name: "DoorplateMCPTests", dependencies: ["DoorplateMCP", "DoorplateCore"]),
  ]
)
