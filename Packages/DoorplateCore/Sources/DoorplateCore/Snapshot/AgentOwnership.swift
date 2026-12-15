import Foundation

/// Marks app servers that a coding agent started, and whether that agent still runs (spec 7.6).
/// The environment marker survives the agent; the ancestry does not, because an orphaned
/// server is reparented to launchd.
public enum AgentOwnership {
  public static func adding(
    to entries: [ServerEntry], records: [Int32: ProcessRecord], parents: [Int32: Int32],
    process: (Int32) -> ProcessRecord?
  ) -> [ServerEntry] {
    entries.map { entry in
      guard entry.section == .app, case .process(let pid, _) = entry.target,
        let marker = records[pid]?.agentMarker
      else { return entry }
      var entry = entry
      entry.launchedBy = AgentLaunch(
        agent: marker.agent,
        agentRunning: agentRunning(
          for: pid, marker: marker, parents: parents, process: process))
      return entry
    }
  }

  /// True when an ancestor is a coding agent, or the marker's agent pid is one (a server
  /// started with `nohup` inside a live session). The pid check also guards against reuse.
  static func agentRunning(
    for pid: Int32, marker: AgentMarker, parents: [Int32: Int32],
    process: (Int32) -> ProcessRecord?
  ) -> Bool {
    if AgentLineage.nearestAgent(above: pid, parents: parents, process: process) != nil {
      return true
    }
    guard let agentPID = marker.agentPID, agentPID > 1, agentPID != pid,
      let record = process(agentPID)
    else { return false }
    return ToolDetector.agent(record) != nil
  }
}
