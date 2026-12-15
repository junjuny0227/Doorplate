import AppKit
import DoorplateMenu
import SwiftUI

@MainActor struct SettingsView: View {
  @ObservedObject var settings: SettingsStore
  @ObservedObject var loginItem: LoginItem
  let onChange: () -> Void
  @State private var terminals: [KnownApp] = []
  @State private var editors: [KnownApp] = []

  var body: some View {
    Form {
      Toggle(
        L10n.text(.settingsOpenAtLogin),
        isOn: Binding(
          get: { loginItem.isEnabled },
          set: {
            loginItem.setEnabled($0)
            onChange()
          }))
      if loginItem.requiresApproval {
        Text(L10n.text(.settingsLoginRequiresApproval))
          .font(.caption)
          .foregroundStyle(.secondary)
      }
      Stepper(value: $settings.longRunningHours, in: 1...168) {
        Text(L10n.text(.settingsLongRunning))
        Text(L10n.format(.settingsHours, settings.longRunningHours))
      }
      Toggle(L10n.text(.settingsShowDevTools), isOn: $settings.showDevTools)
      Toggle(L10n.text(.settingsShowOtherApps), isOn: $settings.showOtherApps)
      Toggle(isOn: $settings.showSystemPorts) {
        Text(L10n.text(.settingsShowSystemPorts))
        Text(L10n.text(.settingsShowSystemPortsHint))
          .font(.caption)
          .foregroundStyle(.secondary)
      }
      Toggle(L10n.text(.settingsShowGitBranch), isOn: $settings.showGitBranch)
      Picker(L10n.text(.settingsTerminal), selection: terminalSelection) {
        ForEach(terminals, id: \.bundleID) { app in
          Text(verbatim: app.name).tag(app.bundleID)
        }
      }
      if editors.isEmpty {
        LabeledContent(L10n.text(.settingsEditor)) {
          Text(L10n.text(.settingsEditorNone)).foregroundStyle(.secondary)
        }
      } else {
        Picker(L10n.text(.settingsEditor), selection: editorSelection) {
          Text(L10n.text(.settingsEditorAutomatic)).tag(EditorApps.automatic)
          ForEach(editors, id: \.bundleID) { app in
            Text(verbatim: app.name).tag(app.bundleID)
          }
        }
      }
      Toggle(L10n.text(.settingsAutoUpdate), isOn: $settings.checkForUpdates)
      Section {
        ForEach(AgentSetup.commands(appURL: Bundle.main.bundleURL), id: \.agent) { command in
          LabeledContent {
            HStack {
              Text(verbatim: command.text)
                .font(.system(.caption, design: .monospaced))
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
              Button(L10n.text(.settingsCopy)) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(command.text, forType: .string)
              }
            }
          } label: {
            Text(verbatim: command.agent)
          }
        }
      } header: {
        Text(L10n.text(.settingsAgents))
      } footer: {
        Text(L10n.text(.settingsAgentsHint))
          .font(.caption)
          .foregroundStyle(.secondary)
      }
    }
    .formStyle(.grouped)
    .frame(width: 480)
    .fixedSize(horizontal: false, vertical: true)
    .onAppear { refreshSystemState() }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification))
    {
      _ in refreshSystemState()
    }
    .onChange(of: settings.longRunningHours) { onChange() }
    .onChange(of: settings.showDevTools) { onChange() }
    .onChange(of: settings.showOtherApps) { onChange() }
    .onChange(of: settings.showSystemPorts) { onChange() }
    .onChange(of: settings.showGitBranch) { onChange() }
    .onChange(of: settings.terminalBundleID) { onChange() }
    .onChange(of: settings.editorBundleID) { onChange() }
    .onChange(of: settings.checkForUpdates) { onChange() }
  }

  private var terminalSelection: Binding<String> {
    Binding(
      get: {
        terminals.contains { $0.bundleID == settings.terminalBundleID }
          ? settings.terminalBundleID : "com.apple.Terminal"
      },
      set: { settings.terminalBundleID = $0 })
  }

  /// A removed editor shows as automatic, which is also what the menu uses then.
  private var editorSelection: Binding<String> {
    Binding(
      get: {
        editors.contains { $0.bundleID == settings.editorBundleID }
          ? settings.editorBundleID : EditorApps.automatic
      },
      set: { settings.editorBundleID = $0 })
  }

  private func refreshSystemState() {
    loginItem.refresh()
    terminals = TerminalApps.installed {
      NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0)
    }
    editors = EditorApps.installed {
      NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0)
    }
  }
}
