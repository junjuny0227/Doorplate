import DoorplateCore
import Foundation
import Testing

@testable import DoorplateMCP

final class FakeEnvironment: MCPEnvironment, @unchecked Sendable {
  private let lock = NSLock()
  private var stopped: [(Target, Bool)] = []
  let snapshotValue: Snapshot?
  let parents: [Int32: Int32]
  let records: [Int32: ProcessRecord]
  let outcome: StopOutcome

  init(
    snapshot: Snapshot?, parents: [Int32: Int32], records: [Int32: ProcessRecord] = [:],
    outcome: StopOutcome = .stopped
  ) {
    snapshotValue = snapshot
    self.parents = parents
    self.records = records
    self.outcome = outcome
  }

  var selfPID: Int32 { 40 }
  var stops: [(Target, Bool)] { lock.withLock { stopped } }
  func snapshot() async -> Snapshot? { snapshotValue }
  func parentIDs() -> [Int32: Int32] { parents }
  func process(_ pid: Int32) -> ProcessRecord? { records[pid] }
  func stop(_ target: Target, force: Bool) async -> StopOutcome {
    lock.withLock { stopped.append((target, force)) }
    return outcome
  }
}

private let started = Date(timeIntervalSince1970: 1_000)

func server(
  _ port: UInt16, pid: Int32, title: String, section: Section = .app, extras: [UInt16] = [],
  canTerminate: Bool = true
) -> ServerEntry {
  ServerEntry(
    id: "pid:\(pid)", target: .process(pid: pid, startedAt: started), section: section,
    title: title, tool: "node", primary: PortBinding(port: port, exposure: .loopback),
    extras: extras.map { PortBinding(port: $0, exposure: .loopback) },
    directory: "/Users/dev/\(title)", branch: "main", startedAt: started, likelyHTTP: true,
    canTerminate: canTerminate, memoryBytes: 52_428_800)
}

let container = ServerEntry(
  id: "docker:abc", target: .container(id: "abcdef1234567890"), section: .docker, title: "db",
  tool: "postgres", image: "postgres:16", primary: PortBinding(port: 5432, exposure: .network),
  likelyHTTP: false, canTerminate: true)

// 20 is the calling agent (claude); 40 is doorplate-mcp; 60 the agent's server; 70 the user's.
let lineage: [Int32: Int32] = [10: 1, 20: 10, 40: 20, 50: 20, 60: 50, 70: 10]
let agentRecords: [Int32: ProcessRecord] = [
  20: ProcessRecord(pid: 20, name: "claude", executablePath: "/usr/local/bin/claude")
]

func snapshot(apps: [ServerEntry], hidden: [ServerEntry] = []) -> Snapshot {
  Snapshot(
    apps: apps, system: [], docker: [container], hidden: hidden, dockerStatus: .ok,
    badgeCount: apps.count, hasLongRunning: false, scannedAt: started)
}

private func decode(_ result: ToolResult) throws -> [String: Any] {
  try #require(JSONSerialization.jsonObject(with: Data(result.text.utf8)) as? [String: Any])
}

@Test func listMarksWhatTheAgentStarted() async throws {
  let tools = ServerTools(
    environment: FakeEnvironment(
      snapshot: snapshot(
        apps: [server(5173, pid: 70, title: "admin"), server(3000, pid: 60, title: "api")],
        hidden: [server(63902, pid: 20, title: "Claude Code", section: .hidden(.devTool))]),
      parents: lineage, records: agentRecords))
  let servers = try #require(
    try decode(await tools.listServers(includeHidden: false))["servers"] as? [[String: Any]])
  #expect(servers.map { $0["port"] as? Int } == [3000, 5173, 5432])
  #expect(servers.map { $0["startedByYou"] as? Bool } == [true, false, false])
  #expect(servers[0]["url"] as? String == "http://localhost:3000")
  #expect(servers[0]["memoryMB"] as? Int == 50)
  #expect(servers[0]["directory"] as? String == "/Users/dev/api")
  #expect(servers[2]["kind"] as? String == "container")
  let all = try #require(
    try decode(await tools.listServers(includeHidden: true))["servers"] as? [[String: Any]])
  #expect(all.last?["kind"] as? String == "developerTool")
}

