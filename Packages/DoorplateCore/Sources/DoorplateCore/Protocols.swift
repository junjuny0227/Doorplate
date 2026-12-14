import Foundation

public protocol ProcessSource: Sendable {
  func listeners() throws -> [Listener]
  func process(_ pid: Int32) -> ProcessRecord?
  /// pid → parent pid for every process that can be read (spec 7.3, memory).
  func parentIDs() -> [Int32: Int32]
  /// Physical memory footprint in bytes, or nil when the process cannot be read.
  func memoryFootprint(_ pid: Int32) -> UInt64?
}

extension ProcessSource {
  /// Sources without memory data (fixture replay) report none, so entries carry no memory.
  public func parentIDs() -> [Int32: Int32] { [:] }
  public func memoryFootprint(_ pid: Int32) -> UInt64? { nil }
}

public enum FilePresence: String, Sendable, Equatable, Codable { case absent, present, denied }

public protocol FileProbe: Sendable {
  var homeDirectory: String { get }
  func presence(_ path: String) -> FilePresence
  func read(_ path: String) -> String?
}

public enum DockerError: Error, Sendable, Equatable {
  case absent, notResponding
  case api(status: Int, message: String)
}

public protocol DockerSource: Sendable {
  func containers() async throws(DockerError) -> [Container]
  func stop(_ id: String) async throws(DockerError)
}

public enum SignalResult: Sendable, Equatable { case sent, noSuchProcess, notPermitted }

/// Asks a regular macOS app to quit the way ⌘Q does (an Apple Event), so it can save its state.
/// Apps often ignore SIGTERM; dev servers are not regular apps and keep getting SIGTERM.
/// The implementation lives in the app target because it needs AppKit.
public protocol AppQuitter: Sendable {
  /// Returns true when `pid` is a regular app and the quit request was sent.
  func requestQuit(pid: Int32) async -> Bool
}

public protocol ProcessSignaler: Sendable {
  func startTime(of pid: Int32) -> Date?
  func signal(_ sig: Int32, to pid: Int32) -> SignalResult
  func waitForExit(of pid: Int32, timeout: Duration) async -> Bool
}
