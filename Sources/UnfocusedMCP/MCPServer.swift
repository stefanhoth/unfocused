public import Foundation
public import UnfocusedCore

/// The MCP protocol layer (ADR 0007): a minimal JSON-RPC 2.0 server for tools over newline-delimited
/// messages. Everything goes through ``handle(line:)``, the one seam; replacing this type with the
/// official Swift SDK later changes nothing else.
public struct MCPServer {
  public static let version = "1"
  /// Newest first. An unknown requested version is answered with the first one.
  public static let supportedProtocolVersions = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]

  /// What the tools read from.
  public enum Backend {
    case ready(Core)
    /// The database could not be opened; the message says what the user can do. The server still
    /// answers the handshake and lists tools, and answers every tool call with this message.
    case unavailable(String)

    /// Opens the database read-only (never creates, migrates or writes).
    public static func openReadOnly(at url: URL) -> Backend {
      do {
        return .ready(Core(database: try UnfocusedDatabase.openReadOnly(at: url)))
      } catch {
        return .unavailable(error.localizedDescription)
      }
    }
  }

  private let backend: Backend
  private let tools: [any MCPTool]
  private let log: @Sendable (String) -> Void
  private let onCall: @Sendable (AgentCall) -> Void
  private let openForWriting: (@Sendable () throws -> Core)?
  private let onChange: @Sendable () -> Void
  private let now: @Sendable () -> Date
  /// The Agent's name from `initialize`'s `clientInfo`, for the call log.
  public private(set) var clientName: String?
  /// One per Agent session: what the Agent Captures in it can be let go together (ADR 0008).
  private var batch = UUID()

  /// - Parameters:
  ///   - log: receives one line per request: method and tool name, never arguments or results.
  ///   - onCall: receives every `tools/call`, answered or refused (what Settings shows as last use).
  ///   - openForWriting: opens Core for one change by a write tool. Reading never uses it. Without
  ///     it, write tools use the backend's Core.
  ///   - onChange: called after a write tool changed something, so the app can refresh.
  ///   - now: the clock for the call record.
  public init(
    backend: Backend,
    tools: [any MCPTool] = ToolRegistry.all,
    log: @escaping @Sendable (String) -> Void = { _ in },
    onCall: @escaping @Sendable (AgentCall) -> Void = { _ in },
    openForWriting: (@Sendable () throws -> Core)? = nil,
    onChange: @escaping @Sendable () -> Void = {},
    now: @escaping @Sendable () -> Date = { Date() }
  ) {
    self.backend = backend
    self.tools = tools
    self.log = log
    self.onCall = onCall
    self.openForWriting = openForWriting
    self.onChange = onChange
    self.now = now
  }

  /// Handles one incoming message line. Returns the response line, or `nil` for notifications.
  public mutating func handle(line: String) -> String? {
    guard let message = JSONValue(parsing: line) else {
      return Self.error(id: .null, code: -32700, message: "Parse error")
    }
    guard let request = message.object, let method = request["method"]?.string else {
      return Self.error(id: .null, code: -32600, message: "Invalid Request")
    }
    guard let id = request["id"] else {
      log("notification \(method)")
      return nil
    }
    let params = request["params"]?.object ?? [:]
    switch method {
    case "initialize":
      log("initialize")
      return Self.result(id: id, initialize(params))
    case "ping":
      log("ping")
      return Self.result(id: id, [:])
    case "tools/list":
      log("tools/list")
      return Self.result(id: id, ["tools": .array(listedTools.map(Self.describe))])
    case "tools/call":
      return Self.result(id: id, call(params))
    default:
      log("unknown method \(method)")
      return Self.error(id: id, code: -32601, message: "Method not found: \(method)")
    }
  }

  // MARK: Methods

  private mutating func initialize(_ params: [String: JSONValue]) -> JSONValue {
    clientName = params["clientInfo"]?.object?["name"]?.string
    batch = UUID()
    let requested = params["protocolVersion"]?.string
    let version = requested.flatMap { Self.supportedProtocolVersions.contains($0) ? $0 : nil }
    return [
      "protocolVersion": .string(version ?? Self.supportedProtocolVersions[0]),
      "capabilities": ["tools": ["listChanged": false]],
      "serverInfo": ["name": "unfocused-mcp", "version": .string(Self.version)],
    ]
  }

  /// The tools to offer now: write tools only while the user allows Agents to Capture (ADR 0008).
  /// Read tools are always listed, and say how to turn access on when called.
  private var listedTools: [any MCPTool] {
    let canCapture: Bool
    if case .ready(let core) = backend {
      canCapture = (try? core.agentAccessDecision(for: .capture)) == .allowed
    } else {
      canCapture = false
    }
    return tools.filter { canCapture || !($0 is any MCPWriteTool) }
  }

  private func call(_ params: [String: JSONValue]) -> JSONValue {
    guard let name = params["name"]?.string else {
      return Self.toolResult("Missing tool name. Call tools/list to see the tools.", isError: true)
    }
    let tool = tools.first(where: { $0.name == name })
    // Only the name of a tool we offer is recorded; anything else an Agent sent stays out of the log.
    let recordedTool = tool?.name ?? "unknown"
    func record(refused: Bool) {
      let call = AgentCall(date: now(), agent: clientName, tool: recordedTool, refused: refused)
      log(call.logLine)
      onCall(call)
    }
    // The consent gate (ADR 0007): checked on every call, before anything else is answered, so a
    // refused call reveals no data, not even which tools exist beyond the listed ones.
    if case .ready(let core) = backend {
      let decision: AgentAccessDecision
      do {
        decision = try core.agentAccessDecision(for: tool?.requiredAccess ?? .loops)
      } catch {
        // Fail closed: if the switch can't be read, nothing is shared.
        record(refused: true)
        return Self.toolResult(Self.unreadableRefusal, isError: true)
      }
      if decision != .allowed {
        record(refused: true)
        return Self.toolResult(Self.refusal(decision, for: tool?.requiredAccess ?? .loops), isError: true)
      }
    }
    record(refused: false)
    guard let tool else {
      let known = listedTools.map(\.name).joined(separator: ", ")
      return Self.toolResult("Unknown tool '\(name)'. Available tools: \(known).", isError: true)
    }
    let arguments: ToolArguments
    switch params["arguments"] {
    case nil, .null?: arguments = ToolArguments()
    case .object(let values)?: arguments = ToolArguments(values)
    default: return Self.toolResult("Arguments must be a JSON object.", isError: true)
    }
    switch backend {
    case .unavailable(let message):
      return Self.toolResult(message, isError: true)
    case .ready(let core):
      do {
        guard let tool = tool as? any MCPWriteTool else {
          return Self.toolResult(try tool.call(arguments: arguments, core: core), isError: false)
        }
        let agent = AgentIdentity(name: clientName, batch: batch)
        let change = try tool.change(arguments: arguments, core: openForWriting?() ?? core, agent: agent)
        if change.changed { onChange() }
        return Self.toolResult(change.text, isError: false)
      } catch {
        return Self.toolResult(Self.message(for: error), isError: true)
      }
    }
  }

  /// Fail-closed answer when the access switch itself couldn't be read.
  static let unreadableRefusal =
    "unfocused could not check whether Agent access is allowed, so it shares nothing. Ask the user to open unfocused and check Settings → Agent access, then try again."

  /// What the Agent tells the user when access is off.
  static func refusal(_ decision: AgentAccessDecision, for scope: AgentAccessScope = .loops) -> String {
    switch decision {
    case .loopsOff where scope == .capture:
      return
        "Agent access is off, so nothing was changed. To allow it, tell the user to open unfocused, go to Settings, and turn on \"Let Agents read my Loops\" and \"Agent can Capture Loops\" under Agent access. It applies to the next request; no restart needed."
    case .captureOff:
      return
        "Agents can't Capture Loops yet, so nothing was changed. To allow it, tell the user to open unfocused, go to Settings, and turn on \"Agent can Capture Loops\" under Agent access. It applies to the next request; no restart needed."
    case .allowed, .loopsOff:
      return
        "Agent access is off, so unfocused shares nothing yet. To allow it, tell the user to open unfocused, go to Settings, and turn on \"Let Agents read my Loops\" under Agent access. It applies to the next request; no restart needed."
    case .activityOff:
      return
        "Agent access to Activity is off. To allow it, tell the user to open unfocused, go to Settings, and turn on \"Let Agents read my Activity\" under Agent access. It applies to the next request; no restart needed."
    }
  }

  /// What the Agent reads when a call failed, with what to do next.
  static func message(for error: any Error) -> String {
    switch error {
    case AgentChangeError.accessOff(let decision):
      refusal(decision, for: .capture)
    case AgentChangeError.link(let link, .invalid):
      "'\(link)' is not a link that can be opened, so nothing was changed. Send a full link, such as https://… or obsidian://…"
    case AgentChangeError.link(_, .schemeNotAllowed(let scheme)):
      "\(scheme): links can't be Anchors, so nothing was changed. Allowed are web pages (https) and obsidian, slack, notion, todoist and message links."
    case AgentChangeError.link(_, .actionNotAllowed(let action)):
      "\(action) links can't be Anchors, because an Anchor may only open a spot, so nothing was changed. Send a link that opens the note, conversation, page or task."
    case AgentChangeError.tooManyAnchors(let limit):
      "A Loop can be Captured with at most \(limit) Anchors, so nothing was changed."
    case AgentChangeError.tooManyPeople(let limit):
      "A Loop can be Captured with at most \(limit) People, so nothing was changed."
    case AgentChangeError.captureLimitReached(let limit):
      "Nothing was Captured: Agents already Captured \(limit) Loops in the last hour, which is the limit. Tell the user. If they want more now, they can click Reset in unfocused under Settings → Agent access. Don't retry before that."
    case CoreError.emptyTitle:
      "A Loop needs a title, so nothing was changed."
    case CoreError.loopNotFound:
      "There is no Loop with that id, so nothing was changed. Use search_open_loops or list_loops to find Loop ids."
    case CoreError.loopNotOpen:
      "That Loop is Closed or Let go, so nothing was changed. Only the user can bring it back: ask them to Reopen it in unfocused, then try again."
    default:
      error.localizedDescription
    }
  }

  // MARK: Encoding

  private static func describe(_ tool: any MCPTool) -> JSONValue {
    var annotations: JSONValue = ["readOnlyHint": true]
    if let tool = tool as? any MCPWriteTool {
      // `destructiveHint` and `openWorldHint` default to true, so they are always sent.
      annotations = [
        "readOnlyHint": false, "destructiveHint": false, "openWorldHint": false,
        "idempotentHint": .bool(tool.isIdempotent),
      ]
    }
    return [
      "name": .string(tool.name),
      "description": .string(tool.description),
      "inputSchema": tool.inputSchema,
      "annotations": annotations,
    ]
  }

  private static func toolResult(_ text: String, isError: Bool) -> JSONValue {
    ["content": [["type": "text", "text": .string(text)]], "isError": .bool(isError)]
  }

  private static func result(id: JSONValue, _ result: JSONValue) -> String {
    JSONValue.object(["jsonrpc": "2.0", "id": id, "result": result]).compact()
  }

  private static func error(id: JSONValue, code: Int, message: String) -> String {
    let error: JSONValue = ["code": .number(Double(code)), "message": .string(message)]
    return JSONValue.object(["jsonrpc": "2.0", "id": id, "error": error]).compact()
  }
}