@Test func listNamesTheAgentAndLeftovers() async throws {
  var leftover = server(4000, pid: 80, title: "old")
  leftover.launchedBy = AgentLaunch(agent: "Codex", agentRunning: false)
  var owned = server(3000, pid: 60, title: "api")
  owned.launchedBy = AgentLaunch(agent: "Claude Code", agentRunning: true)
  let tools = ServerTools(
    environment: FakeEnvironment(
      snapshot: snapshot(apps: [owned, leftover, server(5173, pid: 70, title: "admin")]),
      parents: lineage, records: agentRecords))
  let servers = try #require(
    try decode(await tools.listServers(includeHidden: false))["servers"] as? [[String: Any]])
  #expect(servers.map { $0["startedBy"] as? String } == ["Claude Code", "Codex", nil, nil])
  #expect(servers.map { $0["leftover"] as? Bool } == [false, true, nil, nil])
  // A leftover is not the caller's descendant, so it stays unstoppable for the agent.
  #expect(servers[1]["startedByYou"] as? Bool == false)
}

@Test func freePortAvoidsHiddenAndExtraPortsToo() async throws {
  let tools = ServerTools(
    environment: FakeEnvironment(
      snapshot: snapshot(
        apps: [server(3000, pid: 60, title: "api", extras: [3001])],
        hidden: [server(3002, pid: 20, title: "Claude Code", section: .hidden(.devTool))]),
      parents: lineage))
  #expect(try decode(await tools.findFreePort(preferred: nil))["port"] as? Int == 3003)
  #expect(try decode(await tools.findFreePort(preferred: 5432))["port"] as? Int == 5433)
}

@Test func stopsOnlyTheAgentsOwnServer() async throws {
  let environment = FakeEnvironment(
    snapshot: snapshot(apps: [
      server(3000, pid: 60, title: "api", extras: [9229]), server(5173, pid: 70, title: "admin"),
    ]),
    parents: lineage, records: agentRecords)
  let tools = ServerTools(environment: environment)

  let refused = await tools.stopServer(port: 5173, force: false)
  #expect(refused.isError)
  #expect(refused.text.contains("not started by you"))
  #expect(environment.stops.isEmpty)

  // An extra port finds its server too.
  let stopped = await tools.stopServer(port: 9229, force: true)
  #expect(!stopped.isError)
  #expect(environment.stops.map(\.0) == [.process(pid: 60, startedAt: started)])
  #expect(environment.stops.map(\.1) == [true])
}

@Test func refusesContainersUnstoppableRowsAndUnknownPorts() async {
  let environment = FakeEnvironment(
    snapshot: snapshot(apps: [server(3000, pid: 60, title: "colima", canTerminate: false)]),
    parents: lineage, records: agentRecords)
  let tools = ServerTools(environment: environment)
  #expect(await tools.stopServer(port: 5432, force: false).text.contains("Docker container"))
  #expect(await tools.stopServer(port: 3000, force: false).text.contains("never stops"))
  #expect(await tools.stopServer(port: 4000, force: false).text.contains("Nothing is listening"))
  #expect(environment.stops.isEmpty)
}

@Test func reportsAServerThatKeepsRunning() async {
  let tools = ServerTools(
    environment: FakeEnvironment(
      snapshot: snapshot(apps: [server(3000, pid: 60, title: "api")]), parents: lineage,
      records: agentRecords, outcome: .stillRunning))
  let result = await tools.stopServer(port: 3000, force: false)
  #expect(result.isError)
  #expect(result.text.contains("force: true"))
}

@Test func failedScanIsAnError() async {
  let tools = ServerTools(environment: FakeEnvironment(snapshot: nil, parents: lineage))
  #expect(await tools.listServers(includeHidden: false).isError)
  #expect(await tools.findFreePort(preferred: nil).isError)
  #expect(await tools.stopServer(port: 3000, force: false).isError)
}
