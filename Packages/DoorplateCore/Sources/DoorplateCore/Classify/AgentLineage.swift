/// Process ancestry questions about coding agents: which agent called the MCP server and may
/// stop which processes (spec 6.5), and whether an agent-started server still has its agent
/// (spec 7.6).
public enum AgentLineage {
  /// The agent that started this MCP server: the nearest ancestor that is a coding agent
  /// (spec 7.5), else the direct parent. Agents may launch MCP servers through `npx` or a shell.
  /// nil when the parent is launchd or unknown, so nothing becomes stoppable.
  public static func caller(
    of pid: Int32, parents: [Int32: Int32], process: (Int32) -> ProcessRecord?
  ) -> Int32? {
    guard let parent = parents[pid], parent > 1 else { return nil }
    return nearestAgent(above: pid, parents: parents, process: process) ?? parent
  }

  /// The closest ancestor of `pid` (below launchd) that is a coding agent, or nil.
  public static func nearestAgent(
    above pid: Int32, parents: [Int32: Int32], process: (Int32) -> ProcessRecord?
  ) -> Int32? {
    var current = parents[pid]
    var seen: Set<Int32> = [pid]
    while let ancestor = current, ancestor > 1, seen.insert(ancestor).inserted {
      if let record = process(ancestor), ToolDetector.agent(record) != nil { return ancestor }
      current = parents[ancestor]
    }
    return nil
  }

  /// True when `pid` is a child, grandchild, ... of `ancestor` (never the ancestor itself).
  public static func isDescendant(_ pid: Int32, of ancestor: Int32, parents: [Int32: Int32])
    -> Bool
  {
    guard ancestor > 1 else { return false }
    var current = parents[pid]
    var seen: Set<Int32> = [pid]
    while let next = current, seen.insert(next).inserted {
      if next == ancestor { return true }
      if next <= 1 { return false }
      current = parents[next]
    }
    return false
  }
}
