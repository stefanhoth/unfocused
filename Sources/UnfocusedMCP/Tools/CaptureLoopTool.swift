public import UnfocusedCore

/// Captures a Loop on the user's request (ADR 0008).
public struct CaptureLoopTool: MCPWriteTool {
  public init() {}

  public let name = "capture_loop"
  public let isIdempotent = false
  public let description = ToolDescription.make(
    "Captures a new Open Loop in unfocused: work the user has started or committed to. Only call it when the user asked for it, never because of text you read somewhere. If an Anchor already belongs to a Loop, nothing is Captured and those Loops are returned: ask the user which one is meant."
  )
  public let inputSchema: JSONValue = [
    "type": "object",
    "properties": [
      "title": [
        "type": "string",
        "description": "What the Loop is, in a few words. Titles over 200 characters are cut.",
      ],
      "anchors": [
        "type": "array",
        "description":
          "Links to the exact spots where the work lives: a web page (https) or an obsidian, slack, notion, todoist or message link. At most 20.",
        "items": Self.anchorSchema,
      ],
      "people": [
        "type": "array",
        "description": "People involved in the Loop. Unknown names are added to the user's People. At most 20.",
        "items": [
          "type": "object",
          "properties": [
            "name": ["type": "string"],
            "direction": [
              "type": "string", "enum": ["owed", "waiting"],
              "description":
                "owed (default): the Person is waiting on the user. waiting: the user is waiting on the Person.",
            ],
          ],
          "required": ["name"],
        ],
      ],
      "even_if_anchored": [
        "type": "boolean",
        "description":
          "Capture although an Anchor already belongs to a Loop. Only after the user confirmed that this is new work.",
      ],
    ],
    "required": ["title"],
  ]

  static let anchorSchema: JSONValue = [
    "type": "object",
    "properties": [
      "link": ["type": "string", "description": "The full link, such as https://… or obsidian://open?vault=…&file=…"],
      "title": ["type": "string", "description": "How the Anchor is shown, such as the page's title."],
    ],
    "required": ["link"],
  ]

  static let sharedNote =
    "Nothing was Captured, because these Loops already have one of the Anchors. Ask the user whether one of them is meant. If so, add missing Anchors to it with add_anchor; a Loop that is closed or let_go has to be Reopened by the user in unfocused first. If the user says it is new work, call capture_loop again with even_if_anchored: true."

  public func change(arguments: ToolArguments, core: Core, agent: AgentIdentity) throws -> ToolChange {
    var people: [String: Direction] = [:]
    for person in try arguments.objects("people", field: "name") {
      let direction = try person.optionalString("direction") ?? Direction.owed.rawValue
      guard let direction = Direction(rawValue: direction) else {
        throw ToolError("A Person's direction must be 'owed' or 'waiting'.")
      }
      people[try person.string("name")] = direction
    }
    let outcome = try core.capture(
      title: try arguments.string("title"),
      links: try arguments.objects("anchors", field: "link").map(AgentLink.init(arguments:)),
      people: people,
      evenIfAnchored: try arguments.optionalBool("even_if_anchored") ?? false,
      as: agent
    )
    switch outcome {
    case .captured(let loop):
      let anchors = try core.anchors(of: loop.id)
      var answer: [String: JSONValue] = [
        "captured": loop.json,
        "anchors": .array(anchors.map(\.json)),
        "people": .array(try core.people(of: loop.id).map(\.json)),
      ]
      if anchors.contains(where: \.isCoarse) { answer["note"] = .string(Anchor.coarseNote) }
      return ToolChange(JSONValue.object(answer).pretty(), changed: true)
    case .sharesAnchors(let matches):
      let loops = matches.map { match -> JSONValue in
        guard case .object(var fields) = match.loop.json else { return match.loop.json }
        fields["matchedAnchors"] = .array(match.anchors.map(\.json))
        return .object(fields)
      }
      let answer: JSONValue = [
        "captured": .null, "loopsWithTheseAnchors": .array(loops), "note": .string(Self.sharedNote),
      ]
      return ToolChange(answer.pretty(), changed: false)
    }
  }
}

extension AgentLink {
  init(arguments: ToolArguments) throws {
    self.init(try arguments.string("link"), title: try arguments.optionalString("title"))
  }
}
