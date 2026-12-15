import Foundation

public struct ToolMatch: Sendable, Equatable {
  public var tool: String?
  public var section: Section
  public var title: String?
  /// False for processes Doorplate must never stop even when shown: container runtimes (every
  /// container would go down) and macOS services. Spec 5.
  public var stoppable: Bool
  public init(tool: String?, section: Section, title: String?, stoppable: Bool = true) {
    self.tool = tool
    self.section = section
    self.title = title
    self.stoppable = stoppable
  }
}

public enum ToolDetector {
  private enum Rule {
    case runtime, agent, node, java, adb, cargo, python, ruby, ide, airplay, other, fallback
  }
  private static let rules: [Rule] = [
    .runtime, .agent, .node, .java, .adb, .cargo, .python, .ruby, .ide, .airplay, .other, .fallback,
  ]
  private static let frameworks = ["vite", "next", "nuxt", "astro", "remix", "webpack"]
  private static let ides = [
    "IntelliJ IDEA", "IntelliJ IDEA CE", "PyCharm", "WebStorm", "GoLand", "RustRover",
    "Android Studio", "Fleet", "Visual Studio Code", "Cursor", "Zed", "Xcode",
  ]
  private static let runtimes = ["Docker", "OrbStack", "Rancher Desktop", "Podman Desktop"]
  /// Coding-agent CLIs by the command they run as (spec 7.2, plan 10). Common words (`goose`,
  /// `amp`) are left out: other programs use them too.
  private static let agentCommands = [
    "claude": "Claude Code", "codex": "Codex", "gemini": "Gemini CLI", "opencode": "OpenCode",
    "cursor-agent": "Cursor CLI",
  ]
  /// Agent home folders; their plugin servers and gateways have no telling name of their own.
  private static let agentFolders = [
    ".claude": "Claude Code", ".codex": "Codex", ".gemini": "Gemini CLI", ".hermes": "Hermes",
  ]
  private static let interpreters = ["node", "bun", "deno", "python", "python3"]

