import GRDB

/// What an Agent may do (ADR 0007, ADR 0008). Each scope is its own switch in Settings.
public enum AgentAccessScope: Sendable, CaseIterable {
  case loops
  case activity
  /// Capturing Loops and adding Anchors.
  case capture
}

/// The answer to "may this call go ahead?", checked on every call.
public enum AgentAccessDecision: Sendable, Equatable {
  case allowed
  /// Agent access for Loops is off. Also the answer for the other scopes while Loops is off.
  case loopsOff
  /// Loops is on but Activity is off.
  case activityOff
  /// Loops is on but Agent can Capture Loops is off.
  case captureOff
}

extension Core {
  private static func agentAccessKey(_ scope: AgentAccessScope) -> String {
    switch scope {
    case .loops: "agentAccessLoops"
    case .activity: "agentAccessActivity"
    case .capture: "agentAccessCapture"
    }
  }

  /// The user's own choice for one switch, off by default. Ignores the dependency between switches.
  public func isAgentAccessAllowed(_ scope: AgentAccessScope) throws -> Bool {
    try database.setting(Self.agentAccessKey(scope)) == "1"
  }

  public func setAgentAccess(_ scope: AgentAccessScope, allowed: Bool) throws {
    try database.setSetting(Self.agentAccessKey(scope), to: allowed ? "1" : nil)
  }

  /// Whether a call that needs `scope` may be answered. Activity and Capture come in addition to Loops.
  public func agentAccessDecision(for scope: AgentAccessScope) throws -> AgentAccessDecision {
    try database.writer.read { db in try Self.agentAccessDecision(for: scope, db) }
  }

  static func agentAccessDecision(for scope: AgentAccessScope, _ db: Database) throws -> AgentAccessDecision {
    func isOn(_ scope: AgentAccessScope) throws -> Bool {
      try UnfocusedDatabase.setting(agentAccessKey(scope), db) == "1"
    }
    guard try isOn(.loops) else { return .loopsOff }
    switch scope {
    case .loops: return .allowed
    case .activity: return try isOn(.activity) ? .allowed : .activityOff
    case .capture: return try isOn(.capture) ? .allowed : .captureOff
    }
  }
}
