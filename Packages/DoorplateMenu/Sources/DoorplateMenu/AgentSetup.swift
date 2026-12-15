import Foundation

/// Commands that register Doorplate's MCP server with a coding agent (spec 6.5), shown in
/// Settings with a copy button.
public enum AgentSetup {
  public struct Command: Equatable, Sendable {
    public var agent: String
    public var text: String
  }

  /// The server lives next to the app binary; `appURL` is the running app's bundle.
  public static func commands(appURL: URL) -> [Command] {
    let server = quoted(appURL.appendingPathComponent("Contents/MacOS/doorplate-mcp").path)
    return [
      Command(agent: "Claude Code", text: "claude mcp add --scope user doorplate -- \(server)"),
      Command(agent: "Codex", text: "codex mcp add doorplate -- \(server)"),
    ]
  }

  /// Single-quotes a path for the shell when it needs it (an app moved to a folder with spaces).
  static func quoted(_ path: String) -> String {
    let safe = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "/._-+@"))
    guard path.unicodeScalars.contains(where: { !safe.contains($0) }) else { return path }
    return "'" + path.replacingOccurrences(of: "'", with: #"'\''"#) + "'"
  }
}