  public static func detect(_ process: ProcessRecord, parent: ProcessRecord?, ports: [UInt16])
    -> ToolMatch
  {
    let path = process.executablePath ?? process.name
    let executable = commandName(process)
    let args = process.arguments ?? []
    let app = outerApp(path)
    let enclosingApp = outermostApp(path)
    let ideApp =
      path.contains("Visual Studio Code.app/")
      ? "Visual Studio Code" : ides.first(where: { path.contains($0 + ".app/") })
    let resolvedIDE = ideApp.map { $0 == "Visual Studio Code" ? $0 : $0 }
    for rule in rules {
      switch rule {
      case .runtime:
        if let enclosingApp, runtimes.contains(enclosingApp) {
          return match("container runtime", .hidden(.otherApp), enclosingApp, stoppable: false)
        }
        if ["limactl", "vfkit", "gvproxy", "krunkit"].contains(executable)
          || executable.hasPrefix("qemu-system-")
        {
          return match("container runtime", .hidden(.otherApp), executable, stoppable: false)
        }
      case .agent:
        if let agent = agent(process) {
          return match(agent.name, .hidden(.devTool), agent.title)
        }
      case .node:
        if executable == "node" || process.name.hasPrefix("next-server")
          || args.first?.hasPrefix("next-server") == true
        {
          if process.name.hasPrefix("next-server") || args.first?.hasPrefix("next-server") == true {
            return match("next", .app)
          }
          for f in frameworks
          where args.contains(where: {
            $0.contains("/node_modules/\(f)/") || $0.hasSuffix("/node_modules/.bin/\(f)") || $0 == f
          }) { return match(f, .app) }
          return match("node", .app)
        }
      case .java:
        if executable == "java" || process.name == "java" {
          if args.contains(where: {
            $0.contains("org.gradle.launcher.daemon.bootstrap.GradleDaemon")
          }) {
            return match("gradle daemon", .hidden(.devTool))
          }
          if args.contains(where: { $0.contains("org.jetbrains.kotlin.daemon.KotlinCompileDaemon") }
          ) {
            return match("kotlin daemon", .hidden(.devTool))
          }
          let pa = parent?.arguments ?? []
          if pa.contains(where: { $0.contains("GradleDaemon") }) { return match("gradle", .app) }
          if pa.contains(where: { $0.contains("org.codehaus.plexus.classworlds.launcher.Launcher") }
          ) {
            return match("maven", .app)
          }
          return match("java", .app)
        }
      case .adb:
        if executable == "adb" { return match("adb", .hidden(.devTool), "adb") }
      case .cargo:
        if (parent?.arguments ?? []).contains("cargo") && (parent?.arguments ?? []).contains("run")
          || path.contains("/target/debug/") || path.contains("/target/release/")
        {
          return match("cargo", .app)
        }
      case .python:
        if process.name.lowercased().hasPrefix("python")
          || executable.lowercased().hasPrefix("python")
        {
          if args.contains("manage.py") && args.contains("runserver") {
            return match("django", .app)
          }
          for (needle, tool) in [
            ("uvicorn", "uvicorn"), ("flask", "flask"), ("gunicorn", "gunicorn"),
          ]
          where args.contains(where: {
            $0 == needle || $0.hasSuffix("/" + needle) || $0.contains(needle)
          }) { return match(tool, .app) }
          return match("python", .app)
        }
      case .ruby:
        if executable == "ruby" || process.name.hasPrefix("puma")
          || args.first?.hasPrefix("puma") == true
        {
          return match(
            args.contains(where: { $0.contains("puma") || $0.contains("rails") })
              ? "rails" : "ruby", .app)
        }
      case .ide:
        if let resolvedIDE {
          return ToolMatch(tool: resolvedIDE, section: .hidden(.devTool), title: resolvedIDE)
        }
      case .airplay:
        if process.name == "ControlCenter" && ports.contains(where: { $0 == 5000 || $0 == 7000 }) {
          return match(
            ServerEntry.airPlayTool, .system, "AirPlay Receiver (macOS)", stoppable: false)
        }
      case .other:
        if path.hasPrefix("/System/") || path.hasPrefix("/usr/libexec/")
          || path.hasPrefix("/usr/sbin/")
        {
          return match(nil, .system, executable, stoppable: false)
        }
        if path.contains(".app/Contents/") {
          return match(nil, .hidden(.otherApp), enclosingApp ?? executable)
        }
      case .fallback: return match(executable, .app)
      }
    }
    return match(executable, .app)
  }
  /// The executable's file name, except when that file is named after a version: installers
  /// that keep one binary per version (Claude Code's `~/.local/share/claude/versions/2.1.332`
  /// behind a `claude` symlink) would otherwise show as "2.1.332". Then the name the program
  /// was started with (argv[0]) is used.
  public static func commandName(_ process: ProcessRecord) -> String {
    let file = URL(fileURLWithPath: process.executablePath ?? process.name).lastPathComponent
    guard isVersion(file), let first = process.arguments?.first else { return file }
    let invoked = URL(fileURLWithPath: first).lastPathComponent
    return invoked.isEmpty || isVersion(invoked) ? file : invoked
  }
  static func isVersion(_ name: String) -> Bool {
    let parts = name.split(separator: ".", omittingEmptySubsequences: false)
    return parts.count >= 2
      && parts.allSatisfy { !$0.isEmpty && $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) }
  }
  /// A coding agent or a helper it started: by command name, or by an executable or script
  /// inside an agent folder. A working directory alone does not count (a user's server may run
  /// there).
  /// Desktop apps (`.app` bundles) are excluded: they stay other apps.
  public static func agent(_ process: ProcessRecord) -> (name: String, title: String?)? {
    let path = process.executablePath ?? process.name
    guard !path.contains(".app/Contents/") else { return nil }
    let executable = commandName(process)
    let script = scriptPath(process, executable: executable)
    let command = script.map { URL(fileURLWithPath: $0).lastPathComponent } ?? executable
    if let name = agentCommands[command] { return (name, name) }
    let paths = [process.executablePath, script].compactMap { $0 }
    let folders = paths.flatMap { $0.split(separator: "/") }.compactMap { agentFolders[String($0)] }
    return folders.first.map { ($0, nil) }
  }
  /// The script an interpreter runs (`node /x/bin/gemini`), resolved against the cwd when
  /// relative; nil for other executables and for `python -m module`.
  private static func scriptPath(_ process: ProcessRecord, executable: String) -> String? {
    let base = executable.lowercased()
    guard interpreters.contains(where: { base == $0 || base.hasPrefix("python3.") }) else {
      return nil
    }
    for argument in (process.arguments ?? []).dropFirst() {
      // A module or inline code has no script file.
      if ["-m", "-c", "-e", "--eval"].contains(argument) { return nil }
      if argument.hasPrefix("-") { continue }
      if argument.hasPrefix("/") { return argument }
      guard let cwd = process.cwd else { return nil }
      return URL(fileURLWithPath: cwd).appendingPathComponent(argument).standardized.path
    }
    return nil
  }
  private static func match(
    _ tool: String?, _ section: Section, _ title: String? = nil, stoppable: Bool = true
  ) -> ToolMatch { ToolMatch(tool: tool, section: section, title: title, stoppable: stoppable) }
  private static func outermostApp(_ path: String) -> String? {
    path.components(separatedBy: "/").filter { $0.hasSuffix(".app") }.first.map {
      String($0.dropLast(4))
    }
  }
  private static func outerApp(_ path: String) -> String? {
    guard let range = path.range(of: ".app/Contents/") else { return nil }
    let prefix = String(path[..<range.lowerBound])
    let components = prefix.split(separator: "/")
    if let appComponent = components.last(where: { $0.hasSuffix(".app") }) {
      return String(appComponent.dropLast(4))
    }
    return URL(fileURLWithPath: prefix).lastPathComponent.replacingOccurrences(of: ".app", with: "")
  }
}
