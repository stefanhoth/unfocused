import UnfocusedCore

/// Shared encoding of Core's answers for tool results.
extension Loop {
  var json: JSONValue {
    [
      "id": .string(id.uuidString),
      "title": .string(title),
      "state": .string(stateName),
      "capturedAt": .string(ISO8601.string(capturedAt)),
      "whereILeftOff": whereILeftOff.map { .string($0) } ?? .null,
      "capturedBy": .string(capturedByAgent ?? "user"),
    ]
  }
}

extension Anchor {
  var json: JSONValue {
    var fields: [String: JSONValue] = [
      "source": .string(source.stored),
      "title": .string(title),
      "link": .string(link),
    ]
    // Said only when it is, with what it means, because the Agent can send a better link (ADR 0009).
    if isCoarse { fields["coarse"] = true }
    return .object(fields)
  }

  static let coarseNote =
    "Anchors marked coarse only reopen the app or website. They don't count as a spot where the work lives. If you have a link to the exact page, note or conversation, add that with add_anchor."
}

extension Involvement {
  var json: JSONValue { ["name": .string(person.name), "direction": .string(direction.rawValue)] }
}

extension LoopChange {
  /// The change in the snake_case the tools speak.
  var name: String {
    switch self {
    case .captured: "captured"
    case .closed: "closed"
    case .letGo: "let_go"
    case .reopened: "reopened"
    case .anchorAdded: "anchor_added"
    }
  }
}

extension Loop {
  fileprivate var stateName: String {
    switch state {
    case .open: "open"
    case .closed: "closed"
    case .letGo: "let_go"
    }
  }
}
