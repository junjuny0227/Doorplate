import AppKit
import DoorplateMenu

@MainActor final class ActionPerformer: MenuCommandHandler {
  private let coordinator: StopCoordinator
  private let prompter: any StopPrompter
  private let terminalBundleID: () -> String
  private let editorBundleID: () -> String
  private let openSettings: () -> Void
  private let checkForUpdates: () -> Void
  private let quit: () -> Void

  init(
    coordinator: StopCoordinator, prompter: any StopPrompter,
    terminalBundleID: @escaping () -> String = { "com.apple.Terminal" },
    editorBundleID: @escaping () -> String = { EditorApps.automatic },
    openSettings: @escaping () -> Void, checkForUpdates: @escaping () -> Void,
    quit: @escaping () -> Void
  ) {
    self.coordinator = coordinator
    self.prompter = prompter
    self.terminalBundleID = terminalBundleID
    self.editorBundleID = editorBundleID
    self.openSettings = openSettings
    self.checkForUpdates = checkForUpdates
    self.quit = quit
  }

  func perform(_ command: MenuCommand) {
    switch command {
    case .openSettings: openSettings()
    case .checkForUpdates: checkForUpdates()
    case .quit: quit()
    case .openInBrowser(let url), .openUpdatePage(let url):
      if !NSWorkspace.shared.open(url) { reportOpenFailure(url.absoluteString) }
    case .revealInFinder(let path):
      guard FileManager.default.fileExists(atPath: path) else {
        reportOpenFailure(path)
        return
      }
      NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    case .openInTerminal(let path):
      open(path, with: TerminalApps.resolved(selected: terminalBundleID(), lookup: Self.lookup))
    case .openInEditor(let path):
      // The menu shows the item only while an editor is installed; one removed meanwhile beeps.
      guard let editor = EditorApps.resolved(selected: editorBundleID(), lookup: Self.lookup) else {
        reportOpenFailure(path)
        return
      }
      open(path, with: editor.url)
    case .copy(let address):
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString(address, forType: .string)
    case .stop(let ref):
      Task { await coordinator.stop(ref) }
    case .stopAll(let refs, let name):
      Task { await coordinator.stopAll(refs, name: name) }
    case .stopLeftovers(let refs):
      Task { await coordinator.stopLeftovers(refs) }
    }
  }

  /// The editor shown in the menu ("Open in <name>"), nil when none is installed.
  func editorName() -> String? {
    EditorApps.resolved(selected: editorBundleID(), lookup: Self.lookup)?.app.name
  }

  private static func lookup(_ bundleID: String) -> URL? {
    NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
  }

  /// Hands a project folder to a terminal or editor app.
  private func open(_ path: String, with application: URL) {
    var isDirectory: ObjCBool = false
    guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory),
      isDirectory.boolValue
    else {
      reportOpenFailure(path)
      return
    }
    Task {
      do {
        _ = try await NSWorkspace.shared.open(
          [URL(fileURLWithPath: path, isDirectory: true)], withApplicationAt: application,
          configuration: .init())
      } catch {
        reportOpenFailure(path)
      }
    }
  }

  private func reportOpenFailure(_ destination: String) {
    NSSound.beep()
    prompter.report(L10n.format(.alertOpenFailed, destination))
  }
}
