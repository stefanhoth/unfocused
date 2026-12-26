import Foundation
import Testing
import UnfocusedCore

private let claude = AgentIdentity(name: "Claude", batch: UUID())
private let note = "obsidian://open?vault=Work&file=Weekly%20plan"
private let page = "https://www.notion.so/Launch-0123456789abcdef"

/// A Core in which Agents may Capture.
private func makeAgentCore() throws -> (Core, TestTime) {
  let (core, time) = try makeCore()
  try core.setAgentAccess(.loops, allowed: true)
  try core.setAgentAccess(.capture, allowed: true)
  return (core, time)
}

extension Core {
  /// Captures as an Agent and expects a new Loop.
  @discardableResult
  fileprivate func agentCapture(_ title: String, _ links: [String] = [], as agent: AgentIdentity = claude) throws
    -> Loop
  {
    let outcome = try capture(title: title, links: links.map { AgentLink($0) }, as: agent)
    guard case .captured(let loop) = outcome else {
      Issue.record("expected a Capture, got \(outcome)")
      throw CoreError.loopNotFound
    }
    return loop
  }

  /// Everything a refused change must leave alone.
  fileprivate func contents() throws -> [String] {
    try LoopState.allCases.flatMap { try loops(in: $0) }
      .flatMap { loop in
        try [loop.title, loop.state.rawValue] + anchors(of: loop.id).map(\.identifier)
          + history(for: loop.id).map(\.change.rawValue)
      } + people().map(\.name)
  }
}

@Suite("Agent can Capture Loops: the switch")
struct AgentCaptureSwitchTests {
  @Test("it is off by default and only counts while Agent access for Loops is on")
  func gate() throws {
    let (core, _) = try makeCore()
    #expect(try !core.isAgentAccessAllowed(.capture))
    try core.setAgentAccess(.capture, allowed: true)
    #expect(try core.agentAccessDecision(for: .capture) == .loopsOff)
    try core.setAgentAccess(.loops, allowed: true)
    #expect(try core.agentAccessDecision(for: .capture) == .allowed)
    try core.setAgentAccess(.loops, allowed: false)
    #expect(try core.agentAccessDecision(for: .capture) == .loopsOff)
    try core.setAgentAccess(.loops, allowed: true)
    #expect(try core.agentAccessDecision(for: .capture) == .allowed)
    try core.setAgentAccess(.capture, allowed: false)
    #expect(try core.agentAccessDecision(for: .capture) == .captureOff)
    #expect(try core.agentAccessDecision(for: .loops) == .allowed)
  }

  @Test("while it is off, Core refuses both changes and writes nothing")
  func refuses() throws {
    let (core, _) = try makeCore()
    try core.setAgentAccess(.loops, allowed: true)
    let loop = try core.capture(title: "Mine")
    let before = try core.contents()

    #expect(throws: AgentChangeError.accessOff(.captureOff)) {
      _ = try core.capture(title: "Ship it @Ada", as: claude)
    }
    #expect(throws: AgentChangeError.accessOff(.captureOff)) {
      _ = try core.addAnchor(AgentLink(note), to: loop.id, as: claude)
    }
    #expect(try core.contents() == before)
  }
}

@Suite("Agent Capture")
struct AgentCaptureTests {
  @Test("it makes an Open Loop with its Anchors and People, marked as by the Agent")
  func captures() throws {
    let (core, _) = try makeAgentCore()
    let outcome = try core.capture(
      title: "Draft the launch post with @Ada",
      links: [AgentLink(note), AgentLink(page, title: "Launch")],
      people: ["Bo": .waiting],
      as: claude
    )
    guard case .captured(let loop) = outcome else {
      Issue.record("expected a Capture")
      return
    }
    #expect(loop.title == "Draft the launch post with Ada")
    #expect(try core.openLoops() == [loop])
    #expect(loop.capturedByAgent == "Claude")
    #expect(try core.anchors(of: loop.id).map(\.title) == ["Weekly plan", "Launch"])
    #expect(try core.people(of: loop.id).map(\.person.name) == ["Ada", "Bo"])
    #expect(try core.people(of: loop.id).map(\.direction) == [.owed, .waiting])
    let history = try core.history(for: loop.id)
    #expect(history.map(\.change) == [.captured])
    #expect(history.map(\.origin) == [.agent("Claude")])
  }

