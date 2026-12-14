import Foundation

/// Editors offered for "Open in <editor>" (spec 8.2, 11). An empty selection means automatic:
/// the first installed editor in `known` order.
public enum EditorApps {
  public static let automatic = ""

  public static let known: [KnownApp] = [
    KnownApp(bundleID: "com.microsoft.VSCode", name: "VS Code"),
    KnownApp(bundleID: "com.todesktop.230313mzl4w4u92", name: "Cursor"),
    KnownApp(bundleID: "dev.zed.Zed", name: "Zed"),
    KnownApp(bundleID: "com.exafunction.windsurf", name: "Windsurf"),
    KnownApp(bundleID: "com.sublimetext.4", name: "Sublime Text"),
    KnownApp(bundleID: "com.jetbrains.intellij", name: "IntelliJ IDEA"),
    KnownApp(bundleID: "com.jetbrains.intellij.ce", name: "IntelliJ IDEA CE"),
    KnownApp(bundleID: "com.jetbrains.WebStorm", name: "WebStorm"),
    KnownApp(bundleID: "com.jetbrains.pycharm", name: "PyCharm"),
    KnownApp(bundleID: "com.jetbrains.pycharm.ce", name: "PyCharm CE"),
    KnownApp(bundleID: "com.jetbrains.goland", name: "GoLand"),
    KnownApp(bundleID: "com.jetbrains.rustrover", name: "RustRover"),
    KnownApp(bundleID: "com.google.android.studio", name: "Android Studio"),
  ]

  public static func installed(lookup: (String) -> URL?) -> [KnownApp] {
    known.filter { lookup($0.bundleID) != nil }
  }

  /// The editor to use: the selected one while installed, else the first installed one;
  /// nil when no known editor is installed (the menu then has no editor item).
  public static func resolved(selected: String, lookup: (String) -> URL?) -> (
    app: KnownApp, url: URL
  )? {
    if let app = known.first(where: { $0.bundleID == selected }), let url = lookup(selected) {
      return (app, url)
    }
    for app in known {
      if let url = lookup(app.bundleID) { return (app, url) }
    }
    return nil
  }
}
