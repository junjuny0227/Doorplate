/// A free TCP port for an agent to start a server on (spec 6.5). Decided from the ports Doorplate
/// sees open; nothing is bound or connected to check.
public enum FreePort {
  /// The first port at or above `preferred` that is not in `used`, wrapping to the registered
  /// range (1024+) below it; nil when every candidate is taken.
  public static func find(preferred: UInt16 = 3000, used: Set<UInt16>) -> UInt16? {
    let start = max(preferred, 1024)
    let candidates = Array(start...UInt16.max) + Array(1024..<start)
    return candidates.first { !used.contains($0) }
  }
}
