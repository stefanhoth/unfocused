public import Foundation

/// Anything the user started or committed to that isn't closed yet (see GLOSSARY.md).
public struct Loop: Identifiable, Hashable, Sendable {
  public let id: UUID
  public var title: String
  public var state: LoopState
  public let capturedAt: Date
  /// How to get back into this Loop, written when the user last left it.
  public var whereILeftOff: String?
  /// The Agent that Captured this Loop, by the name it gave itself; `nil` when the user did.
  public let capturedByAgent: String?

  public init(
    id: UUID,
    title: String,
    state: LoopState,
    capturedAt: Date,
    whereILeftOff: String? = nil,
    capturedByAgent: String? = nil
  ) {
    self.id = id
    self.title = title
    self.state = state
    self.capturedAt = capturedAt
    self.whereILeftOff = whereILeftOff
    self.capturedByAgent = capturedByAgent
  }
}

/// One stretch of time during which a Loop was the Focused Loop.
public struct FocusSession: Hashable, Sendable {
  public let loopID: UUID
  public let start: Date
  /// `nil` while the Focus is still going on.
  public let end: Date?

  public init(loopID: UUID, start: Date, end: Date?) {
    self.loopID = loopID
    self.start = start
    self.end = end
  }

  /// Length of a finished Focus; zero while it's still going on.
  public var duration: TimeInterval { (end ?? start).timeIntervalSince(start) }
}

public enum LoopState: String, Sendable, CaseIterable {
  case open
  case closed
  /// Stored as "dropped", the term's earlier name, so existing data stays valid.
  case letGo = "dropped"
}

public enum CoreError: Error, Equatable {
  case emptyTitle
  case loopNotFound
  /// The Loop must be Open for this, e.g. to be Focused.
  case loopNotOpen
  /// The Loop's current state doesn't allow this change (e.g. reopening an Open Loop).
  case invalidStateChange
  case personNotFound
  /// A Person with a very similar name exists; add anyway with `evenIfSimilar`.
  case similarPersonExists(Person)
}

/// Something that happened to a Loop, as shown in its history.
public enum LoopChange: String, Sendable, CaseIterable {
  case captured
  case closed
  /// Stored as "dropped", the term's earlier name, so existing history stays valid.
  case letGo = "dropped"
  case reopened
  /// An Anchor was added to an existing Loop. Anchors given at Capture are part of `captured`.
  case anchorAdded
}

/// Who made a change to a Loop (ADR 0008).
public enum ChangeOrigin: Hashable, Sendable {
  case user
  /// An Agent, by the name it gave itself.
  case agent(String)

  /// The Agent's name, or `nil` when the user made the change.
  public var agentName: String? {
    if case .agent(let name) = self { return name }
    return nil
  }
}

public struct LoopEvent: Hashable, Sendable {
  public let change: LoopChange
  public let at: Date
  public let origin: ChangeOrigin

  public init(change: LoopChange, at: Date, origin: ChangeOrigin = .user) {
    self.change = change
    self.at = at
    self.origin = origin
  }
}
