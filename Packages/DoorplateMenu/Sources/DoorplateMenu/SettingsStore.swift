import Combine
import DoorplateCore
import Foundation

@MainActor public final class SettingsStore: ObservableObject {
  private enum Key {
    static let longRunningHours = "longRunningHours"
    static let showDevTools = "showDevTools"
    static let showOtherApps = "showOtherApps"
    static let showSystemPorts = "showSystemPorts"
    static let showGitBranch = "showGitBranch"
    static let terminalBundleID = "terminalBundleID"
    static let editorBundleID = "editorBundleID"
    static let checkForUpdates = "checkForUpdates"
    static let askedOpenAtLogin = "askedOpenAtLogin"
  }

  private let defaults: UserDefaults

  public init(defaults: UserDefaults) {
    self.defaults = defaults
    let initialHours =
      defaults.object(forKey: Key.longRunningHours) == nil
      ? 24 : defaults.integer(forKey: Key.longRunningHours)
    longRunningHours = min(max(initialHours, 1), 168)
    showDevTools =
      defaults.object(forKey: Key.showDevTools) == nil
      ? false : defaults.bool(forKey: Key.showDevTools)
    showOtherApps =
      defaults.object(forKey: Key.showOtherApps) == nil
      ? false : defaults.bool(forKey: Key.showOtherApps)
    showSystemPorts =
      defaults.object(forKey: Key.showSystemPorts) == nil
      ? false : defaults.bool(forKey: Key.showSystemPorts)
    showGitBranch =
      defaults.object(forKey: Key.showGitBranch) == nil
      ? true : defaults.bool(forKey: Key.showGitBranch)
    terminalBundleID = defaults.string(forKey: Key.terminalBundleID) ?? "com.apple.Terminal"
    editorBundleID = defaults.string(forKey: Key.editorBundleID) ?? EditorApps.automatic
    checkForUpdates =
      defaults.object(forKey: Key.checkForUpdates) == nil
      ? true : defaults.bool(forKey: Key.checkForUpdates)
    defaults.set(longRunningHours, forKey: Key.longRunningHours)
    defaults.set(showDevTools, forKey: Key.showDevTools)
    defaults.set(showOtherApps, forKey: Key.showOtherApps)
    defaults.set(showSystemPorts, forKey: Key.showSystemPorts)
    defaults.set(showGitBranch, forKey: Key.showGitBranch)
    defaults.set(terminalBundleID, forKey: Key.terminalBundleID)
    defaults.set(editorBundleID, forKey: Key.editorBundleID)
    defaults.set(checkForUpdates, forKey: Key.checkForUpdates)
    if defaults.object(forKey: Key.askedOpenAtLogin) == nil {
      defaults.set(false, forKey: Key.askedOpenAtLogin)
    }
  }

  @Published public var longRunningHours: Int {
    didSet {
      let clamped = min(max(longRunningHours, 1), 168)
      if clamped != longRunningHours {
        longRunningHours = clamped
        return
      }
      defaults.set(clamped, forKey: Key.longRunningHours)
    }
  }

  @Published public var showDevTools: Bool {
    didSet { defaults.set(showDevTools, forKey: Key.showDevTools) }
  }

  @Published public var showOtherApps: Bool {
    didSet { defaults.set(showOtherApps, forKey: Key.showOtherApps) }
  }

  @Published public var showSystemPorts: Bool {
    didSet { defaults.set(showSystemPorts, forKey: Key.showSystemPorts) }
  }

  @Published public var showGitBranch: Bool {
    didSet { defaults.set(showGitBranch, forKey: Key.showGitBranch) }
  }

  @Published public var terminalBundleID: String {
    didSet { defaults.set(terminalBundleID, forKey: Key.terminalBundleID) }
  }

  /// Empty means automatic: the first installed known editor (spec 11).
  @Published public var editorBundleID: String {
    didSet { defaults.set(editorBundleID, forKey: Key.editorBundleID) }
  }

  @Published public var checkForUpdates: Bool {
    didSet { defaults.set(checkForUpdates, forKey: Key.checkForUpdates) }
  }

  public var hasAskedOpenAtLogin: Bool {
    get { defaults.bool(forKey: Key.askedOpenAtLogin) }
    set { defaults.set(newValue, forKey: Key.askedOpenAtLogin) }
  }

  public var snapshotSettings: SnapshotSettings {
    SnapshotSettings(
      longRunningThreshold: TimeInterval(longRunningHours) * 3_600,
      showDevTools: showDevTools,
      showOtherApps: showOtherApps,
      showSystemPorts: showSystemPorts,
      showGitBranch: showGitBranch)
  }
}
