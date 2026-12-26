import Foundation
import Testing
import UnfocusedCore

private func web(_ url: String) -> Anchor {
  guard let anchor = Anchor.webPage(url: url, title: "", source: .safari) else {
    preconditionFailure("test URL must be valid")
  }
  return anchor
}

private func chat(_ windowTitle: String?) -> Anchor {
  .appWindow(bundleID: "com.example.chat", appName: "Chat", windowTitle: windowTitle)
}

private let coarseAnchors = [chat(nil), web("https://claude.ai")]

/// Stays on `anchor` for `minutes`, observed once a minute like the app does.
private func spend(_ minutes: Int, on anchor: Anchor, _ core: Core, _ time: TestTime) throws {
  try core.recordActivity(anchor)
  for _ in 0..<minutes {
    time.advance(by: .minutes(1))
    try core.recordActivity(anchor)
  }
}

@Suite("Coarse Anchors")
struct CoarseAnchorTests {
  @Test("an Anchor that names only an app or a website is coarse")
  func coarse() {
    #expect(chat(nil).isCoarse)
    #expect(chat("  ").isCoarse)
    #expect(web("https://claude.ai").isCoarse)
    #expect(web("https://claude.ai/").isCoarse)
    #expect(web("https://claude.ai/?utm_source=mail").isCoarse)
  }

  @Test("an Anchor with a window title, a path or a query is exact")
  func exact() throws {
    #expect(!chat("general").isCoarse)
    #expect(!chat("|").isCoarse)
    #expect(!web("https://claude.ai/chat/1").isCoarse)
    #expect(!web("https://example.com/?id=1").isCoarse)
    #expect(try !#require(Anchor.notionWindow(title: "Roadmap")).isCoarse)
    #expect(try !#require(Anchor.firefoxWindow(title: "Pricing — Mozilla Firefox")).anchor.isCoarse)
    #expect(try !#require(Anchor.file(url: URL(filePath: "/tmp/a.txt"), bundleID: "x")).isCoarse)
  }

  @Test("it is kept on the Loop, so it can be reopened", arguments: coarseAnchors)
  func kept(anchor: Anchor) throws {
    let (core, _) = try makeCore()
    let loop = try core.capture(title: "Spec", anchor: anchor)
    #expect(try core.anchors(of: loop.id) == [anchor])
  }

  @Test("being in it is not Engagement and doesn't end a Loose End", arguments: coarseAnchors)
  func noEngagement(anchor: Anchor) throws {
    let (core, time) = try makeCore()
    let loop = try core.capture(title: "Spec", anchor: anchor)
    for _ in 0..<3 {
      time.advance(by: .days(1))
      try spend(5, on: anchor, core, time)
    }
    #expect(try core.lastEngagement(of: loop.id) == nil)
    #expect(try core.looseEnds().map(\.loop.id) == [loop.id])
  }

  @Test("adding one in the app is still Engagement, like any edit")
  func addingIsEngagement() throws {
    let (core, time) = try makeCore()
    let loop = try core.capture(title: "Spec")
    time.advance(by: .hours(2))
    try core.addAnchor(chat(nil), to: loop.id)
    #expect(try core.lastEngagement(of: loop.id) == time.now)
  }

  @Test("time in it is Unfocused time", arguments: coarseAnchors)
  func noTime(anchor: Anchor) throws {
    let (core, time) = try makeCore()
    let start = time.now
    let loop = try core.capture(title: "Spec", anchor: anchor)
    try spend(5, on: anchor, core, time)
    #expect(try core.attributedActivity(from: start, to: time.now).map(\.reason) == [.unfocused])
    #expect(try core.timeSpent(on: loop.id, from: start, to: time.now) == 0)
  }

  @Test("during a Focus, time in it goes to the Focused Loop, not to the Loop that has it", arguments: coarseAnchors)
  func focusStillCounts(anchor: Anchor) throws {
    let (core, time) = try makeCore()
    let start = time.now
    _ = try core.capture(title: "Other", anchor: anchor)
    let focused = try core.capture(title: "Spec")
    try core.focus(focused.id)
    try spend(5, on: anchor, core, time)

    let attributed = try core.attributedActivity(from: start, to: time.now)
    #expect(attributed.map(\.loopID) == [focused.id])
    #expect(attributed.map(\.reason) == [.focus])
  }