  @Test("a Loop the user Captured names no Agent")
  func userCapture() throws {
    let (core, _) = try makeAgentCore()
    #expect(try core.capture(title: "Mine").capturedByAgent == nil)
  }

  @Test("the Agent's name is cleaned and cut, and unknown when it sent none")
  func agentName() {
    #expect(AgentIdentity(name: " Claude\n", batch: UUID()).name == "Claude")
    #expect(AgentIdentity(name: nil, batch: UUID()).name == "unknown")
    #expect(AgentIdentity(name: String(repeating: "x", count: 500), batch: UUID()).name.count == 60)
  }

  @Test("an overlong title is cut and kept on one line")
  func longTitle() throws {
    let (core, _) = try makeAgentCore()
    #expect(try core.agentCapture("Two\nlines").title == "Two lines")
    #expect(try core.agentCapture(String(repeating: "x", count: 5000)).title.count == 200)
  }

  @Test("an empty title, a refused link or too many Anchors or People write nothing")
  func refusals() throws {
    let (core, _) = try makeAgentCore()
    try core.capture(title: "Mine")
    let before = try core.contents()

    #expect(throws: CoreError.emptyTitle) { _ = try core.capture(title: " \n", links: [AgentLink(note)], as: claude) }
    #expect(throws: AgentChangeError.link("file:///etc/passwd", .schemeNotAllowed("file"))) {
      _ = try core.capture(title: "x @Ada", links: [AgentLink(note), AgentLink("file:///etc/passwd")], as: claude)
    }
    #expect(throws: AgentChangeError.tooManyAnchors(limit: 20)) {
      _ = try core.capture(title: "x", links: (0...20).map { AgentLink("https://a.example/\($0)") }, as: claude)
    }
    #expect(throws: AgentChangeError.tooManyPeople(limit: 20)) {
      let people = Dictionary(uniqueKeysWithValues: (0...20).map { ("Person \($0)", Direction.owed) })
      _ = try core.capture(title: "x", people: people, as: claude)
    }
    #expect(try core.contents() == before)
  }

  @Test("an Anchor shared with a Loop in any state Captures nothing and answers with those Loops, Open first")
  func sharedAnchors() throws {
    let (core, time) = try makeAgentCore()
    let states: [(String, (UUID) throws -> Void)] = [
      ("open", { _ in }), ("closed", { try core.close($0) }), ("let go", { try core.letGo($0) }),
    ]
    for (title, change) in states {
      let loop = try core.capture(title: title, anchor: Anchor.link(note))
      time.advance(by: .minutes(1))
      try change(loop.id)
    }
    let before = try core.contents()

    let outcome = try core.capture(title: "Plan @Ada", links: [AgentLink(page), AgentLink(note)], as: claude)
    guard case .sharesAnchors(let matches) = outcome else {
      Issue.record("expected the shared Anchors")
      return
    }
    #expect(matches.map(\.loop.title) == ["open", "let go", "closed"])
    #expect(matches.map(\.loop.state) == [.open, .letGo, .closed])
    #expect(try matches.allSatisfy { try $0.anchors.map(\.identifier) == [Anchor.link(note).identifier] })
    #expect(try core.contents() == before)
  }

  @Test("the user can confirm new work: both Loops then share the Anchor")
  func evenIfAnchored() throws {
    let (core, _) = try makeAgentCore()
    let first = try core.agentCapture("First", [note])
    let outcome = try core.capture(title: "Second", links: [AgentLink(note)], evenIfAnchored: true, as: claude)
    guard case .captured(let second) = outcome else {
      Issue.record("expected a Capture")
      return
    }
    #expect(try core.anchors(of: first.id).map(\.identifier) == core.anchors(of: second.id).map(\.identifier))
  }

  @Test("running a routine twice Captures a Loop with an exact Anchor once")
  func twice() throws {
    let (core, _) = try makeAgentCore()
    try core.agentCapture("Plan the week", [note, note])
    let again = try core.capture(title: "Plan the week", links: [AgentLink(note)], as: claude)
    guard case .sharesAnchors = again else {
      Issue.record("expected the shared Anchors")
      return
    }
    #expect(try core.openLoops().count == 1)
  }

  @Test("Coarse Anchors never count as shared")
  func coarse() throws {
    let (core, _) = try makeAgentCore()
    try core.agentCapture("First", ["https://claude.ai", "slack://open"])
    try core.agentCapture("Second", ["https://claude.ai", "slack://open"])
    #expect(try core.openLoops().count == 2)
  }

  @Test("it doesn't touch other Loops or the Focus")
  func leavesOthersAlone() throws {
    let (core, time) = try makeAgentCore()
    let mine = try core.capture(title: "Mine", anchor: Anchor.link(note))
    try core.focus(mine.id)
    try core.unfocus()
    let engaged = try core.lastEngagement(of: mine.id)
    time.advance(by: .hours(1))
    _ = try core.capture(title: "New", links: [AgentLink(note)], evenIfAnchored: true, as: claude)
    #expect(try core.lastEngagement(of: mine.id) == engaged)
    #expect(try core.focusedLoop() == nil)
    #expect(try core.loop(mine.id) == mine)
  }
}

