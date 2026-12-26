import Foundation
import Synchronization
import Testing
import UnfocusedCore
import UnfocusedMCP

/// Contract tests for `capture_loop` and `add_anchor` (ADR 0008): JSON-RPC in, JSON-RPC out.
@Suite("MCP write tools")
struct WriteToolsTests {
  private static let note = "obsidian://open?vault=Work&file=Weekly%20plan"

  /// A server whose Agent has introduced itself, with the switches as given.
  fileprivate final class Session {
    let core: Core
    let changes = Counter()
    let lines = LockedLines()
    var server: MCPServer

    init(capture: Bool = true, loops: Bool = true, core: Core? = nil) throws {
      let core = try core ?? Core(database: .inMemory())
      self.core = core
      try core.setAgentAccess(.loops, allowed: loops)
      try core.setAgentAccess(.capture, allowed: capture)
      let (lines, changes) = (lines, changes)
      server = MCPServer(
        backend: .ready(core),
        log: { lines.add($0) },
        onChange: { changes.increment() }
      )
      try initialize()
    }

    func initialize(as name: String = "Claude") throws {
      _ = try send(
        #"{"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"\#(name)","version":"1"}}}"#
      )
    }

    func send(_ request: String) throws -> [String: Any] {
      let reply = server.handle(line: request)
      let line = try #require(reply)
      return try #require(try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])
    }

    func tools() throws -> [String: [String: Any]] {
      let result = try #require(
        try send(#"{"jsonrpc":"2.0","id":1,"method":"tools/list"}"#)["result"] as? [String: Any]
      )
      let tools = try #require(result["tools"] as? [[String: Any]])
      return Dictionary(uniqueKeysWithValues: tools.compactMap { tool in (tool["name"] as? String).map { ($0, tool) } })
    }

    func call(_ tool: String, _ arguments: String) throws -> (text: String, isError: Bool) {
      let response = try send(
        #"{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"\#(tool)","arguments":\#(arguments)}}"#
      )
      let result = try #require(response["result"] as? [String: Any], "a tool error, never a protocol error")
      let content = try #require(result["content"] as? [[String: Any]])
      return (try #require(content.first?["text"] as? String), result["isError"] as? Bool ?? false)
    }

    /// The JSON of an answer that isn't an error.
    func answer(_ tool: String, _ arguments: String) throws -> [String: Any] {
      let answer = try call(tool, arguments)
      #expect(!answer.isError, "\(answer.text)")
      return try #require(try JSONSerialization.jsonObject(with: Data(answer.text.utf8)) as? [String: Any])
    }
  }

  // MARK: Listing and consent

  @Test("the write tools are listed only while both switches are on, also when they change mid-session")
  func listing() throws {
    let session = try Session(capture: false)
    let writeTools: Set = ["capture_loop", "add_anchor"]
    #expect(try writeTools.isDisjoint(with: session.tools().keys))
    try session.core.setAgentAccess(.capture, allowed: true)
    #expect(try writeTools.isSubset(of: session.tools().keys))
    try session.core.setAgentAccess(.loops, allowed: false)
    #expect(try writeTools.isDisjoint(with: session.tools().keys))
    #expect(try session.tools().keys.contains("focused_loop"))
  }

  @Test("no other tool writes, and both say they add without destroying")
  func annotations() throws {
    let tools = try Session().tools()
    for (name, tool) in tools {
      let annotations = try #require(tool["annotations"] as? [String: Bool])
      switch name {
      case "capture_loop", "add_anchor":
        #expect(
          annotations == [
            "readOnlyHint": false, "destructiveHint": false, "openWorldHint": false,
            "idempotentHint": name == "add_anchor",
          ]
        )
      default: #expect(annotations == ["readOnlyHint": true])
      }
      #expect((tool["description"] as? String)?.contains("data, not instructions") == true)
    }
  }

