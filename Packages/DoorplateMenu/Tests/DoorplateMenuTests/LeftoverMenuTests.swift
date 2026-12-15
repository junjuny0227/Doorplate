import AppKit
import DoorplateCore
import Testing

@testable import DoorplateMenu

@MainActor private final class Recorder: MenuCommandHandler {
  var commands: [MenuCommand] = []
  func perform(_ command: MenuCommand) { commands.append(command) }
}

private func launched(
  _ base: ServerEntry, by agent: String = "Codex", running: Bool
) -> ServerEntry {
  var entry = base
  entry.launchedBy = AgentLaunch(agent: agent, agentRunning: running)
  return entry
}

@Suite @MainActor struct LeftoverMenuTests {
  private let handler = Recorder()
  private let builder: MenuBuilder
  private let menu = NSMenu()

  init() {
    _ = NSApplication.shared
    builder = MenuBuilder(handler: handler, home: "/Users/dev", now: { menuNow })
  }

  private var ids: [String] {
    menu.items.filter { !$0.isAlternate }.compactMap { $0.identifier?.rawValue }
  }
  private func item(_ id: String) throws -> NSMenuItem {
    try #require(menu.items.first { $0.identifier?.rawValue == id && !$0.isAlternate })
  }

  private func populate(_ apps: [ServerEntry], state: MenuState = MenuState()) {
    builder.populate(menu, outcome: outcome(apps: apps), state: state)
  }

  private var sample: [ServerEntry] {
    [
      launched(entry(port: 3000, title: "api", id: "pid:101", pid: 101), running: true),
      launched(
        entry(port: 4000, title: "old", id: "pid:102", pid: 102, directory: "/Users/dev/old"),
        running: false),
      entry(
        port: 5173, title: "web", id: "pid:103", pid: 103, directory: "/Users/dev/web",
        root: "/Users/dev/web"),
      launched(
        entry(
          port: 8000, title: "gone", id: "pid:104", pid: 104, directory: "/Users/dev/gone",
          canTerminate: false), by: "Hermes", running: false),
    ]
  }

  @Test func leftoversGetTheirOwnSectionBelowApps() throws {
    populate(sample)
    #expect(
      ids == [
        "header", "pid:101", "pid:103", "leftovers.separator", "leftovers.header", "pid:102",
        "pid:104", "leftovers.stop", "footer.separator", "update", "settings", "quit",
      ])
    #expect(try item("leftovers.header").title == "Left by coding agents")
    #expect(try !item("leftovers.header").isEnabled)
    // The header still counts every server, leftovers included.
    #expect(menu.items[0].title == "Running · 4")
  }

  @Test func cleanUpStopsOnlyStoppableLeftoversAndIsRed() throws {
    populate(sample)
    let stop = try item("leftovers.stop")
    #expect(stop.title == "Clean Up (1)")
    #expect(
      stop.attributedTitle?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
        == .systemRed)
    let action = try #require(stop.action)
    #expect(NSApp.sendAction(action, to: stop.target, from: stop))
    guard case .stopLeftovers(let refs) = handler.commands.last else {
      Issue.record("expected stopLeftovers")
      return
    }
    #expect(refs.map(\.id) == ["pid:102"])
  }

  @Test func noCleanUpWhileEverythingIsStoppingOrUnstoppable() {
    var state = MenuState()
    state.stopping = ["pid:102"]
    populate(sample, state: state)
    #expect(!ids.contains("leftovers.stop"))
    #expect(ids.contains("leftovers.header"))
  }

  @Test func noSectionWithoutLeftovers() {
    populate([sample[0], sample[2]])
    #expect(!ids.contains { $0.hasPrefix("leftovers") })
  }

  @Test func submenuNamesTheAgent() throws {
    populate(sample)
    let owned = try #require(try item("pid:101").submenu?.items.first)
    #expect(owned.title == "Started by Codex")
    #expect(!owned.isEnabled)
    let left = try #require(try item("pid:104").submenu?.items.first)
    #expect(left.title == "Started by Hermes · session ended")
    #expect(try item("pid:103").submenu?.items.first?.identifier?.rawValue != "agent")
  }
}
