import Darwin
import DoorplateCore
import Foundation
import Testing

@testable import DoorplateMenu

@MainActor struct StopCoordinatorTests {
  private let ref = EntryRef(
    id: "pid:101", target: .process(pid: 101, startedAt: Date(timeIntervalSince1970: 1_000)),
    title: "shop-api", port: 8080)

  private func refs() -> [EntryRef] {
    [101, 102].map {
      EntryRef(
        id: "pid:\($0)", target: .process(pid: $0, startedAt: Date(timeIntervalSince1970: 1_000)),
        title: "web-\($0)", port: UInt16(5_000 + $0))
    }
  }

  @Test func stopAllAsksOnceThenStopsEveryRow() async {
    // One exit per row: both stop within the grace period.
    let signaler = FakeSignaler(exits: [true, true])
    let prompter = FakePrompter()
    let coordinator = make(signaler, prompter)
    await coordinator.stopAll(refs(), name: "acme")
    #expect(prompter.confirmations.map(\.message) == ["Stop all servers in acme (2)?"])
    #expect(prompter.confirmations.first?.servers == ["5101  web-101", "5102  web-102"])
    #expect(
      Set(signaler.signals) == [.init(value: SIGTERM, pid: 101), .init(value: SIGTERM, pid: 102)])
    #expect(prompter.titles.isEmpty)
    #expect(coordinator.stopping.isEmpty)
  }

  @Test func stopAllCancelledStopsNothing() async {
    let signaler = FakeSignaler()
    let prompter = FakePrompter()
    prompter.confirmAnswer = false
    let coordinator = make(signaler, prompter)
    await coordinator.stopAll(refs(), name: "acme")
    #expect(prompter.confirmations.count == 1)
    #expect(signaler.signals.isEmpty)
  }

  @Test func leftoversAskWithTheirOwnQuestion() async {
    let signaler = FakeSignaler(exits: [true, true])
    let prompter = FakePrompter()
    let coordinator = make(signaler, prompter)
    await coordinator.stopLeftovers(refs())
    #expect(prompter.confirmations.map(\.message) == ["Stop 2 servers left by coding agents?"])
    #expect(Set(signaler.signals.map(\.pid)) == [101, 102])
  }

  @Test func stopAllWithNothingToStopDoesNotAsk() async {
    let prompter = FakePrompter()
    let coordinator = make(FakeSignaler(), prompter)
    await coordinator.stopAll([], name: "acme")
    #expect(prompter.confirmations.isEmpty)
  }

  @Test func stopsGracefully() async {
    let signaler = FakeSignaler()
    let prompter = FakePrompter()
    var changes = 0
    var states: [Set<String>] = []
    var coordinator: StopCoordinator!
    coordinator = StopCoordinator(
      terminator: Terminator(
        signaler: signaler, docker: FakeDocker(), gracePeriod: .milliseconds(10)),
      prompter: prompter,
      onChange: {
        changes += 1
        states.append(coordinator.stopping)
      })
    await coordinator.stop(ref)
    #expect(coordinator.stopping.isEmpty)
    #expect(changes == 2)
    #expect(states == [[ref.id], []])
    #expect(signaler.signals == [.init(value: SIGTERM, pid: 101)])
    #expect(signaler.waits == [.init(pid: 101, timeout: .milliseconds(10))])
    #expect(prompter.titles.isEmpty && prompter.messages.isEmpty && prompter.beepCount == 0)
  }

  @Test func alreadyGoneBeeps() async {
    let signaler = FakeSignaler(startedAt: Date(timeIntervalSince1970: 2_000))
    let prompter = FakePrompter()
    var events: [String] = []
    prompter.onBeep = { events.append("beep") }
    let coordinator = StopCoordinator(
      terminator: Terminator(signaler: signaler, docker: FakeDocker()), prompter: prompter,
      onChange: { events.append("refresh") })
    await coordinator.stop(ref)
    #expect(prompter.beepCount == 1)
    #expect(events == ["refresh", "beep", "refresh"])
    #expect(signaler.signals.isEmpty && signaler.waits.isEmpty)
    #expect(prompter.messages.isEmpty && prompter.titles.isEmpty)
    #expect(coordinator.stopping.isEmpty)
  }

  @Test func stillRunningThenForce() async {
    let signaler = FakeSignaler(exits: [false, true])
    let prompter = FakePrompter()
    prompter.answers = [true]
    let coordinator = make(signaler, prompter)
    await coordinator.stop(ref)
    #expect(signaler.signals == [.init(value: SIGTERM, pid: 101), .init(value: SIGKILL, pid: 101)])
    #expect(signaler.waits.map(\.timeout) == [.milliseconds(10), .seconds(1)])
    #expect(prompter.titles == ["shop-api"])
    #expect(prompter.messages.isEmpty && coordinator.stopping.isEmpty)
  }

  @Test func keepWaitingRetries() async {
    let signaler = FakeSignaler(exits: [false, true])
    let prompter = FakePrompter()
    prompter.answers = [false]
    // Use the production default: each wait, including the retry, is another 10 seconds.
    let coordinator = StopCoordinator(
      terminator: Terminator(signaler: signaler, docker: FakeDocker()), prompter: prompter,
      onChange: {})
    await coordinator.stop(ref)
    #expect(prompter.titles == ["shop-api"])
    #expect(signaler.signals == [.init(value: SIGTERM, pid: 101), .init(value: SIGTERM, pid: 101)])
    #expect(signaler.waits.map(\.timeout) == [.seconds(10), .seconds(10)])
    #expect(prompter.messages.isEmpty && coordinator.stopping.isEmpty)
  }

  @Test func forceFailsReportsCouldNotStop() async {
    let signaler = FakeSignaler(exits: [false, false])
    let prompter = FakePrompter()
    let coordinator = make(signaler, prompter)
    await coordinator.stop(ref)
    #expect(prompter.messages == [L10n.format(.alertCouldNotStop, "shop-api")])
    #expect(prompter.titles == ["shop-api"])
    #expect(signaler.signals.map(\.value) == [SIGTERM, SIGKILL])
    #expect(coordinator.stopping.isEmpty)
  }

  @Test func notPermittedReports() async {
    let signaler = FakeSignaler(result: .notPermitted)
    let prompter = FakePrompter()
    let coordinator = make(signaler, prompter)
    await coordinator.stop(ref)
    #expect(prompter.messages == [L10n.text(.alertNotPermitted)])
    #expect(signaler.waits.isEmpty && prompter.titles.isEmpty)
    #expect(coordinator.stopping.isEmpty)
  }

  @Test func dockerFailureReports() async {
    let docker = FakeDocker(error: .api(status: 404, message: "no such container"))
    let signaler = FakeSignaler()
    let prompter = FakePrompter()
    let coordinator = StopCoordinator(
      terminator: Terminator(signaler: signaler, docker: docker), prompter: prompter, onChange: {})
    await coordinator.stop(
      EntryRef(id: "docker:missing", target: .container(id: "missing"), title: "db", port: 5432))
    #expect(await docker.stopped == ["missing"])
    #expect(prompter.messages.count == 1)
    #expect(prompter.messages.first?.contains("no such container") == true)
    #expect(signaler.signals.isEmpty && prompter.titles.isEmpty)
    #expect(coordinator.stopping.isEmpty)
  }

  @Test func secondStopWhileStoppingIsIgnored() async {
    let signaler = FakeSignaler(exits: [false, true])
    let prompter = FakePrompter()
    prompter.suspendPrompt = true
    var changes = 0
    let coordinator = StopCoordinator(
      terminator: Terminator(
        signaler: signaler, docker: FakeDocker(), gracePeriod: .milliseconds(10)),
      prompter: prompter, onChange: { changes += 1 })
    let first = Task { await coordinator.stop(ref) }
    await prompter.waitUntilAsked()
    #expect(coordinator.stopping == [ref.id])
    let signals = signaler.signals
    await coordinator.stop(ref)
    #expect(signaler.signals == signals)
    #expect(prompter.titles == ["shop-api"])
    #expect(changes == 1)
    #expect(coordinator.stopping == [ref.id])
    prompter.answer(true)
    await first.value
    #expect(signaler.signals.map(\.value) == [SIGTERM, SIGKILL])
    #expect(changes == 2 && coordinator.stopping.isEmpty)
  }

  private func make(_ signaler: FakeSignaler, _ prompter: FakePrompter) -> StopCoordinator {
    StopCoordinator(
      terminator: Terminator(
        signaler: signaler, docker: FakeDocker(), gracePeriod: .milliseconds(10)),
      prompter: prompter, onChange: {})
  }
}
