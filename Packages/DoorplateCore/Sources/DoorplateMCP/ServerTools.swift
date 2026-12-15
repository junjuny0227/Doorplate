import DoorplateCore
import Foundation

/// What the tools need from the system; `LiveEnvironment` is the real one, tests use a fake.
public protocol MCPEnvironment: Sendable {
  /// This MCP server's own process ID.
  var selfPID: Int32 { get }
  /// A fresh scan with every section; nil when collecting listeners failed.
  func snapshot() async -> Snapshot?
  func parentIDs() -> [Int32: Int32]
  func process(_ pid: Int32) -> ProcessRecord?
  func stop(_ target: Target, force: Bool) async -> StopOutcome
}

/// A tool call result: text for the agent, and whether it is an error the agent should read.
public struct ToolResult: Sendable, Equatable {
  public var text: String
  public var isError: Bool
  public init(text: String, isError: Bool = false) {
    self.text = text
    self.isError = isError
  }
}

/// The three tools of spec 6.5.
public struct ServerTools: Sendable {
  private let environment: any MCPEnvironment

  public init(environment: any MCPEnvironment) { self.environment = environment }

  public func listServers(includeHidden: Bool) async -> ToolResult {
    guard let snapshot = await environment.snapshot() else { return scanFailed }
    let caller = callerAgent()
    let parents = environment.parentIDs()
    var entries = snapshot.apps + snapshot.docker
    if includeHidden { entries += snapshot.hidden + snapshot.system }
    let servers = entries.sorted { $0.primary.port < $1.primary.port }.map {
      describe($0, caller: caller, parents: parents)
    }
    return json(["servers": servers])
  }

  public func findFreePort(preferred: UInt16?) async -> ToolResult {
    guard let snapshot = await environment.snapshot() else { return scanFailed }
    let used = Set(allEntries(snapshot).flatMap { [$0.primary] + $0.extras }.map(\.port))
    guard let port = FreePort.find(preferred: preferred ?? 3000, used: used) else {
      return ToolResult(text: "No free port found.", isError: true)
    }
    return json([
      "port": Int(port),
      "note":
        "Free among the ports Doorplate can see. Ports of other users' processes may not be "
        + "visible; if binding fails, call find_free_port again with preferred set higher.",
    ])
  }

  public func stopServer(port: UInt16, force: Bool) async -> ToolResult {
    guard let snapshot = await environment.snapshot() else { return scanFailed }
    guard
      let entry = allEntries(snapshot).first(where: {
        ([$0.primary] + $0.extras).contains { $0.port == port }
      })
    else {
      return ToolResult(text: "Nothing is listening on port \(port).", isError: true)
    }
    guard case .process(let pid, _) = entry.target else {
      return ToolResult(
        text:
          "Port \(port) belongs to the Docker container \(entry.title). Doorplate does not stop "
          + "containers for agents; use docker compose, or ask the user.",
        isError: true)
    }
    let parents = environment.parentIDs()
    guard let caller = callerAgent(),
      AgentLineage.isDescendant(pid, of: caller, parents: parents)
    else {
      return ToolResult(
        text:
          "Port \(port) (\(entry.title), PID \(pid)) was not started by you. Do not stop it with "
          + "kill; ask the user whether to stop it.",
        isError: true)
    }
    guard entry.canTerminate else {
      return ToolResult(text: "Doorplate never stops \(entry.title).", isError: true)
    }
    switch await environment.stop(entry.target, force: force) {
    case .stopped, .alreadyGone:
      return json(["stopped": true, "port": Int(port), "name": entry.title])
    case .stillRunning:
      return ToolResult(
        text: "\(entry.title) is still running after the stop signal. Call again with force: true.",
        isError: true)
    case .notPermitted:
      return ToolResult(text: "Not permitted to stop \(entry.title).", isError: true)
    case .failed(let message):
      return ToolResult(text: "Stopping \(entry.title) failed: \(message)", isError: true)
    }
  }

  private var scanFailed: ToolResult {
    ToolResult(text: "Doorplate could not read the open ports.", isError: true)
  }

  private func callerAgent() -> Int32? {
    AgentLineage.caller(
      of: environment.selfPID, parents: environment.parentIDs(), process: environment.process)
  }

  private func allEntries(_ snapshot: Snapshot) -> [ServerEntry] {
    snapshot.apps + snapshot.docker + snapshot.hidden + snapshot.system
  }

  private func describe(_ entry: ServerEntry, caller: Int32?, parents: [Int32: Int32])
    -> [String: Any]
  {
    var row: [String: Any] = [
      "port": Int(entry.primary.port),
      "name": entry.title,
      "kind": kind(entry.section),
      "networkExposed": entry.primary.exposure == .network,
      "stoppable": entry.canTerminate,
    ]
    let others = entry.extras.map { Int($0.port) }
    if !others.isEmpty { row["otherPorts"] = others }
    if entry.likelyHTTP { row["url"] = "http://localhost:\(entry.primary.port)" }
    if let tool = entry.tool { row["tool"] = tool }
    if let image = entry.image { row["image"] = image }
    if let directory = entry.directory { row["directory"] = directory }
    if let branch = entry.branch { row["branch"] = branch }
    if let memory = entry.memoryBytes { row["memoryMB"] = Int(memory / 1_048_576) }
    if let launch = entry.launchedBy {
      row["startedBy"] = launch.agent
      row["leftover"] = launch.isLeftover
    }
    if let started = entry.startedAt {
      row["startedAt"] = ISO8601DateFormatter().string(from: started)
    }
    switch entry.target {
    case .process(let pid, _):
      row["pid"] = Int(pid)
      row["startedByYou"] =
        caller.map { AgentLineage.isDescendant(pid, of: $0, parents: parents) } ?? false
    case .container(let id):
      row["containerID"] = String(id.prefix(12))
      row["startedByYou"] = false
    }
    return row
  }

  private func kind(_ section: Section) -> String {
    switch section {
    case .app: "app"
    case .docker: "container"
    case .system: "system"
    case .hidden(.devTool): "developerTool"
    case .hidden(.otherApp): "otherApp"
    }
  }

  private func json(_ value: [String: Any]) -> ToolResult {
    let data =
      (try? JSONSerialization.data(
        withJSONObject: value, options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data()
    return ToolResult(text: String(decoding: data, as: UTF8.self))
  }
}
