import DoorplateMCP
import Foundation

// doorplate-mcp: the MCP server coding agents start over stdio (spec 6.5). Standard output
// carries JSON-RPC responses only.
let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
let server = MCPServer(tools: ServerTools(environment: LiveEnvironment()), version: version)

while let line = readLine(strippingNewline: true) {
  guard !line.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
  if let response = await server.handle(line) {
    FileHandle.standardOutput.write(Data((response + "\n").utf8))
  }
}
