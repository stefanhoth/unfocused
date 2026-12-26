import Dispatch
import Foundation
import Testing
import UnfocusedChangeSignal

@Suite("Change signal")
struct ChangeSignalTests {
  @Test("a posted signal reaches an observer, and none after the observation ends", .timeLimit(.minutes(1)))
  func postAndReceive() async throws {
    // A name of its own, so a running unfocused doesn't refresh because of tests.
    let name = "\(ChangeSignal.name).test.\(UUID().uuidString)"
    let (signals, continuation) = AsyncStream.makeStream(of: Void.self)
    let queue = DispatchQueue(label: "change-signal-test")
    var observation = ChangeSignal.observe(name: name, on: queue) { continuation.yield() }
    #expect(observation != nil)

    ChangeSignal.post(name: name)
    var received = signals.makeAsyncIterator()
    #expect(await received.next() != nil)

    observation = nil
    ChangeSignal.post(name: name)
    try await Task.sleep(for: .milliseconds(200))
    continuation.finish()
    #expect(await received.next() == nil)
  }

  @Test("both sides use the name in ADR 0008")
  func name() {
    #expect(ChangeSignal.name == "com.stefanhoth.unfocused.changed")
  }
}
