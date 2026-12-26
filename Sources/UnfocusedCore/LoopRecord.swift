import Foundation
import GRDB

/// Database row for a Loop. Dates are stored as seconds since 1970 for full precision.
struct LoopRecord: Codable, FetchableRecord, PersistableRecord {
  static let databaseTableName = "loop"

  var id: String
  var title: String
  var state: String
  var capturedAt: Double
  var whereILeftOff: String?
  var stateChangedAt: Double
  /// When the user last changed the Loop's details (Where I left off, Anchors, People).
  var editedAt: Double?
  /// The Agent that Captured the Loop, and the batch it belongs to; `nil` for the user's own.
  var agent: String?
  var agentBatch: String?

  init(_ loop: Loop, agentBatch: UUID? = nil) {
    id = loop.id.uuidString
    title = loop.title
    state = loop.state.rawValue
    capturedAt = loop.capturedAt.timeIntervalSince1970
    whereILeftOff = loop.whereILeftOff
    stateChangedAt = loop.capturedAt.timeIntervalSince1970
    agent = loop.capturedByAgent
    self.agentBatch = agentBatch?.uuidString
  }

  var loop: Loop {
    Loop(
      id: UUID(uuidString: id) ?? UUID(),
      title: title,
      state: LoopState(rawValue: state) ?? .open,
      capturedAt: Date(timeIntervalSince1970: capturedAt),
      whereILeftOff: whereILeftOff,
      capturedByAgent: agent
    )
  }
}

/// Database row for a Focus. An open Focus has no `end`.
struct FocusSessionRecord: Codable, FetchableRecord, MutablePersistableRecord {
  static let databaseTableName = "focusSession"

  var id: Int64?
  var loopId: String
  var start: Double
  var end: Double?

  mutating func didInsert(_ inserted: InsertionSuccess) {
    id = inserted.rowID
  }

  var session: FocusSession {
    FocusSession(
      loopID: UUID(uuidString: loopId) ?? UUID(),
      start: Date(timeIntervalSince1970: start),
      end: end.map(Date.init(timeIntervalSince1970:))
    )
  }
}

/// Database row for one entry in a Loop's history.
struct LoopEventRecord: Codable, FetchableRecord, MutablePersistableRecord {
  static let databaseTableName = "loopEvent"

  var id: Int64?
  var loopId: String
  var change: String
  var at: Double
  /// The Agent that made the change; `nil` when the user did.
  var agent: String?

  init(loopID: UUID, change: LoopChange, at: Date, origin: ChangeOrigin = .user) {
    self.loopId = loopID.uuidString
    self.change = change.rawValue
    self.at = at.timeIntervalSince1970
    self.agent = origin.agentName
  }

  mutating func didInsert(_ inserted: InsertionSuccess) {
    id = inserted.rowID
  }

  var event: LoopEvent {
    LoopEvent(
      change: LoopChange(rawValue: change) ?? .captured,
      at: Date(timeIntervalSince1970: at),
      origin: agent.map(ChangeOrigin.agent) ?? .user
    )
  }
}

/// Database row for an Anchor of a Loop.
struct AnchorRecord: Codable, FetchableRecord, MutablePersistableRecord {
  static let databaseTableName = "anchor"

  var id: Int64?
  var loopId: String
  var source: String
  var identifier: String
  var link: String
  var title: String
  var addedAt: Double

  init(loopID: UUID, anchor: Anchor, addedAt: Date) {
    loopId = loopID.uuidString
    source = anchor.source.stored
    identifier = anchor.identifier
    link = anchor.link
    title = anchor.title
    self.addedAt = addedAt.timeIntervalSince1970
  }

  mutating func didInsert(_ inserted: InsertionSuccess) {
    id = inserted.rowID
  }

  var anchor: Anchor {
    Anchor(source: Source(stored: source), identifier: identifier, link: link, title: title)
  }
}
