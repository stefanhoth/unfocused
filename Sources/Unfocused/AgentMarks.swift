import SwiftUI
import UnfocusedCore

/// "via Claude": the Agent that Captured this Loop, as it names itself. Nothing for the user's own.
struct ViaMark: View {
  let loop: Loop

  var body: some View {
    if let agent = loop.capturedByAgent {
      Text("via \(agent)")
        .font(.caption)
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .help("Captured by \(agent) through Agent access")
    }
  }
}

/// What an Agent did to a Loop, in its summary: that it Captured it, and the last Anchor it added.
struct AgentNote: View {
  let model: AppModel
  let loop: Loop

  var body: some View {
    ViaMark(loop: loop)
    if let added = model.history(for: loop).last(where: { $0.change == .anchorAdded && $0.origin != .user }),
      let agent = added.origin.agentName
    {
      Text("\(agent) added an Anchor \(Style.relative(added.at))")
        .font(.caption)
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }
  }
}

/// Where a click on an Anchor leads: the website or app that opens, whatever the title says.
struct AnchorDestinationLabel: View {
  let anchor: UnfocusedCore.Anchor

  var body: some View {
    Text(anchor.destination.label)
      .font(.caption)
      .foregroundStyle(.secondary)
      .lineLimit(1)
      .truncationMode(.head)
      .layoutPriority(1)
  }
}

extension AnchorDestination {
  @MainActor var label: String {
    switch self {
    case .host(let host): host
    case .app(let bundleID): Source.app(bundleID).displayName
    }
  }
}

/// Lets go of everything an Agent Captured in one go, offered on each of those Loops. The button
/// says how many Loops it changes; the confirmation offers Undo.
struct LetGoOfBatchButton: View {
  let model: AppModel
  let loop: Loop
  let letGo: (AgentBatch) -> Void

  var body: some View {
    if let batch = model.agentBatch(of: loop), batch.openLoops.contains(where: { $0.id != loop.id }) {
      let count = batch.openLoops.count
      Button("Let go of \(count) Loop\(count == 1 ? "" : "s") via \(batch.agent)") { letGo(batch) }
        .lineLimit(1)
        .help("Lets go of every Open Loop \(batch.agent) Captured in the same go")
    }
  }
}

extension LoopEvent {
  /// "Captured", or "Captured by Claude" for what an Agent did. With `namesUser`, the user's own
  /// changes say so too, for a history that mixes both.
  func label(namesUser: Bool) -> String {
    switch origin {
    case .agent(let name): "\(change.label) by \(name)"
    case .user: namesUser ? "\(change.label) by you" : change.label
    }
  }
}
