import DoorplateCore
import Foundation
import Testing

@testable import DoorplateMenu

@MainActor
struct SettingsStoreTests {
  private func makeDefaults() -> UserDefaults {
    UserDefaults(suiteName: UUID().uuidString)!
  }

  @Test func defaultsMatchSpec() {
    let store = SettingsStore(defaults: makeDefaults())
    #expect(store.longRunningHours == 24)
    #expect(store.showDevTools == false)
    #expect(store.showOtherApps == false)
    #expect(store.showSystemPorts == false)
    #expect(store.snapshotSettings.showSystemPorts == false)
    #expect(store.showGitBranch)
    #expect(store.snapshotSettings.showGitBranch)
    #expect(store.terminalBundleID == "com.apple.Terminal")
    #expect(store.editorBundleID == EditorApps.automatic)
    #expect(store.checkForUpdates == true)
    #expect(store.snapshotSettings.longRunningThreshold == 86_400)
  }

  @Test func persistsAcrossInstances() {
    let defaults = makeDefaults()
    let first = SettingsStore(defaults: defaults)
    first.longRunningHours = 48
    first.showDevTools = true
    first.showOtherApps = true
    first.showSystemPorts = true
    first.showGitBranch = false
    first.terminalBundleID = "com.googlecode.iterm2"
    first.editorBundleID = "dev.zed.Zed"
    first.checkForUpdates = false
    let second = SettingsStore(defaults: defaults)
    #expect(second.longRunningHours == 48)
    #expect(second.showDevTools)
    #expect(second.showOtherApps)
    #expect(second.showSystemPorts)
    #expect(second.snapshotSettings.showSystemPorts)
    #expect(!second.showGitBranch)
    #expect(!second.snapshotSettings.showGitBranch)
    second.showSystemPorts = false
    #expect(!SettingsStore(defaults: defaults).showSystemPorts)
    #expect(second.terminalBundleID == "com.googlecode.iterm2")
    #expect(second.editorBundleID == "dev.zed.Zed")
    #expect(second.checkForUpdates == false)
  }

  @Test func clampsHours() {
    let store = SettingsStore(defaults: makeDefaults())
    store.longRunningHours = 0
    #expect(store.longRunningHours == 1)
    store.longRunningHours = 500
    #expect(store.longRunningHours == 168)
  }

  @Test func existingPreferencesDefaultSystemPortsToHidden() {
    let defaults = makeDefaults()
    defaults.set(true, forKey: "showOtherApps")
    defaults.set(true, forKey: "showDevTools")
    let store = SettingsStore(defaults: defaults)
    #expect(store.showOtherApps)
    #expect(store.showDevTools)
    #expect(!store.showSystemPorts)
    #expect(!store.snapshotSettings.showSystemPorts)
    // The branch setting is new in 0.4.0; existing users start with it on, like new ones.
    #expect(store.showGitBranch)
  }
}
