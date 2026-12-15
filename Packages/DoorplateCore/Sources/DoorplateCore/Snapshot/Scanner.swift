import Foundation
import os

public struct ScanOutcome: Sendable, Equatable {
  public var snapshot: Snapshot
  public var failedAt: Date?

  public init(snapshot: Snapshot, failedAt: Date?) {
    self.snapshot = snapshot
    self.failedAt = failedAt
  }
}

public actor Scanner {
  private let processes: any ProcessSource
  private let docker: any DockerSource
  private let projects: CachedProjectLookup
  private let fixtureLookup: (any ProjectLookup)?
  private let currentUID: UInt32
  private let now: @Sendable () -> Date
  private let logger = Logger(subsystem: "io.github.junjuny0227.doorplate", category: "scan")
  private var isScanning = false
  private var previousSnapshot: Snapshot?

  public init(
    processes: any ProcessSource, files: any FileProbe, docker: any DockerSource,
    currentUID: UInt32, now: @escaping @Sendable () -> Date,
    fixtureLookup: (any ProjectLookup)? = nil
  ) {
    self.processes = processes
    self.docker = docker
    self.fixtureLookup = fixtureLookup
    projects = CachedProjectLookup(resolver: ProjectResolver(files: files))
    self.currentUID = currentUID
    self.now = now
  }

  public func scan(settings: SnapshotSettings) async -> ScanOutcome? {
    guard !isScanning else { return nil }
    isScanning = true
    defer { isScanning = false }

    let listeners: [Listener]
    do {
      listeners = try processes.listeners()
    } catch {
      logger.error("Failed to collect listeners")
      let failedAt = now()
      return ScanOutcome(
        snapshot: previousSnapshot ?? Snapshot.empty(at: failedAt), failedAt: failedAt)
    }

    var records: [Int32: ProcessRecord] = [:]
    for pid in Set(listeners.map(\.pid)).sorted() {
      if let record = processes.process(pid) { records[pid] = record }
    }
    let parents = Set(records.values.compactMap(\.parentPID))
    for pid in parents.sorted() where records[pid] == nil {
      if let record = processes.process(pid) { records[pid] = record }
    }

    let containers: [Container]
    let dockerStatus: DockerStatus
    do {
      containers = try await docker.containers()
      dockerStatus = .ok
    } catch {
      containers = []
      dockerStatus = error == .absent ? .absent : .notResponding
    }
    let publishedPorts = Set(containers.flatMap { $0.publishedPorts.map(\.port) })
    let projectDirectories = Set(
      listeners.filter { !publishedPorts.contains($0.port) }.compactMap {
        records[$0.pid].flatMap { ProjectResolver.startDirectory(for: $0) }
      })
    let resolved: any ProjectLookup
    if let fixtureLookup {
      // Fixture replay is synchronous and has no filesystem access or timing-dependent fallback.
      resolved = fixtureLookup
    } else {
      resolved = await projects.prepare(directories: projectDirectories)
    }
    let classifier = Classifier(resolver: resolved, currentUID: currentUID)
    var parentTable = processes.parentIDs()
    if parentTable.isEmpty {
      // Fixture replay has no process table; the recorded parents are enough.
      parentTable = records.compactMapValues(\.parentPID)
    }
    var lookedUp = records
    let entries = AgentOwnership.adding(
      to: Self.addingMemory(
        to: classifier.classify(listeners: listeners, processes: records, containers: containers),
        from: processes, parents: parentTable),
      records: records, parents: parentTable,
      process: { pid in
        if let known = lookedUp[pid] { return known }
        let record = processes.process(pid)
        lookedUp[pid] = record
        return record
      })
    let snapshot = SnapshotBuilder.build(
      entries, dockerStatus: dockerStatus, settings: settings, now: now())
    previousSnapshot = snapshot
    return ScanOutcome(snapshot: snapshot, failedAt: nil)
  }

  /// Fills `memoryBytes` for process rows outside the system section (spec 7.3). Every process
  /// row bounds the others' descendants, so no process is counted on two rows.
  static func addingMemory(
    to entries: [ServerEntry], from source: any ProcessSource, parents: [Int32: Int32]
  ) -> [ServerEntry] {
    func pid(_ entry: ServerEntry) -> Int32? {
      if case .process(let pid, _) = entry.target { return pid }
      return nil
    }
    let boundaries = Set(entries.compactMap(pid))
    let roots = Set(entries.filter { $0.section != .system }.compactMap(pid))
    guard !roots.isEmpty else { return entries }
    let totals = MemoryTotals.compute(
      roots: roots, boundaries: boundaries, parents: parents,
      footprint: source.memoryFootprint)
    return entries.map { entry in
      var entry = entry
      if entry.section != .system, let pid = pid(entry) { entry.memoryBytes = totals[pid] }
      return entry
    }
  }
}
