public import Foundation
import GRDB

/// Which Agent is asking, and which of its sessions: everything Captured under one `batch` was
/// Captured in one go and can be let go together (ADR 0008).
public struct AgentIdentity: Hashable, Sendable {
  public let name: String
  public let batch: UUID

  /// `name` is what the Agent calls itself, so it's cleaned and cut like in the call log.
  public init(name: String?, batch: UUID) {
    self.name = AgentCall.clean(name)
    self.batch = batch
  }
}

/// A link an Agent wants as an Anchor. Core decides whether it may become one.
public struct AgentLink: Hashable, Sendable {
  public let link: String
  public let title: String?

  public init(_ link: String, title: String? = nil) {
    self.link = link
    self.title = title
  }
}

/// A Loop an Agent already finds at one of the Anchors it sent, in any state.
public struct SharedAnchorMatch: Hashable, Sendable {
  public let loop: Loop
  /// The Loop's own Anchors that matched.
  public let anchors: [Anchor]
}

public enum AgentCaptureOutcome: Hashable, Sendable {
  case captured(Loop)
  /// Nothing was Captured: these Loops share an Anchor, Open ones first. Whether it's the same work
  /// is the user's decision.
  case sharesAnchors([SharedAnchorMatch])
}

/// What an Agent's Anchor became.
public struct AgentAnchorResult: Hashable, Sendable {
  public let anchor: Anchor
  /// `false` when the Loop already had an Anchor at that spot, so nothing changed.
  public let added: Bool
}

/// Why Core refused an Agent's change. Nothing was written.
public enum AgentChangeError: Error, Equatable {
  case accessOff(AgentAccessDecision)
  case link(String, AnchorLinkError)
  case tooManyAnchors(limit: Int)
  case tooManyPeople(limit: Int)
  /// Agents Captured as many Loops in the last hour as the user allows.
  case captureLimitReached(limit: Int)
}

/// Loops one Agent Captured in one go.
public struct AgentBatch: Hashable, Sendable {
  public let agent: String
  /// In any state, oldest first.
  public let loops: [Loop]

  public var openLoops: [Loop] { loops.filter { $0.state == .open } }
}

extension Core {
  /// Longer titles from an Agent are cut.
  static let maxAgentTitleLength = Anchor.maxAgentTitleLength
  static let maxAgentPersonNameLength = 80
  /// One call can't get around the Capture limit by filling a single Loop.
  static let maxAgentAnchors = 20
  static let maxAgentPeople = 20
  private static let captureWindow: TimeInterval = 3600
  private static let defaultCaptureLimit = 20

  private enum LimitSetting {
    static let limit = "agentCaptureLimit"
    /// The newest history entry at the last reset; only later Captures count.
    static let resetEvent = "agentCaptureResetEvent"
  }

  // MARK: Agent commands

  /// Captures a Loop for an Agent, on the user's request (ADR 0008). Title, `@` mentions and People
  /// follow the rules of ``capture(title:anchor:directions:)``. When an exact Anchor already belongs
  /// to a Loop, nothing is Captured unless `evenIfAnchored` is set. All or nothing.
  public func capture(
    title: String,
    links: [AgentLink] = [],
    people: [String: Direction] = [:],
    evenIfAnchored: Bool = false,
    as agent: AgentIdentity
  ) throws -> AgentCaptureOutcome {
    let now = time.now
    return try database.agentWrite { db in
      try Self.requireCaptureAccess(db)

      let known = try PersonRecord.fetchAll(db).map(\.name)
      let parsed = Mentions.parse(AgentText.clean(title, maxLength: Self.maxAgentTitleLength), knownNames: known)
      let trimmed = parsed.title.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !trimmed.isEmpty else { throw CoreError.emptyTitle }
      let directions = Dictionary(
        people.map { (AgentText.clean($0.key, maxLength: Self.maxAgentPersonNameLength), $0.value) }
      ) { first, _ in first }
      .filter { !$0.key.isEmpty }
      let names = parsed.names + directions.keys.sorted()
      guard names.count <= Self.maxAgentPeople else { throw AgentChangeError.tooManyPeople(limit: Self.maxAgentPeople) }
      guard links.count <= Self.maxAgentAnchors else {
        throw AgentChangeError.tooManyAnchors(limit: Self.maxAgentAnchors)
      }
      var anchors: [Anchor] = []
      for link in links {
        let anchor = try Self.anchor(from: link)
        if !anchors.contains(where: { $0.identifier == anchor.identifier }) { anchors.append(anchor) }
      }

      if !evenIfAnchored {
        let shared = try Self.loops(sharing: anchors, db)
        guard shared.isEmpty else { return .sharesAnchors(shared) }
      }

      let limit = try Self.captureLimit(db)
      guard try Self.recentAgentCaptures(at: now, db) < limit else {
        throw AgentChangeError.captureLimitReached(limit: limit)
      }

      let loop = Loop(id: UUID(), title: trimmed, state: .open, capturedAt: now, capturedByAgent: agent.name)
      try LoopRecord(loop, agentBatch: agent.batch).insert(db)
      try Self.involve(names, in: loop.id, directions: directions, db)
      var event = LoopEventRecord(loopID: loop.id, change: .captured, at: now, origin: .agent(agent.name))
      try event.insert(db)
      for anchor in anchors {
        var record = AnchorRecord(loopID: loop.id, anchor: anchor, addedAt: now)
        try record.insert(db)
      }
      return .captured(loop)
    }
  }

