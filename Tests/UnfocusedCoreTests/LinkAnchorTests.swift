import Foundation
import Testing
import UnfocusedCore

@Suite("Anchors from links an Agent sends")
struct LinkAnchorTests {
  private func identifier(_ link: String) throws -> String { try Anchor.link(link).identifier }

  @Test(
    "allowed links make Anchors that open the link they came with",
    arguments: [
      ("https://example.com/a?id=7", Source.web, "example.com"),
      ("obsidian://open?vault=Work&file=Weekly%20plan", .app("md.obsidian"), "Weekly plan"),
      ("slack://channel?team=T1&id=C024BE91L", .app("com.tinyspeck.slackmacgap"), "Slack conversation"),
      ("notion://www.notion.so/Launch-0123456789abcdef", .app("notion.id"), "Notion page"),
      ("todoist://task?id=42", .app("com.todoist.mac.Todoist"), "Todoist task"),
    ]
  )
  func allowed(link: String, source: Source, title: String) throws {
    let anchor = try Anchor.link(link)
    #expect(anchor.link == link)
    #expect(anchor.source == source)
    #expect(anchor.title == title)
    #expect(!anchor.isCoarse)
  }

  @Test(
    "other schemes are refused by name",
    arguments: [
      ("file:///etc/passwd", "file"), ("javascript:alert(1)", "javascript"), ("data:text/html,hi", "data"),
      ("JavaScript:alert(1)", "javascript"), ("ssh://host", "ssh"), ("shortcuts://run-shortcut?name=x", "shortcuts"),
    ]
  )
  func refusedSchemes(link: String, scheme: String) {
    #expect(throws: AnchorLinkError.schemeNotAllowed(scheme)) { try Anchor.link(link) }
  }

  @Test(
    "app links that do more than open something are refused",
    arguments: [
      ("obsidian://new?vault=Work&name=x&content=y", "obsidian://new"),
      ("obsidian://advanced-uri?commandid=delete", "obsidian://advanced-uri"),
      ("todoist://addtask?content=x", "todoist://addtask"),
      ("notion://evil.example/x", "notion://evil.example"),
    ]
  )
  func refusedActions(link: String, action: String) {
    #expect(throws: AnchorLinkError.actionNotAllowed(action)) { try Anchor.link(link) }
  }

  @Test("text that is no link is refused", arguments: ["", "  ", "Weekly plan", "https://", "https://a.b/\u{0}x"])
  func invalid(text: String) {
    #expect(throws: AnchorLinkError.invalid) { try Anchor.link(text) }
  }

  @Test("the same spot spelled differently is the same Anchor")
  func spellings() throws {
    #expect(
      try identifier("HTTPS://Example.com/a/?utm_source=x&id=7") == identifier("https://example.com/a?id=7")
    )
    #expect(
      try identifier("Obsidian://Open?file=Plans%2FWeekly%20plan.md&vault=Work")
        == identifier("obsidian://vault/Work/Plans/Weekly%20plan")
    )
    #expect(
      try identifier("notion://www.notion.so/Launch-01/") == identifier("https://www.notion.so/Launch-01?utm_source=x")
    )
  }

  @Test("a slack:// link and a copied Slack link to the same thread are the same Anchor")
  func slackThread() throws {
    let copied = try #require(
      Anchor.slackLink(
        "https://acme.slack.com/archives/C024BE91L/p1700000000123456?thread_ts=1699999999.000100&cid=C024BE91L"
      )
    )
    #expect(try identifier("slack://channel?team=T1&id=C024BE91L&message=1699999999.000100") == copied.identifier)
    #expect(try Anchor.link(copied.link) == Anchor.slackLink(copied.link))
  }

  @Test("an obsidian:// link is the spot Activity sees for the same note")
  func obsidianActivity() throws {
    let seen = try #require(Anchor.obsidianWindow(title: "Weekly plan - Work - Obsidian v1.6.7"))
    #expect(try identifier("obsidian://open?vault=Work&file=Plans%2FWeekly%20plan#Monday") == seen.identifier)
    #expect(try identifier("obsidian://open?vault=Work&file=Plans%2FWeekly%20plan%23Monday") == seen.identifier)
  }

  @Test("a Mail link is the same Anchor as the captured message")
  func mail() throws {
    let captured = try #require(Anchor.mailMessage(messageID: "<abc@example.com>", subject: "Offer"))
    #expect(try Anchor.link(captured.link).identifier == captured.identifier)
  }

  @Test(
    "a link that names only an app or a website is coarse, and still opens",
    arguments: ["https://claude.ai/", "slack://open", "obsidian://open?vault=Work", "notion://www.notion.so"]
  )
  func coarse(link: String) throws {
    let anchor = try Anchor.link(link)
    #expect(anchor.isCoarse)
    #expect(anchor.link == link)
  }

  @Test("titles are one line and cut at a fixed length")
  func titles() throws {
    #expect(try Anchor.link("https://example.com/a", title: " Two\nlines\u{202E} ").title == "Two lines")
    #expect(try Anchor.link("https://example.com/a", title: String(repeating: "x", count: 500)).title.count == 200)
  }

  @Test("the destination comes from the link, whatever the title says")
  func destination() throws {
    #expect(
      try Anchor.link("https://google.com@evil.example/x", title: "google.com").destination == .host("evil.example")
    )
    #expect(try Anchor.link("obsidian://open?vault=W&file=n").destination == .app("md.obsidian"))
    #expect(
      Anchor.appWindow(bundleID: "com.apple.Notes", appName: "Notes", windowTitle: "x").destination
        == .app("com.apple.Notes")
    )
    #expect(
      try #require(Anchor.firefoxWindow(title: "Pricing — Mozilla Firefox")).anchor.destination
        == .app("org.mozilla.firefox")
    )
  }

  @Test("Anchors from links keep everything when stored")
  func roundTrip() throws {
    let (core, _) = try makeCore()
    let loop = try core.capture(title: "Plan the week")
    let anchors = try [
      Anchor.link("https://example.com/a", title: "A"), Anchor.link("obsidian://open?vault=Work&file=Weekly%20plan"),
    ]
    for anchor in anchors { try core.addAnchor(anchor, to: loop.id) }
    #expect(try core.anchors(of: loop.id) == anchors)
  }

  @Test("Slack Anchors stored before the identifier changed still match the same thread")
  func migratesSlack() throws {
    let scratch = Scratch()
    defer { scratch.cleanUp() }
    let old = try UnfocusedDatabase.open(at: scratch.url)
    let anchor = try #require(Anchor.slackLink("https://acme.slack.com/archives/C024BE91L/p1699999999000100"))
    let loop = try Core(database: old).capture(title: "Answer the thread", anchor: anchor)
    try old.close()
    try scratch.rewindToBeforeAgentCapture()
    try scratch.sql("UPDATE anchor SET identifier = 'slack:acme/C024BE91L/1699999999.000100'")

    let migrated = try Core(database: .open(at: scratch.url))
    #expect(try migrated.loop(anchoredAt: anchor)?.id == loop.id)
  }
}
