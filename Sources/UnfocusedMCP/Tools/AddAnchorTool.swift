public import UnfocusedCore

/// Adds one Anchor to an Open Loop (ADR 0008). Not Engagement.
public struct AddAnchorTool: MCPWriteTool {
  public init() {}

  public let name = "add_anchor"
  public let isIdempotent = true
  public let description = ToolDescription.make(
    "Adds an Anchor to an Open Loop: a link to the exact spot where the work lives. Only call it when the user asked for it. Adding a spot the Loop already has changes nothing. Get ids from search_open_loops or list_loops."
  )
  public let inputSchema: JSONValue = [
    "type": "object",
    "properties": [
      "loop": ["type": "string", "description": "The Loop id, as returned by search_open_loops or capture_loop."],
      "anchor": CaptureLoopTool.anchorSchema,
    ],
    "required": ["loop", "anchor"],
  ]

  public func change(arguments: ToolArguments, core: Core, agent: AgentIdentity) throws -> ToolChange {
    let loop = try arguments.uuid("loop")
    let link: AgentLink
    switch arguments.values["anchor"] {
    case .string(let text)?: link = AgentLink(text)
    case .object(let fields)?: link = try AgentLink(arguments: ToolArguments(fields))
    default: throw ToolError("Argument 'anchor' must be an object with 'link'.")
    }
    let result = try core.addAnchor(link, to: loop, as: agent)
    var answer: [String: JSONValue] = [
      "loop": .string(loop.uuidString), "added": .bool(result.added), "anchor": result.anchor.json,
    ]
    if result.anchor.isCoarse {
      answer["note"] = .string(Anchor.coarseNote)
    } else if !result.added {
      answer["note"] = "The Loop already has an Anchor at this spot, so nothing changed."
    }
    return ToolChange(JSONValue.object(answer).pretty(), changed: result.added)
  }
}
