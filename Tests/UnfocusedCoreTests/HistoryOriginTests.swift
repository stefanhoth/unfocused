import Foundation
import Testing
import UnfocusedCore

@Suite("History: who made a change")
struct HistoryOriginTests {
  private let page = Anchor(source: .safari, identifier: "web:example.com/a", link: "https://example.com/a", title: "A")

  @Test("what the user does to a Loop is recorded as the user's")
  func userOrigin() throws {
    let (core, time) = try makeCore()
    let loop = try core.capture(title: "Reply to Anna")
    time.advance(by: .minutes(1))
    try core.close(loop.id)
    time.advance(by: .minutes(1))
    try core.reopen(loop.id)
    time.advance(by: .minutes(1))
    try core.letGo(loop.id)

    let history = try core.history(for: loop.id)
    #expect(history.map(\.change) == [.captured, .closed, .reopened, .letGo])
    #expect(history.allSatisfy { $0.origin == .user })
  }

  @Test("adding an Anchor to a Loop is recorded once per spot")
  func anchorAdded() throws {
    let (core, time) = try makeCore()
    let loop = try core.capture(title: "Reply to Anna")
    time.advance(by: .minutes(5))
    try core.addAnchor(page, to: loop.id)
    time.advance(by: .minutes(5))
    try core.addAnchor(page, to: loop.id)

    let history = try core.history(for: loop.id)
    #expect(history.map(\.change) == [.captured, .anchorAdded])
    #expect(history.last?.origin == .user)
    #expect(history.last?.at == loop.capturedAt.addingTimeInterval(.minutes(5)))
  }

  @Test("an Anchor given at Capture is part of Captured")
  func anchorAtCapture() throws {
    let (core, _) = try makeCore()
    let loop = try core.capture(title: "Read A", anchor: page)
    #expect(try core.history(for: loop.id).map(\.change) == [.captured])
  }

  @Test("history from before Agents could write reads back as the user's, unchanged")
  func migratesOldHistory() throws {
    let scratch = Scratch()
    defer { scratch.cleanUp() }
    let time = TestTime()
    let old = try UnfocusedDatabase.open(at: scratch.url)
    let core = Core(database: old, time: time)
    let loop = try core.capture(title: "Reply to Anna")
    time.advance(by: .minutes(3))
    try core.close(loop.id)
    let before = try core.history(for: loop.id)
    try old.close()
    try scratch.rewindToBeforeAgentCapture()

    let migrated = try Core(database: .open(at: scratch.url), time: time)
    #expect(try migrated.history(for: loop.id) == before)
    #expect(try migrated.history(for: loop.id).allSatisfy { $0.origin == .user })
  }
}