@Suite("Agent adds an Anchor")
struct AgentAnchorTests {
  @Test("it is recorded as the Agent's, once per spot")
  func adds() throws {
    let (core, time) = try makeAgentCore()
    let loop = try core.capture(title: "Mine")
    time.advance(by: .minutes(1))
    let first = try core.addAnchor(AgentLink(note), to: loop.id, as: claude)
    let again = try core.addAnchor(AgentLink(note + "#Monday"), to: loop.id, as: claude)

    #expect(first.added)
    #expect(!again.added)
    #expect(try core.anchors(of: loop.id) == [first.anchor])
    #expect(try core.history(for: loop.id).map(\.change) == [.captured, .anchorAdded])
    #expect(try core.history(for: loop.id).last?.origin == .agent("Claude"))
    #expect(try core.loop(loop.id)?.capturedByAgent == nil)
  }

  @Test("it is not Engagement: the Loop still becomes a Loose End, unless the user adds the Anchor")
  func notEngagement() throws {
    let (core, time) = try makeAgentCore()
    let byAgent = try core.capture(title: "By the Agent")
    let byUser = try core.capture(title: "By the user")
    let elsewhere = Anchor.appWindow(bundleID: "com.apple.Notes", appName: "Notes", windowTitle: "Groceries")
    for _ in 0..<3 {
      time.advance(by: .days(1))
      try core.recordActivity(elsewhere)
    }
    _ = try core.addAnchor(AgentLink(note), to: byAgent.id, as: claude)
    try core.addAnchor(Anchor.link(note), to: byUser.id)

    #expect(try core.looseEnds().map(\.loop.id) == [byAgent.id])
    #expect(try core.lastEngagement(of: byAgent.id) == nil)
  }

  @Test("Activity counts from when the Agent added the Anchor, not before")
  func earlierActivity() throws {
    let (core, time) = try makeAgentCore()
    let loop = try core.capture(title: "Mine")
    let seen = try #require(Anchor.obsidianWindow(title: "Weekly plan - Work - Obsidian v1.6.7"))
    try core.recordActivity(seen)
    time.advance(by: .hours(1))
    _ = try core.addAnchor(AgentLink(note), to: loop.id, as: claude)
    #expect(try core.lastEngagement(of: loop.id) == nil)
    time.advance(by: .hours(1))
    try core.recordActivity(seen)
    #expect(try core.lastEngagement(of: loop.id) == time.now)
  }

