import DoorplateCore
import Foundation
import Testing

private let started = Date(timeIntervalSince1970: 1_000)

private func entry(_ pid: Int32, section: Section = .app) -> ServerEntry {
  ServerEntry(
    id: "pid:\(pid)", target: .process(pid: pid, startedAt: started), section: section,
    title: "api", primary: PortBinding(port: UInt16(3000 + pid), exposure: .loopback),
    likelyHTTP: true, canTerminate: true)
}

private func record(
  _ pid: Int32, _ path: String, argv0: String? = nil, marker: AgentMarker? = nil
) -> ProcessRecord {
  let name = (path as NSString).lastPathComponent
  return ProcessRecord(
    pid: pid, name: name, executablePath: path, arguments: [argv0 ?? name], agentMarker: marker)
}

// 1 launchd -> 20 claude -> 30 zsh -> 40 node (agent alive)
// 1 launchd -> 50 node (session ended), 60 node (user's own, no marker)
// 70 node -> nohup'd by claude 20 (parent launchd, CLAUDE_PID=20)
// 80 node -> CLAUDE_PID=90, but 90 is now an unrelated process (pid reuse)
private let parents: [Int32: Int32] = [20: 1, 30: 20, 40: 30, 50: 1, 60: 1, 70: 1, 80: 1, 90: 1]
private let records: [Int32: ProcessRecord] = [
  20: record(20, "/Users/dev/.local/share/claude/versions/2.1.332", argv0: "claude"),
  30: record(30, "/bin/zsh", marker: AgentMarker(agent: "Claude Code", agentPID: 20)),
  40: record(40, "/opt/homebrew/bin/node", marker: AgentMarker(agent: "Claude Code", agentPID: 20)),
  50: record(50, "/opt/homebrew/bin/node", marker: AgentMarker(agent: "Hermes")),
  60: record(60, "/opt/homebrew/bin/node"),
  70: record(70, "/opt/homebrew/bin/node", marker: AgentMarker(agent: "Claude Code", agentPID: 20)),
  80: record(80, "/opt/homebrew/bin/node", marker: AgentMarker(agent: "Claude Code", agentPID: 90)),
  90: record(90, "/usr/bin/python3"),
]

private func launches(_ pids: [Int32], section: Section = .app) -> [AgentLaunch?] {
  AgentOwnership.adding(
    to: pids.map { entry($0, section: section) }, records: records, parents: parents,
    process: { records[$0] }
  ).map(\.launchedBy)
}

@Test func agentAncestorKeepsTheServerOwned() {
  #expect(launches([40]) == [AgentLaunch(agent: "Claude Code", agentRunning: true)])
}

@Test func reparentedServerIsALeftover() {
  let launch = launches([50])[0]
  #expect(launch == AgentLaunch(agent: "Hermes", agentRunning: false))
  #expect(launch?.isLeftover == true)
}

@Test func serversWithoutAMarkerAreNotTouched() {
  #expect(launches([60]) == [nil])
}

@Test func claudePIDFindsALiveAgentAfterNohup() {
  #expect(launches([70]) == [AgentLaunch(agent: "Claude Code", agentRunning: true)])
}

@Test func reusedAgentPIDDoesNotCount() {
  #expect(launches([80]) == [AgentLaunch(agent: "Claude Code", agentRunning: false)])
}

@Test func onlyAppServersAreMarked() {
  #expect(launches([50], section: .hidden(.devTool)) == [nil])
  #expect(launches([50], section: .system) == [nil])
}

@Test func parentCyclesEndTheWalk() {
  let cycle: [Int32: Int32] = [50: 51, 51: 50]
  let result = AgentOwnership.adding(
    to: [entry(50)], records: records, parents: cycle, process: { records[$0] })
  #expect(result[0].launchedBy?.agentRunning == false)
}