  /// Adds an Anchor to an Open Loop for an Agent. Bookkeeping, not Engagement: the Loop still
  /// becomes a Loose End if the user doesn't work on it (ADR 0008).
  public func addAnchor(_ link: AgentLink, to loopID: UUID, as agent: AgentIdentity) throws -> AgentAnchorResult {
    let now = time.now
    return try database.agentWrite { db in
      try Self.requireCaptureAccess(db)
      let anchor = try Self.anchor(from: link)
      guard let loop = try LoopRecord.fetchOne(db, key: loopID.uuidString) else { throw CoreError.loopNotFound }
      guard loop.state == LoopState.open.rawValue else { throw CoreError.loopNotOpen }
      let added = try Self.addAnchor(anchor, to: loopID, by: .agent(agent.name), at: now, db)
      return AgentAnchorResult(anchor: anchor, added: added)
    }
  }

  // MARK: Capture limit

  /// How many Loops all Agents together can Capture within an hour. Defaults to 20.
  public func agentCaptureLimit() throws -> Int {
    try database.writer.read { db in try Self.captureLimit(db) }
  }

  public func setAgentCaptureLimit(_ limit: Int) throws {
    try database.setSetting(LimitSetting.limit, to: String(max(1, limit)))
  }

  /// Loops Agents Captured in the last hour, since the last reset.
  public func recentAgentCaptures() throws -> Int {
    let now = time.now
    return try database.writer.read { db in try Self.recentAgentCaptures(at: now, db) }
  }

  /// Lets Agents Capture again at once. Loops and their history stay.
  public func resetAgentCaptureLimit() throws {
    try database.writer.write { db in
      try db.execute(
        sql: """
          INSERT INTO setting (key, value) SELECT ?, CAST(COALESCE(MAX(id), 0) AS TEXT) FROM loopEvent WHERE true
          ON CONFLICT(key) DO UPDATE SET value = excluded.value
          """,
        arguments: [LimitSetting.resetEvent]
      )
    }
  }

  // MARK: Batches

  /// Everything the same Agent Captured in one go with this Loop, itself included; `nil` for a Loop
  /// the user Captured.
  public func agentBatch(of loopID: UUID) throws -> AgentBatch? {
    try database.writer.read { db in try Self.agentBatch(of: loopID, db) }
  }

  /// Lets go of every Open Loop in this Loop's batch, and returns their ids so exactly those can be
  /// Reopened. Loops the user already Closed or let go stay as they are.
  @discardableResult
  public func letGoOfAgentBatch(of loopID: UUID) throws -> [UUID] {
    let now = time.now
    return try database.writer.write { db in
      let open = try Self.agentBatch(of: loopID, db)?.openLoops.map(\.id) ?? []
      for id in open { try Self.change(id, from: [.open], to: .letGo, recording: .letGo, at: now, db) }
      return open
    }
  }

  // MARK: Helpers

  private static func requireCaptureAccess(_ db: Database) throws {
    let decision = try agentAccessDecision(for: .capture, db)
    guard decision == .allowed else { throw AgentChangeError.accessOff(decision) }
  }

  private static func anchor(from link: AgentLink) throws -> Anchor {
    do {
      return try Anchor.link(link.link, title: link.title)
    } catch {
      throw AgentChangeError.link(link.link, error)
    }
  }

  /// Loops in any state that have one of the exact `anchors`, ranked like ``loop(anchoredAt:)``.
  /// Coarse Anchors never match (ADR 0009).
  private static func loops(sharing anchors: [Anchor], _ db: Database) throws -> [SharedAnchorMatch] {
    let identifiers = anchors.filter { !$0.isCoarse }.map(\.identifier)
    let matches = try AnchorRecord.filter(identifiers.contains(Column("identifier"))).order(Column("id")).fetchAll(db)
    let byLoop = Dictionary(grouping: matches, by: \.loopId)
    return try LoopRecord.filter(keys: Array(byLoop.keys)).fetchAll(db)
      .sorted { lhs, rhs in
        let lhsOpen = lhs.state == LoopState.open.rawValue
        let rhsOpen = rhs.state == LoopState.open.rawValue
        return lhsOpen != rhsOpen ? lhsOpen : lhs.stateChangedAt > rhs.stateChangedAt
      }
      .map { SharedAnchorMatch(loop: $0.loop, anchors: (byLoop[$0.id] ?? []).map(\.anchor)) }
  }

  private static func captureLimit(_ db: Database) throws -> Int {
    try UnfocusedDatabase.setting(LimitSetting.limit, db).flatMap(Int.init) ?? defaultCaptureLimit
  }

  private static func recentAgentCaptures(at now: Date, _ db: Database) throws -> Int {
    let resetEvent = try UnfocusedDatabase.setting(LimitSetting.resetEvent, db).flatMap(Int64.init) ?? 0
    return
      try LoopEventRecord
      .filter(Column("agent") != nil && Column("change") == LoopChange.captured.rawValue)
      .filter(Column("at") > now.timeIntervalSince1970 - captureWindow && Column("id") > resetEvent)
      .fetchCount(db)
  }

  private static func agentBatch(of loopID: UUID, _ db: Database) throws -> AgentBatch? {
    guard
      let record = try LoopRecord.fetchOne(db, key: loopID.uuidString),
      let agent = record.agent, let batch = record.agentBatch
    else { return nil }
    let loops =
      try LoopRecord
      .filter(Column("agent") == agent && Column("agentBatch") == batch)
      .order(Column("capturedAt"), Column("rowid"))
      .fetchAll(db)
      .map(\.loop)
    return AgentBatch(agent: agent, loops: loops)
  }
}
