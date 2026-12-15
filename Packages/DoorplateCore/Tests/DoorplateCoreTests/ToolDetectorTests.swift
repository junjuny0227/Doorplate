import Foundation
import Testing

@testable import DoorplateCore

private func proc(_ name: String, path: String, args: [String]) -> ProcessRecord {
  ProcessRecord(pid: 1, name: name, executablePath: path, arguments: args)
}
private func detect(_ p: ProcessRecord, parent: ProcessRecord? = nil, ports: [UInt16] = [])
  -> ToolMatch
{
  ToolDetector.detect(p, parent: parent, ports: ports)
}
@Test func viteFromNodeModulesBin() {
  #expect(
    detect(proc("node", path: "/bin/node", args: ["node", "/r/node_modules/.bin/vite"]))
      == ToolMatch(tool: "vite", section: .app, title: nil))
}
@Test func viteFromPackageDir() {
  #expect(
    detect(proc("node", path: "/bin/node", args: ["node", "/r/node_modules/vite/bin/vite.js"]))
      == ToolMatch(tool: "vite", section: .app, title: nil))
}
@Test func nextServerChild() {
  #expect(
    detect(proc("next-server (v1", path: "/x", args: ["next-server (v15.0.0)"])).tool == "next")
}
@Test func plainNode() {
  #expect(detect(proc("node", path: "/bin/node", args: ["node", "server.js"])).tool == "node")
}
@Test func gradleDaemonHidden() {
  #expect(
    detect(
      proc(
        "java", path: "/bin/java",
        args: ["java", "org.gradle.launcher.daemon.bootstrap.GradleDaemon"])
    ).tool == "gradle daemon")
}
@Test func kotlinDaemonHidden() {
  #expect(
    detect(
      proc(
        "java", path: "/bin/java",
        args: ["java", "org.jetbrains.kotlin.daemon.KotlinCompileDaemon"])
    ).tool == "kotlin daemon")
}
@Test func adbServerHidden() {
  #expect(
    detect(
      proc(
        "adb", path: "/Users/dev/Library/Android/sdk/platform-tools/adb",
        args: ["adb", "-L", "tcp:5037", "fork-server", "server", "--reply-fd", "4"]),
      ports: [5037]) == ToolMatch(tool: "adb", section: .hidden(.devTool), title: "adb"))
}
@Test func adbWithoutArgumentsHidden() {
  #expect(
    detect(ProcessRecord(pid: 1, name: "adb"), ports: [5037])
      == ToolMatch(tool: "adb", section: .hidden(.devTool), title: "adb"))
}
@Test func adbLookalikeIsNotDeveloperTool() {
  #expect(
    detect(
      proc("adb-helper", path: "/Users/dev/bin/adb-helper", args: ["adb-helper"]), ports: [5037])
      == ToolMatch(tool: "adb-helper", section: .app, title: nil))
}
@Test func adbArgumentDoesNotHideNodeServer() {
  #expect(
    detect(proc("node", path: "/opt/homebrew/bin/node", args: ["node", "adb"]), ports: [5037])
      == ToolMatch(tool: "node", section: .app, title: nil))
}
@Test func gradleBootRunChild() {
  #expect(
    detect(
      proc("java", path: "/bin/java", args: ["java"]),
      parent: proc("java", path: "/bin/java", args: ["java", "GradleDaemon"])
    ).tool == "gradle")
}
@Test func mavenChild() {
  #expect(
    detect(
      proc("java", path: "/bin/java", args: ["java"]),
      parent: proc(
        "java", path: "/bin/java",
        args: ["java", "org.codehaus.plexus.classworlds.launcher.Launcher"])
    ).tool == "maven")
}
@Test func javaJar() {
  #expect(
    detect(proc("java", path: "/bin/java", args: ["java", "-jar", "app.jar"])).tool == "java")
}
@Test func javaFromIDEBundledRuntimeIsApp() {
  #expect(
    detect(
      proc(
        "java", path: "/Applications/IntelliJ IDEA.app/Contents/jbr/Contents/Home/bin/java",
        args: ["java"])) == ToolMatch(tool: "java", section: .app, title: nil))
}
@Test func cargoParent() {
  #expect(
    detect(
      proc("api", path: "/x/api", args: ["api"]),
      parent: proc("cargo", path: "/bin/cargo", args: ["cargo", "run"])
    ).tool == "cargo")
}
@Test func cargoTargetPath() {
  #expect(detect(proc("api", path: "/x/target/debug/api", args: ["api"])).tool == "cargo")
}
@Test func frameworkPythonName() {
  #expect(
    detect(
      proc(
        "Python",
        path:
          "/Library/Frameworks/Python.framework/Versions/3.13/Resources/Python.app/Contents/MacOS/Python",
        args: ["python3", "manage.py", "runserver"])
    ).tool == "django")
}
@Test func django() {
  #expect(
    detect(proc("python3", path: "/bin/python3", args: ["python3", "manage.py", "runserver"])).tool
      == "django")
}
@Test func uvicornScript() {
  #expect(
    detect(
      proc("python3", path: "/bin/python3", args: ["/v/bin/python3", "/v/bin/uvicorn", "main:app"])
    ).tool == "uvicorn")
}
@Test func uvicornModule() {
  #expect(
    detect(proc("python3", path: "/bin/python3", args: ["python3", "-m", "uvicorn", "main:app"]))
      .tool == "uvicorn")
}
@Test func flask() {
  #expect(
    detect(proc("python3", path: "/bin/python3", args: ["python3", "-m", "flask"])).tool == "flask")
}
@Test func gunicorn() {
  #expect(
    detect(proc("python3", path: "/bin/python3", args: ["gunicorn", "app:app"])).tool == "gunicorn")
}
@Test func railsPuma() {
  #expect(
    detect(proc("puma 6", path: "/bin/puma", args: ["puma 6.4.0 (tcp://127.0.0.1:3000) [shop]"]))
      .tool == "rails")
}
@Test func intellijItselfHidden() {
  #expect(
    detect(
      proc("idea", path: "/Applications/IntelliJ IDEA.app/Contents/MacOS/idea", args: ["idea"])
    ).section == .hidden(.devTool))
}
@Test func vsCodeHelperHidden() {
  #expect(
    detect(
      proc(
        "Code Helper",
        path:
          "/Applications/Visual Studio Code.app/Contents/Frameworks/Code Helper (Plugin).app/Contents/MacOS/Code Helper",
        args: ["helper"])
    ).title == "Visual Studio Code")
}
@Test func airPlayIsSystem() {
  #expect(
    detect(
      proc(
        "ControlCenter", path: "/System/Library/CoreServices/ControlCenter", args: ["ControlCenter"]
      ), ports: [5000, 7000])
      == ToolMatch(
        tool: "airplay", section: .system, title: "AirPlay Receiver (macOS)", stoppable: false))
}
@Test func controlCenterOtherPortIsSystem() {
  #expect(
    detect(
      proc(
        "ControlCenter", path: "/System/Library/CoreServices/ControlCenter", args: ["ControlCenter"]
      ), ports: [49152]
    ).section == .system)
}
@Test func otherAppHidden() {
  let match = detect(
    proc("Spotify", path: "/Applications/Spotify.app/Contents/MacOS/Spotify", args: ["Spotify"]))
  #expect(match.title == "Spotify")
  #expect(match.stoppable)
}
@Test(arguments: ["/usr/libexec/rapportd", "/usr/sbin/service", "/System/Library/service"])
func macOSServiceIsSystem(_ path: String) {
  let match = detect(proc("service", path: path, args: []))
  #expect(match.section == .system)
  #expect(!match.stoppable)
}
@Test(arguments: [UInt16(5000), 7000])
func developmentServerOnAirPlayPortIsApp(_ port: UInt16) {
  #expect(
    detect(proc("api", path: "/Users/dev/bin/api", args: []), ports: [port]).section == .app)
}
@Test func unknownBinaryIsApp() {
  #expect(detect(proc("caddy", path: "/opt/homebrew/bin/caddy", args: ["caddy"])).tool == "caddy")
}
@Test func dockerDesktopBackendIsRuntime() {
  #expect(
    detect(
      proc(
        "backend", path: "/Applications/Docker.app/Contents/MacOS/com.docker.backend",
        args: ["backend"])
    )
      == ToolMatch(
        tool: "container runtime", section: .hidden(.otherApp), title: "Docker", stoppable: false))
}
@Test func orbStackHelperIsRuntime() {
  #expect(
    detect(
      proc(
        "helper",
        path:
          "/Applications/OrbStack.app/Contents/Frameworks/OrbStack Helper.app/Contents/MacOS/OrbStack Helper",
        args: ["helper"])
    ).title == "OrbStack")
}
@Test func colimaProcessesAreRuntime() {
  for n in ["limactl", "qemu-system-aarch64", "vfkit"] {
    #expect(detect(proc(n, path: "/opt/homebrew/bin/\(n)", args: [n])).tool == "container runtime")
  }
}
@Test func plainPython() {
  #expect(
    detect(proc("python3", path: "/bin/python3", args: ["python3", "-m", "http.server"])).tool
      == "python")
}
@Test func plainRuby() {
  #expect(detect(proc("ruby", path: "/bin/ruby", args: ["ruby", "script.rb"])).tool == "ruby")
}
@Test func nonCargoBinaryIsNotCargo() {
  #expect(
    detect(
      proc("api", path: "/Users/dev/bin/api", args: ["api"]),
      parent: proc("zsh", path: "/bin/zsh", args: ["zsh"])
    ).tool == "api")
}
@Test func versionNamedExecutableUsesTheCommandItWasStartedAs() {
  let claude = proc(
    "2.1.332", path: "/Users/dev/.local/share/claude/versions/2.1.332",
    args: ["/Users/dev/.local/bin/claude", "--session-id", "x"])
  #expect(ToolDetector.commandName(claude) == "claude")
}
@Test func versionNamedExecutableWithoutAUsefulArgvKeepsTheFileName() {
  let bare = proc("2.1.332", path: "/opt/v/2.1.332", args: ["2.1.332"])
  #expect(ToolDetector.commandName(bare) == "2.1.332")
  #expect(ToolDetector.commandName(proc("x", path: "/opt/v/2.1.332", args: [])) == "2.1.332")
}
@Test func onlyDottedNumbersCountAsAVersion() {
  #expect(ToolDetector.isVersion("2.1.332") && ToolDetector.isVersion("18.20"))
  #expect(!ToolDetector.isVersion("node") && !ToolDetector.isVersion("3000"))
  #expect(!ToolDetector.isVersion("python3.12") && !ToolDetector.isVersion("1..2"))
  #expect(ToolDetector.commandName(proc("node", path: "/bin/node", args: ["anything"])) == "node")
}
private func agentProc(_ path: String, args: [String], cwd: String? = nil) -> ProcessRecord {
  ProcessRecord(
    pid: 1, name: (path as NSString).lastPathComponent, executablePath: path, arguments: args,
    cwd: cwd)
}
@Test func claudeCodeIsAHiddenAgentEvenBehindAVersionSymlink() {
  let claude = agentProc(
    "/Users/dev/.local/share/claude/versions/2.1.332",
    args: ["/Users/dev/.local/bin/claude", "--session-id", "x"], cwd: "/Users/dev/shop")
  #expect(
    detect(claude)
      == ToolMatch(tool: "Claude Code", section: .hidden(.devTool), title: "Claude Code"))
}
@Test(arguments: [
  ("/opt/homebrew/bin/codex", "Codex"), ("/usr/local/bin/opencode", "OpenCode"),
  ("/Users/dev/.local/bin/cursor-agent", "Cursor CLI"),
])
func agentCLIsByCommandName(path: String, name: String) {
  #expect(
    detect(agentProc(path, args: [path]))
      == ToolMatch(
        tool: name, section: .hidden(.devTool), title: name))
}
@Test func npmInstalledAgentIsNamedByItsScript() {
  let gemini = agentProc(
    "/opt/homebrew/bin/node", args: ["node", "--no-warnings", "/opt/homebrew/bin/gemini"])
  #expect(detect(gemini).section == .hidden(.devTool))
  #expect(detect(gemini).title == "Gemini CLI")
}
@Test func pluginServerInsideAnAgentFolderIsHidden() {
  let plugin = agentProc(
    "/opt/homebrew/bin/node", args: ["node", "server.cjs", "--id=1"],
    cwd: "/Users/dev/.claude/plugins/cache/x/superpowers/7.1.0")
  // No title: the project resolver names it after the plugin folder.
  #expect(
    detect(plugin) == ToolMatch(tool: "Claude Code", section: .hidden(.devTool), title: nil))
}
@Test func gatewayWithAnInterpreterInsideAnAgentFolderIsHidden() {
  let gateway = agentProc(
    "/Users/dev/.hermes/tools/python-3.14/bin/python3",
    args: ["python3", "-m", "hermes_cli.main", "gateway", "run"])
  #expect(detect(gateway) == ToolMatch(tool: "Hermes", section: .hidden(.devTool), title: nil))
}
@Test func serverMerelyRunningInsideAnAgentFolderStaysAnApp() {
  // Only the working directory is there: e.g. a test server started in a scratch folder.
  let server = agentProc(
    "/opt/homebrew/bin/python3", args: ["python3", "-m", "http.server", "8796"],
    cwd: "/Users/dev/.hermes/cache/scratch/acme")
  #expect(detect(server).section == .app)
  let node = agentProc(
    "/opt/homebrew/bin/node", args: ["node", "/Users/dev/shop/node_modules/.bin/vite"],
    cwd: "/Users/dev/.claude/worktrees/shop")
  #expect(detect(node) == ToolMatch(tool: "vite", section: .app, title: nil))
}
@Test func agentDesktopAppsStayOtherApps() {
  let app = agentProc(
    "/Applications/Claude.app/Contents/Resources/claude", args: ["claude"])
  #expect(detect(app).section == .hidden(.otherApp))
}
@Test func lookalikeNamesAreNotAgents() {
  #expect(
    detect(agentProc("/usr/local/bin/claude-server", args: ["claude-server"])).section == .app)
  #expect(detect(agentProc("/Users/dev/shop/.claudeignore/run", args: ["run"])).section == .app)
  let script = agentProc("/opt/homebrew/bin/node", args: ["node", "/Users/dev/codex/server.js"])
  #expect(detect(script) == ToolMatch(tool: "node", section: .app, title: nil))
}
