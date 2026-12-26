import Foundation

extension Source {
  static let mailBundleID = "com.apple.mail"
  static let slackBundleID = "com.tinyspeck.slackmacgap"
}

extension Anchor {
  // MARK: Mail

  /// The exact Mail message, by its Message-ID header. Reopens with a `message:` link.
  /// `messageID` may come with or without angle brackets.
  public static func mailMessage(messageID: String, subject: String) -> Anchor? {
    var id = messageID.trimmingCharacters(in: .whitespacesAndNewlines)
    if id.hasPrefix("<"), id.hasSuffix(">") { id = String(id.dropFirst().dropLast()) }
    guard !id.isEmpty, !id.contains(where: \.isWhitespace) else { return nil }
    let encoded =
      id.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "@.-_"))) ?? id
    let cleanSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
    return Anchor(
      source: .app(Source.mailBundleID),
      identifier: "mail:\(id)",
      link: "message://%3C\(encoded)%3E",
      title: cleanSubject.isEmpty ? "Mail message" : cleanSubject
    )
  }

  // MARK: Slack

  /// The exact Slack conversation or thread, from a message link copied in Slack, e.g.
  /// `https://acme.slack.com/archives/C024BE91L/p1700000000123456?thread_ts=1699999999.000100&cid=C024BE91L`.
  /// A reply and its thread's first message are the same Anchor: the thread. The identifier leaves
  /// out the workspace: a `slack://` link names it by ID and a copied link by name, and the
  /// conversation's ID is enough.
  public static func slackLink(_ text: String, title: String? = nil) -> Anchor? {
    guard
      let components = URLComponents(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
      components.scheme == "https",
      let host = components.host?.lowercased(), host.hasSuffix(".slack.com")
    else { return nil }
    let parts = components.path.split(separator: "/").map(String.init)
    guard parts.count >= 2, parts[0] == "archives" else { return nil }
    let workspace = String(host.dropLast(".slack.com".count))
    let channel = parts[1]
    let threadTS =
      components.queryItems?.first { $0.name == "thread_ts" }?.value
      ?? parts.dropFirst(2).first.flatMap(Self.slackTimestamp)
    let identifier = slackIdentifier(conversation: channel, thread: threadTS)
    let defaultTitle = threadTS == nil ? "Slack conversation in \(workspace)" : "Slack thread in \(workspace)"
    return Anchor(source: .app(Source.slackBundleID), identifier: identifier, link: text, title: title ?? defaultTitle)
  }

  /// Slack's window title, when no message link is at hand: the conversation, not the thread.
  /// Handles "general (Channel) - Acme - Slack", "Ada Lovelace (DM) - Acme - Slack" and
  /// "Slack | general | Acme".
  public static func slackWindow(title windowTitle: String) -> Anchor? {
    var title = windowTitle.trimmingCharacters(in: .whitespaces)
    var parts: [String]
    if title.hasPrefix("Slack | ") {
      title.removeFirst("Slack | ".count)
      parts = title.components(separatedBy: " | ")
    } else if title.hasSuffix(" - Slack") {
      title.removeLast(" - Slack".count)
      parts = title.components(separatedBy: " - ")
    } else {
      return nil
    }
    parts = parts.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    // Unread counters ("3 new items", "1 new item") aren't part of the conversation or workspace.
    parts.removeAll { $0.range(of: #"^\d+ new items?$"#, options: .regularExpression) != nil }
    if let first = parts.first, first.hasPrefix("* ") { parts[0] = String(first.dropFirst(2)) }
    guard parts.count >= 2, let workspace = parts.last else { return nil }
    // Some titles lead with a section ("Thread", "Huddle"); the conversation is the part with a kind.
    let conversationPart =
      parts.dropLast().first { $0.hasSuffix(")") || $0.hasPrefix("#") } ?? parts[parts.count - 2]
    var conversation = conversationPart
    for suffix in [" (Channel)", " (Private Channel)", " (DM)", " (Group DM)"] where conversation.hasSuffix(suffix) {
      conversation.removeLast(suffix.count)
    }
    if conversation.hasPrefix("#") { conversation.removeFirst() }
    guard !conversation.isEmpty else { return nil }
    return Anchor(
      source: .app(Source.slackBundleID),
      identifier: "slack-window:\(workspace.lowercased())/\(conversation.lowercased())",
      link: Source.slackBundleID,
      title: "Slack: \(conversation) · \(workspace)"
    )
  }

  static func slackIdentifier(conversation: String, thread: String?) -> String {
    "slack:\(conversation.uppercased())" + (thread.map { "/\($0)" } ?? "")
  }

  /// "p1700000000123456" or "1700000000.123456" → "1700000000.123456".
  static func slackTimestamp(_ part: String) -> String? {
    let digits = part.filter { $0 != "." }.drop { $0 == "p" }
    guard digits.count > 6, digits.allSatisfy(\.isNumber) else { return nil }
    return "\(digits.dropLast(6)).\(digits.suffix(6))"
  }
}
