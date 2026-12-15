import DoorplateCore
import Testing

@testable import DoorplateMCP

private func record(_ pid: Int32, _ path: String, _ args: [String]) -> ProcessRecord {
  ProcessRecord(pid: pid, name: path, executablePath: path, arguments: args)
}

// 1 launchd -> 10 shell -> 20 claude -> 30 npx -> 40 doorplate-mcp
//                                    -> 50 sh -> 60 node (server the agent started)
// 10 shell -> 70 node (server the user started)
private let parents: [Int32: Int32] = [10: 1, 20: 10, 30: 20, 40: 30, 50: 20, 60: 50, 70: 10]
private let processes: [Int32: ProcessRecord] = [
  10: record(10, "/bin/zsh", ["-zsh"]),
  20: record(20, "/Users/dev/.local/share/claude/versions/2.1.332", ["claude"]),
  30: record(30, "/opt/homebrew/bin/node", ["node", "/opt/homebrew/bin/npx", "doorplate"]),
  40: record(40, "/Applications/Doorplate.app/Contents/MacOS/doorplate-mcp", ["doorplate-mcp"]),
]

@Test func callerIsTheNearestAgentAncestor() {
  #expect(AgentLineage.caller(of: 40, parents: parents, process: { processes[$0] }) == 20)
}

@Test func callerFallsBackToTheParentWithoutAnAgent() {
  #expect(AgentLineage.caller(of: 40, parents: parents, process: { _ in nil }) == 30)
  // Started by launchd or with no parent: nobody may stop anything.
  #expect(AgentLineage.caller(of: 10, parents: parents, process: { _ in nil }) == nil)
  #expect(AgentLineage.caller(of: 99, parents: parents, process: { _ in nil }) == nil)
}

@Test func onlyDescendantsBelongToTheAgent() {
  #expect(AgentLineage.isDescendant(60, of: 20, parents: parents))
  #expect(!AgentLineage.isDescendant(70, of: 20, parents: parents))
  #expect(!AgentLineage.isDescendant(20, of: 20, parents: parents))
  #expect(!AgentLineage.isDescendant(60, of: 1, parents: parents))
}

@Test func lineageSurvivesParentCycles() {
  let cycle: [Int32: Int32] = [5: 6, 6: 5]
  #expect(!AgentLineage.isDescendant(5, of: 9, parents: cycle))
  #expect(AgentLineage.caller(of: 5, parents: cycle, process: { _ in nil }) == 6)
}

@Test func freePortSkipsUsedPortsAndWraps() {
  #expect(FreePort.find(used: []) == 3000)
  #expect(FreePort.find(preferred: 3000, used: [3000, 3001]) == 3002)
  #expect(FreePort.find(preferred: 80, used: []) == 1024)
  #expect(FreePort.find(preferred: 65_535, used: [65_535]) == 1024)
  #expect(FreePort.find(preferred: 2000, used: Set(1024...UInt16.max)) == nil)
}
