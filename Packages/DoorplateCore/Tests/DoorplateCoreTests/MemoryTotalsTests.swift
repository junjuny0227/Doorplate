import Testing

@testable import DoorplateCore

struct MemoryTotalsTests {
  // launchd(1) ─ npm(10) ─ vite(20, port) ─ esbuild(21) ─ helper(22)
  //                      └ api(30, port) ─ worker(31)
  private let parents: [Int32: Int32] = [10: 1, 20: 10, 21: 20, 22: 21, 30: 10, 31: 30]
  private let sizes: [Int32: UInt64] = [1: 999, 10: 5, 20: 100, 21: 40, 22: 2, 30: 70, 31: 30]

  private func totals(
    roots: Set<Int32>, boundaries: Set<Int32>? = nil, parents: [Int32: Int32]? = nil,
    sizes: [Int32: UInt64]? = nil
  ) -> [Int32: UInt64] {
    let sizes = sizes ?? self.sizes
    return MemoryTotals.compute(
      roots: roots, boundaries: boundaries ?? roots, parents: parents ?? self.parents,
      footprint: { sizes[$0] })
  }

  @Test func addsEveryDescendantButNotTheParent() {
    #expect(totals(roots: [20]) == [20: 142])
  }

  @Test func rowsDoNotCountEachOther() {
    // A server started by another server's process stays its own row.
    let nested: [Int32: Int32] = [20: 10, 21: 20, 30: 21, 31: 30]
    #expect(totals(roots: [20, 30], parents: nested) == [20: 140, 30: 100])
  }

  @Test func boundariesIncludeRowsThatAreNotMeasured() {
    #expect(totals(roots: [10], boundaries: [10, 20, 30]) == [10: 5])
  }

  @Test func unreadableRootHasNoValueAndUnreadableDescendantsAreSkipped() {
    var partial = sizes
    partial[21] = nil
    #expect(totals(roots: [20, 30], sizes: partial) == [20: 102, 30: 100])
    partial[30] = nil
    #expect(totals(roots: [30], sizes: partial) == [:])
  }

  @Test func parentCyclesEnd() {
    let cycle: [Int32: Int32] = [20: 21, 21: 22, 22: 20, 7: 7]
    #expect(totals(roots: [20, 7], parents: cycle) == [20: 142])
  }
}
