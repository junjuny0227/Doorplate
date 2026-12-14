/// Adds up the memory of each server row: the process that holds the port plus its
/// descendants (spec 7.3). Descent stops at another row's process, so no process is counted
/// twice and a group's total is the sum of its rows.
public enum MemoryTotals {
  /// - Parameters:
  ///   - roots: pids of the process rows to measure.
  ///   - boundaries: pids of every process row; descent never enters one (other than the root).
  ///   - parents: pid → parent pid for every process on the system.
  ///   - footprint: memory of one process, or nil when it cannot be read.
  /// - Returns: total bytes per root; roots whose own memory cannot be read are absent.
  public static func compute(
    roots: Set<Int32>, boundaries: Set<Int32>, parents: [Int32: Int32],
    footprint: (Int32) -> UInt64?
  ) -> [Int32: UInt64] {
    var children: [Int32: [Int32]] = [:]
    for (pid, parent) in parents where pid != parent {
      children[parent, default: []].append(pid)
    }
    var result: [Int32: UInt64] = [:]
    for root in roots {
      guard let own = footprint(root) else { continue }
      var total = own
      var visited: Set<Int32> = [root]
      var stack = children[root] ?? []
      while let pid = stack.popLast() {
        // A parent cycle or another row's process ends this branch.
        guard visited.insert(pid).inserted, !boundaries.contains(pid) else { continue }
        total += footprint(pid) ?? 0
        stack.append(contentsOf: children[pid] ?? [])
      }
      result[root] = total
    }
    return result
  }
}