  @Test("a Coarse Anchor is stored and reported as coarse")
  func coarse() throws {
    let (core, _) = try makeAgentCore()
    let loop = try core.capture(title: "Mine")
    let result = try core.addAnchor(AgentLink("https://claude.ai"), to: loop.id, as: claude)
    #expect(result.added)
    #expect(result.anchor.isCoarse)
    #expect(try core.anchors(of: loop.id) == [result.anchor])
  }

  @Test("unknown, Closed and Let go Loops and refused links are refused and write nothing")
  func refusals() throws {
    let (core, _) = try makeAgentCore()
    let open = try core.capture(title: "Open")
    let closed = try core.capture(title: "Closed")
    let letGo = try core.capture(title: "Let go")
    try core.close(closed.id)
    try core.letGo(letGo.id)
    let before = try core.contents()

    #expect(throws: CoreError.loopNotFound) { _ = try core.addAnchor(AgentLink(note), to: UUID(), as: claude) }
    for loop in [closed, letGo] {
      #expect(throws: CoreError.loopNotOpen) { _ = try core.addAnchor(AgentLink(note), to: loop.id, as: claude) }
    }
    #expect(throws: AgentChangeError.link("javascript:alert(1)", .schemeNotAllowed("javascript"))) {
      _ = try core.addAnchor(AgentLink("javascript:alert(1)"), to: open.id, as: claude)
    }
    #expect(try core.contents() == before)
  }
}

@Suite("Agent Capture limit")
struct AgentCaptureLimitTests {
  @Test("Agents together can Capture 20 Loops an hour by default; the next writes nothing")
  func limit() throws {
    let (core, time) = try makeAgentCore()
    let other = AgentIdentity(name: "Local model", batch: UUID())
    for index in 0..<20 { try core.agentCapture("Loop \(index)", as: index.isMultiple(of: 2) ? claude : other) }
    #expect(try core.recentAgentCaptures() == 20)
    let before = try core.contents()
    #expect(throws: AgentChangeError.captureLimitReached(limit: 20)) {
      _ = try core.capture(title: "One more @Ada", as: claude)
    }
    #expect(try core.contents() == before)