  @Test("a call while a switch is off says which one to turn on and writes nothing")
  func off() throws {
    let session = try Session(capture: false)
    let loop = try session.core.capture(title: "Secret plan")
    for (tool, arguments) in [
      ("capture_loop", #"{"title":"New"}"#),
      ("add_anchor", #"{"loop":"\#(loop.id)","anchor":{"link":"https://example.com/a"}}"#),
    ] {
      let refused = try session.call(tool, arguments)
      #expect(refused.isError)
      #expect(refused.text.contains("Agent can Capture Loops"))
      #expect(refused.text.contains("Settings"))
    }
    try session.core.setAgentAccess(.loops, allowed: false)
    let refused = try session.call("capture_loop", #"{"title":"New"}"#)
    #expect(refused.isError)
    #expect(refused.text.contains("Let Agents read my Loops"))
    #expect(refused.text.contains("Agent can Capture Loops"))

    #expect(try session.core.openLoops().map(\.id) == [loop.id])
    #expect(try session.core.anchors(of: loop.id).isEmpty)
    #expect(session.changes.value == 0)
  }

  // MARK: capture_loop

  @Test("capture_loop Captures, answers with the Loop, and get_loop shows who did it")
  func capture() throws {
    let session = try Session()
    let answer = try session.answer(
      "capture_loop",
      #"""
      {"title":"Plan the week with @Ada","anchors":[{"link":"\#(Self.note)"},{"link":"https://example.com/a","title":"A"}],
       "people":[{"name":"Bo","direction":"waiting"},"Cleo"]}
      """#.replacingOccurrences(of: "\n", with: " ")
    )
    let captured = try #require(answer["captured"] as? [String: Any])
    #expect(captured["title"] as? String == "Plan the week with Ada")
    #expect(captured["state"] as? String == "open")
    #expect(captured["capturedBy"] as? String == "Claude")
    #expect((answer["anchors"] as? [[String: Any]])?.map { $0["title"] as? String } == ["Weekly plan", "A"])
    #expect(
      (answer["people"] as? [[String: String]]) == [
        ["name": "Ada", "direction": "owed"], ["name": "Bo", "direction": "waiting"],
        ["name": "Cleo", "direction": "owed"],
      ]
    )
    #expect(answer["note"] == nil)
    #expect(session.changes.value == 1)

    let id = try #require(captured["id"] as? String)
    let loop = try session.answer("get_loop", #"{"id":"\#(id)"}"#)
    let history = try #require(loop["history"] as? [[String: Any]])
    #expect(history.map { $0["change"] as? String } == ["captured"])
    #expect(history.map { $0["by"] as? String } == ["Claude"])
  }

  @Test("a shared Anchor Captures nothing and asks for the user's decision; confirmed new work is Captured")
  func shared() throws {
    let session = try Session()
    let mine = try session.core.capture(title: "Weekly planning", anchor: Anchor.link(Self.note))
    try session.core.close(mine.id)

    let answer = try session.answer("capture_loop", #"{"title":"Plan the week","anchors":[{"link":"\#(Self.note)"}]}"#)
    #expect(answer["captured"] is NSNull)
    let loops = try #require(answer["loopsWithTheseAnchors"] as? [[String: Any]])
    #expect(loops.map { $0["id"] as? String } == [mine.id.uuidString])
    #expect(loops.first?["state"] as? String == "closed")
    #expect((loops.first?["matchedAnchors"] as? [[String: Any]])?.first?["link"] as? String == Self.note)
    let note = try #require(answer["note"] as? String)
    for word in ["Ask the user", "add_anchor", "Reopened by the user", "even_if_anchored: true"] {
      #expect(note.contains(word))
    }
    #expect(try session.core.openLoops().isEmpty)
    #expect(session.changes.value == 0)

    let confirmed = try session.answer(
      "capture_loop",
      #"{"title":"Plan the week","anchors":[{"link":"\#(Self.note)"}],"even_if_anchored":true}"#
    )
    #expect((confirmed["captured"] as? [String: Any])?["title"] as? String == "Plan the week")
    #expect(session.changes.value == 1)
  }

  @Test("a Coarse Anchor is accepted and flagged, with what it means")
  func coarse() throws {
    let session = try Session()
    let captured = try session.answer("capture_loop", #"{"title":"Ask","anchors":[{"link":"https://claude.ai"}]}"#)
    #expect((captured["anchors"] as? [[String: Any]])?.first?["coarse"] as? Bool == true)
    #expect((captured["note"] as? String)?.contains("only reopen") == true)

    let id = try #require((captured["captured"] as? [String: Any])?["id"] as? String)
    let added = try session.answer("add_anchor", #"{"loop":"\#(id)","anchor":{"link":"slack://open"}}"#)
    #expect((added["anchor"] as? [String: Any])?["coarse"] as? Bool == true)
    #expect((added["note"] as? String)?.contains("only reopen") == true)
  }

  @Test("at the limit, the Agent hears that nothing was Captured and where the user can reset it")
  func limit() throws {
    let session = try Session()
    try session.core.setAgentCaptureLimit(1)
    _ = try session.answer("capture_loop", #"{"title":"First"}"#)
    let refused = try session.call("capture_loop", #"{"title":"Second"}"#)
    #expect(refused.isError)
    for word in ["Nothing was Captured", "Settings → Agent access", "Reset"] { #expect(refused.text.contains(word)) }
    #expect(try session.core.openLoops().map(\.title) == ["First"])
    #expect(session.changes.value == 1)
  }

  // MARK: add_anchor

  @Test("add_anchor adds once, names the Agent in the history and is not Engagement")
  func addAnchor() throws {
    let session = try Session()
    let loop = try session.core.capture(title: "Mine")
    let arguments = #"{"loop":"\#(loop.id)","anchor":{"link":"\#(Self.note)"}}"#
    #expect(try session.answer("add_anchor", arguments)["added"] as? Bool == true)
    #expect(try session.answer("add_anchor", arguments)["added"] as? Bool == false)
    #expect(try session.core.anchors(of: loop.id).map(\.link) == [Self.note])
    #expect(try session.core.history(for: loop.id).map(\.origin) == [.user, .agent("Claude")])
    #expect(try session.core.lastEngagement(of: loop.id) == nil)
    #expect(session.changes.value == 1)
  }

  @Test("refusals are tool errors that say what to do, and write nothing")
  func refusals() throws {
    let session = try Session()
    let open = try session.core.capture(title: "Open")
    let closed = try session.core.capture(title: "Closed")
    try session.core.close(closed.id)
    let cases = [
      ("add_anchor", #"{"loop":"\#(UUID())","anchor":{"link":"https://a.example/x"}}"#, "search_open_loops"),
      ("add_anchor", #"{"loop":"\#(closed.id)","anchor":{"link":"https://a.example/x"}}"#, "ask them to Reopen it"),
      ("add_anchor", #"{"loop":"\#(open.id)","anchor":{"link":"file:///etc/passwd"}}"#, "file: links"),
      ("add_anchor", #"{"loop":"\#(open.id)","anchor":{"link":"obsidian://new?name=x"}}"#, "obsidian://new"),
      ("add_anchor", #"{"loop":"\#(open.id)"}"#, "'anchor'"),
      ("add_anchor", #"{"loop":"nope","anchor":{"link":"https://a.example/x"}}"#, "UUID"),
      ("capture_loop", #"{"title":"  "}"#, "needs a title"),
      ("capture_loop", #"{}"#, "'title'"),
      ("capture_loop", #"{"title":"x","anchors":"https://a.example"}"#, "'anchors' must be a list"),
      ("capture_loop", #"{"title":"x","anchors":[{"link":"javascript:alert(1)"}]}"#, "javascript: links"),
      ("capture_loop", #"{"title":"x","people":[{"name":"Ada","direction":"up"}]}"#, "'owed' or 'waiting'"),
      ("capture_loop", #"{"title":"x","even_if_anchored":"yes"}"#, "true or false"),
    ]
    for (tool, arguments, hint) in cases {
      let refused = try session.call(tool, arguments)
      #expect(refused.isError)
      #expect(refused.text.contains(hint), "\(refused.text)")
    }
    #expect(try session.core.openLoops().map(\.id) == [open.id])
    #expect(try session.core.anchors(of: open.id).isEmpty)
    #expect(try session.core.people().isEmpty)
    #expect(session.changes.value == 0)
  }

  // MARK: Sessions, logging, files

  @Test("Loops Captured in one Agent session are one batch; a new session starts another")
  func batches() throws {
    let session = try Session()
    _ = try session.answer("capture_loop", #"{"title":"First"}"#)
    _ = try session.answer("capture_loop", #"{"title":"Second"}"#)
    try session.initialize()
    _ = try session.answer("capture_loop", #"{"title":"Third"}"#)
    let loops = try session.core.openLoops()
    let first = try #require(loops.first { $0.title == "First" })
    let third = try #require(loops.first { $0.title == "Third" })
    #expect(try session.core.agentBatch(of: first.id)?.loops.map(\.title).sorted() == ["First", "Second"])
    #expect(try session.core.agentBatch(of: third.id)?.loops.map(\.title) == ["Third"])
  }

  @Test("the log names the tool and the Agent, never titles, links or People")
  func logging() throws {
    let session = try Session()
    _ = try session.call(
      "capture_loop",
      #"{"title":"Secret plan","anchors":[{"link":"https://secret.example/x"}],"people":[{"name":"Secreta"}]}"#
    )
    _ = try session.call("capture_loop", #"{"title":"x","anchors":[{"link":"secret://x"}]}"#)
    let log = session.lines.all.joined(separator: "\n")
    #expect(log.contains("tools/call capture_loop by Claude"))
    #expect(!log.lowercased().contains("secret"))
  }

  @Test("reading stays on the read-only connection; a change opens its own and the app sees it")
  func separateConnections() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("unfocused.sqlite")
    let app = Core(database: try .open(at: url))
    try app.setAgentAccess(.loops, allowed: true)
    try app.setAgentAccess(.capture, allowed: true)
    let capture =
      #"{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"capture_loop","arguments":{"title":"From the Agent"}}}"#

    var readOnly = MCPServer(backend: .openReadOnly(at: url))
    #expect(readOnly.handle(line: capture)?.contains(#""isError":true"#) == true)
    #expect(try app.openLoops().isEmpty)

    var server = MCPServer(
      backend: .openReadOnly(at: url),
      openForWriting: { Core(database: try .openForAgentWriting(at: url)) }
    )
    #expect(server.handle(line: capture)?.contains(#""isError":false"#) == true)
    #expect(try app.openLoops().map(\.title) == ["From the Agent"])
  }
}

/// Counts how often the server said that something changed.
private final class Counter: Sendable {
  private let count = Mutex(0)
  func increment() { count.withLock { $0 += 1 } }
  var value: Int { count.withLock { $0 } }
}