  @Test("staying in it never suggests switching Focus", arguments: coarseAnchors)
  func noSilentSwitch(anchor: Anchor) throws {
    let (core, time) = try makeCore()
    _ = try core.capture(title: "Spec", anchor: anchor)
    try spend(10, on: anchor, core, time)
    #expect(try core.silentSwitchSuggestion() == nil)
  }

  @Test("it never matches another Loop's Anchor", arguments: coarseAnchors)
  func notShared(anchor: Anchor) throws {
    let (core, _) = try makeCore()
    _ = try core.capture(title: "Spec", anchor: anchor)
    #expect(try core.loop(anchoredAt: anchor) == nil)
    #expect(try core.relatedLoops(toCapture: "Groceries", anchor: anchor).isEmpty)
  }

  @Test("a page on the same website isn't related to a Loop that only names the website")
  func notRelated() throws {
    let (core, _) = try makeCore()
    _ = try core.capture(title: "Spec", anchor: web("https://claude.ai"))
    #expect(try core.relatedLoops(toCapture: "Groceries", anchor: web("https://claude.ai/chat/1")).isEmpty)
  }
}

@Suite("Activity before an Anchor was added")
struct AnchorAddedLaterTests {
  private let doc = web("https://example.com/doc")

  @Test("time before the Anchor was added stays Unfocused time, and the stretch splits there")
  func splitsWhenAdded() throws {
    let (core, time) = try makeCore()
    let start = time.now
    let loop = try core.capture(title: "Spec")
    try spend(4, on: doc, core, time)
    try core.addAnchor(doc, to: loop.id)
    try spend(6, on: doc, core, time)

    let attributed = try core.attributedActivity(from: start, to: time.now)
    #expect(attributed.map(\.loopID) == [nil, loop.id])
    #expect(attributed.map(\.duration) == [.minutes(4), .minutes(6)])
  }

  @Test("an Anchor added today doesn't change yesterday")
  func pastStaysPut() throws {
    let (core, time) = try makeCore()
    let start = time.now
    let loop = try core.capture(title: "Spec")
    try spend(5, on: doc, core, time)
    let end = time.now
    let before = try core.attributedActivity(from: start, to: end)

    time.advance(by: .days(1))
    try core.addAnchor(doc, to: loop.id)

    #expect(try core.attributedActivity(from: start, to: end) == before)
    #expect(try core.timeSpent(on: loop.id, from: start, to: time.now) == 0)
  }

  @Test("time in the Anchor before a Loop was Captured isn't Engagement; time after is")
  func engagementFromCapture() throws {
    let (core, time) = try makeCore()
    try spend(5, on: doc, core, time)
    time.advance(by: .minutes(1))
    let loop = try core.capture(title: "Spec", anchor: doc)
    #expect(try core.lastEngagement(of: loop.id) == nil)

    time.advance(by: .minutes(1))
    try core.recordActivity(doc)
    #expect(try core.lastEngagement(of: loop.id) == time.now)
  }

  @Test("before a Loop got a shared Anchor, the time stays with the Loop that already had it")
  func sharedAnchor() throws {
    let (core, time) = try makeCore()
    let start = time.now
    let first = try core.capture(title: "First", anchor: doc)
    try spend(3, on: doc, core, time)
    let second = try core.capture(title: "Second", anchor: doc)
    try spend(2, on: doc, core, time)

    let attributed = try core.attributedActivity(from: start, to: time.now)
    #expect(attributed.map(\.loopID) == [first.id, second.id])
    #expect(attributed.map(\.duration) == [.minutes(3), .minutes(2)])
  }

  @Test("adding the Anchor to a Loop that doesn't get the time leaves the stretch whole")
  func noNeedlessSplit() throws {
    let (core, time) = try makeCore()
    let start = time.now
    let old = try core.capture(title: "Old")
    try core.close(old.id)
    let current = try core.capture(title: "Current", anchor: doc)
    try spend(3, on: doc, core, time)
    try core.addAnchor(doc, to: old.id)
    try spend(2, on: doc, core, time)

    let attributed = try core.attributedActivity(from: start, to: time.now)
    #expect(attributed.map(\.loopID) == [current.id])
    #expect(attributed.map(\.duration) == [.minutes(5)])
  }
}
