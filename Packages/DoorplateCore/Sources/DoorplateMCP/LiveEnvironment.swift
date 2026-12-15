import Darwin
import DoorplateCore
import Foundation

/// The real system behind the MCP tools: the same Core scan and stop the menu uses.
public struct LiveEnvironment: MCPEnvironment {
  private let processes = LibprocProcessSource()
  private let scanner: DoorplateCore.Scanner
  private let terminator: Terminator

  public init() {
    let files = LocalFileProbe()
    let docker = UnixSocketDockerSource(
      candidatePaths: UnixSocketDockerSource.defaultPaths(home: files.homeDirectory))
    scanner = DoorplateCore.Scanner(
      processes: processes, files: files, docker: docker, currentUID: getuid(),
      now: { Date() })
    terminator = Terminator(signaler: PosixSignaler(), docker: docker)
  }

  public var selfPID: Int32 { getpid() }

  public func snapshot() async -> Snapshot? {
    guard let outcome = await scanner.scan(settings: SnapshotSettings()), outcome.failedAt == nil
    else { return nil }
    return outcome.snapshot
  }

  public func parentIDs() -> [Int32: Int32] { processes.parentIDs() }

  public func process(_ pid: Int32) -> ProcessRecord? { processes.process(pid) }

  public func stop(_ target: Target, force: Bool) async -> StopOutcome {
    force ? await terminator.forceStop(target) : await terminator.stop(target)
  }
}
