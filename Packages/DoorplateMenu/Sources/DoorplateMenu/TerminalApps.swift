import Foundation

/// An app Doorplate can hand a folder to (a terminal or an editor), found by bundle ID.
public struct KnownApp: Equatable, Sendable {
  public var bundleID: String
  public var name: String

  public init(bundleID: String, name: String) {
    self.bundleID = bundleID
    self.name = name
  }
}

public enum TerminalApps {
  public static let known: [KnownApp] = [
    KnownApp(bundleID: "com.apple.Terminal", name: "Terminal"),
    KnownApp(bundleID: "com.googlecode.iterm2", name: "iTerm"),
    KnownApp(bundleID: "com.mitchellh.ghostty", name: "Ghostty"),
    KnownApp(bundleID: "dev.warp.Warp-Stable", name: "Warp"),
    KnownApp(bundleID: "com.github.wez.wezterm", name: "WezTerm"),
    KnownApp(bundleID: "net.kovidgoyal.kitty", name: "kitty"),
  ]

  public static func installed(lookup: (String) -> URL?) -> [KnownApp] {
    known.filter { $0.bundleID == "com.apple.Terminal" || lookup($0.bundleID) != nil }
  }

  public static func resolved(selected: String, lookup: (String) -> URL?) -> URL {
    if let url = lookup(selected) { return url }
    return lookup("com.apple.Terminal")
      ?? URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")
  }
}
