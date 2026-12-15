enum ProcessArguments {
  static func parse(_ buffer: [UInt8]) -> (executable: String, arguments: [String])? {
    let headerSize = MemoryLayout<Int32>.size
    guard buffer.count >= headerSize,
      let pathEnd = buffer[headerSize...].firstIndex(of: 0)
    else { return nil }
    let argc = buffer.withUnsafeBytes { Int($0.loadUnaligned(as: Int32.self)) }
    let executable = String(decoding: buffer[headerSize..<pathEnd], as: UTF8.self)
    var cursor = pathEnd + 1
    while cursor < buffer.count && buffer[cursor] == 0 { cursor += 1 }
    var arguments: [String] = []
    // Stop at rewritten-title padding; never walk past argc into the environment.
    while cursor < buffer.count && buffer[cursor] != 0 && arguments.count < argc {
      let start = cursor
      while cursor < buffer.count && buffer[cursor] != 0 { cursor += 1 }
      guard cursor < buffer.count else { break }
      arguments.append(String(decoding: buffer[start..<cursor], as: UTF8.self))
      cursor += 1
    }
    return (executable, arguments)
  }

  /// Environment keys that mark a process as started inside a coding agent (spec 7.3), in
  /// priority order: an agent started by another agent carries both, and the inner one is
  /// listed first.
  static let agentKeys: [(keys: [String], agent: String)] = [
    (["CLAUDECODE", "CLAUDE_CODE_SESSION_ID"], "Claude Code"),
    (["CODEX_SESSION_ID", "CODEX_THREAD_ID"], "Codex"),
    (["HERMES_SESSION_ID"], "Hermes"),
  ]

  /// Reads the agent marker from the environment strings after the arguments. Only the key
  /// names above are compared, and only `CLAUDE_PID`'s number is read: environment values can
  /// hold tokens and never leave this function. Strings are scanned from the executable path
  /// on because processes that rewrite their title (spec 7.3) shift where the arguments end.
  static func agentMarker(_ buffer: [UInt8]) -> AgentMarker? {
    let headerSize = MemoryLayout<Int32>.size
    guard buffer.count > headerSize else { return nil }
    var found: Set<String> = []
    var claudePID: Int32?
    var cursor = headerSize
    while cursor < buffer.count {
      let start = cursor
      while cursor < buffer.count && buffer[cursor] != 0 { cursor += 1 }
      let string = buffer[start..<cursor]
      cursor += 1
      guard let equals = string.firstIndex(of: UInt8(ascii: "=")) else { continue }
      let key = String(decoding: string[start..<equals], as: UTF8.self)
      if key == "CLAUDE_PID" {
        claudePID = Int32(String(decoding: string[(equals + 1)...], as: UTF8.self))
      } else if agentKeys.contains(where: { $0.keys.contains(key) }) {
        found.insert(key)
      }
    }
    guard let match = agentKeys.first(where: { !found.isDisjoint(with: $0.keys) }) else {
      return nil
    }
    return AgentMarker(
      agent: match.agent, agentPID: match.agent == "Claude Code" ? claudePID : nil)
  }
}
