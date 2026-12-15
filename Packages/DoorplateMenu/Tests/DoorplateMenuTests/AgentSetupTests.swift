import Foundation
import Testing

@testable import DoorplateMenu

struct AgentSetupTests {
  @Test func commandsPointInsideTheRunningApp() {
    let commands = AgentSetup.commands(appURL: URL(fileURLWithPath: "/Applications/Doorplate.app"))
    #expect(commands.map(\.agent) == ["Claude Code", "Codex"])
    #expect(
      commands[0].text
        == "claude mcp add --scope user doorplate -- /Applications/Doorplate.app/Contents/MacOS/doorplate-mcp"
    )
    #expect(
      commands[1].text
        == "codex mcp add doorplate -- /Applications/Doorplate.app/Contents/MacOS/doorplate-mcp")
  }

  @Test func pathsWithSpacesOrQuotesAreQuoted() {
    let moved = AgentSetup.commands(
      appURL: URL(fileURLWithPath: "/Users/dev/My Apps/Doorplate.app"))
    #expect(
      moved[1].text.hasSuffix("-- '/Users/dev/My Apps/Doorplate.app/Contents/MacOS/doorplate-mcp'"))
    #expect(AgentSetup.quoted("/tmp/it's") == #"'/tmp/it'\''s'"#)
  }
}
