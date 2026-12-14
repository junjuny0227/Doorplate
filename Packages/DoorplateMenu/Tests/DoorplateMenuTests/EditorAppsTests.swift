import Foundation
import Testing

@testable import DoorplateMenu

struct EditorAppsTests {
  private func lookup(_ installed: [String]) -> (String) -> URL? {
    { installed.contains($0) ? URL(fileURLWithPath: "/Applications/\($0).app") : nil }
  }

  @Test func installedKeepsKnownOrder() {
    let apps = EditorApps.installed(
      lookup: lookup(["dev.zed.Zed", "com.microsoft.VSCode", "com.jetbrains.WebStorm"]))
    #expect(apps.map(\.name) == ["VS Code", "Zed", "WebStorm"])
  }

  @Test func automaticPicksTheFirstInstalled() {
    let resolved = EditorApps.resolved(
      selected: EditorApps.automatic,
      lookup: lookup(["dev.zed.Zed", "com.todesktop.230313mzl4w4u92"]))
    #expect(resolved?.app.name == "Cursor")
    #expect(resolved?.url.path == "/Applications/com.todesktop.230313mzl4w4u92.app")
  }

  @Test func selectedEditorWinsWhileInstalled() {
    let installed = lookup(["com.microsoft.VSCode", "dev.zed.Zed"])
    #expect(EditorApps.resolved(selected: "dev.zed.Zed", lookup: installed)?.app.name == "Zed")
    // A removed or unknown choice falls back to automatic, like the terminal setting.
    #expect(
      EditorApps.resolved(selected: "com.sublimetext.4", lookup: installed)?.app.name == "VS Code")
    #expect(
      EditorApps.resolved(selected: "com.apple.TextEdit", lookup: lookup(["com.apple.TextEdit"]))
        == nil)
  }

  @Test func noEditorInstalled() {
    #expect(EditorApps.installed(lookup: lookup([])).isEmpty)
    #expect(EditorApps.resolved(selected: EditorApps.automatic, lookup: lookup([])) == nil)
  }
}