    time.advance(by: .hours(1))
    #expect(try core.recentAgentCaptures() == 0)
    try core.agentCapture("After an hour")
  }

  @Test("the window slides: room comes back as Captures get older than an hour")
  func sliding() throws {
    let (core, time) = try makeAgentCore()
    try core.setAgentCaptureLimit(2)
    try core.agentCapture("First")
    time.advance(by: .minutes(30))
    try core.agentCapture("Second")
    time.advance(by: .minutes(30))
    try core.agentCapture("Third")
    #expect(throws: AgentChangeError.captureLimitReached(limit: 2)) { _ = try core.capture(title: "4", as: claude) }
  }

  @Test("reset allows Capturing at once, more than once, and keeps Loops and history")
  func reset() throws {
    let (core, _) = try makeAgentCore()
    try core.setAgentCaptureLimit(1)
    for index in 0..<3 {
      let loop = try core.agentCapture("Loop \(index)")
      #expect(throws: AgentChangeError.captureLimitReached(limit: 1)) { _ = try core.capture(title: "x", as: claude) }
      try core.resetAgentCaptureLimit()
      #expect(try core.recentAgentCaptures() == 0)
      #expect(try core.history(for: loop.id).count == 1)
    }
    #expect(try core.openLoops().count == 3)
  }

  @Test("raising the limit makes room at once; lowering it below the count refuses")
  func changing() throws {
    let (core, _) = try makeAgentCore()
    try core.setAgentCaptureLimit(1)
    try core.agentCapture("First")
    try core.setAgentCaptureLimit(2)
    #expect(try core.agentCaptureLimit() == 2)
    try core.agentCapture("Second")
    try core.setAgentCaptureLimit(1)
    #expect(throws: AgentChangeError.captureLimitReached(limit: 1)) { _ = try core.capture(title: "x", as: claude) }
  }

  @Test("refused Captures and the user's own don't count, and other refusals come first")
  func whatCounts() throws {
    let (core, _) = try makeAgentCore()
    try core.setAgentCaptureLimit(1)
    try core.capture(title: "Mine")
    try core.capture(title: "Mine too")
    #expect(throws: CoreError.emptyTitle) { _ = try core.capture(title: "", as: claude) }
    #expect(try core.recentAgentCaptures() == 0)
    try core.agentCapture("First", [note])

    #expect(throws: CoreError.emptyTitle) { _ = try core.capture(title: "", as: claude) }
    #expect(throws: AgentChangeError.link("ssh://x", .schemeNotAllowed("ssh"))) {
      _ = try core.capture(title: "x", links: [AgentLink("ssh://x")], as: claude)
    }
    guard case .sharesAnchors = try core.capture(title: "x", links: [AgentLink(note)], as: claude) else {
      Issue.record("expected the shared Anchors")
      return
    }
    #expect(try core.recentAgentCaptures() == 1)
    try core.capture(title: "The user is never limited")
  }
}

@Suite("Agent batches")
struct AgentBatchTests {
  @Test("Loops of one Agent and one batch belong together; others don't")
  func membership() throws {
    let (core, _) = try makeAgentCore()
    let first = try core.agentCapture("First")
    let second = try core.agentCapture("Second")
    try core.agentCapture("Another batch", as: AgentIdentity(name: "Claude", batch: UUID()))
    try core.agentCapture("Another Agent", as: AgentIdentity(name: "Local model", batch: claude.batch))
    let mine = try core.capture(title: "Mine")

    let batch = try #require(try core.agentBatch(of: second.id))
    #expect(batch.agent == "Claude")
    #expect(batch.loops == [first, second])
    #expect(try core.agentBatch(of: mine.id) == nil)
  }

  @Test("letting go of a batch changes its Open Loops only, ends Focus, and can be undone exactly")
  func letGo() throws {
    let (core, time) = try makeAgentCore()
    let open = try core.agentCapture("Open")
    let focused = try core.agentCapture("Focused")
    let closed = try core.agentCapture("Closed")
    let alreadyLetGo = try core.agentCapture("Already let go")
    let mine = try core.capture(title: "Mine")
    try core.close(closed.id)
    try core.letGo(alreadyLetGo.id)
    try core.focus(focused.id)
    #expect(try core.agentBatch(of: open.id)?.openLoops.count == 2)
    time.advance(by: .minutes(1))

    let changed = try core.letGoOfAgentBatch(of: closed.id)
    #expect(Set(changed) == [open.id, focused.id])
    #expect(try core.focusedLoop() == nil)
    #expect(try core.openLoops() == [mine])
    #expect(try core.history(for: open.id).last?.change == .letGo)
    #expect(try core.history(for: open.id).last?.origin == .user)
    #expect(try core.history(for: alreadyLetGo.id).count == 2)

    for id in changed { try core.reopen(id) }
    #expect(Set(try core.openLoops().map(\.id)) == [open.id, focused.id, mine.id])
    #expect(try core.loop(closed.id)?.state == .closed)
  }

  @Test("letting go of the batch of a Loop the user Captured changes nothing")
  func notABatch() throws {
    let (core, _) = try makeAgentCore()
    let mine = try core.capture(title: "Mine")
    #expect(try core.letGoOfAgentBatch(of: mine.id).isEmpty)
    #expect(try core.openLoops() == [mine])
  }
}
