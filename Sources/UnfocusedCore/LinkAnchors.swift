import Foundation

/// Why a link can't become an Anchor.
public enum AnchorLinkError: Error, Equatable {
  /// It isn't a link that can be opened.
  case invalid
  /// Links with this scheme are refused, e.g. `file` or `javascript`.
  case schemeNotAllowed(String)
  /// The scheme is allowed, but not what the link asks the app to do, e.g. `obsidian://new`.
  case actionNotAllowed(String)
}

/// Where opening an Anchor leads.
public enum AnchorDestination: Hashable, Sendable {
  /// A website, by host.
  case host(String)
  /// An app, by bundle identifier.
  case app(String)
}

extension Anchor {
  /// The host or app a click on this Anchor leads to, taken from what is opened and not from the
  /// title, so a misleading title can't hide it.
  public var destination: AnchorDestination {
    if let components = URLComponents(string: link), let scheme = components.scheme?.lowercased(),
      ["http", "https"].contains(scheme), let host = components.host?.lowercased(), !host.isEmpty
    {
      return .host(host)
    }
    return .app(source.bundleID)
  }

  static let maxLinkLength = 4096
  static let maxAgentTitleLength = 200

  /// An Anchor from a link an Agent sent (ADR 0008). A hard rule, not a judgement: only web pages
  /// and the app links listed here are accepted. An app link must also only *open* something:
  /// `obsidian://new` or a plugin's own action could change the user's notes with one click.
  ///
  /// The same spot gets the same identifier as an Anchor made any other way, where both name it.
  public static func link(_ text: String, title: String? = nil) throws(AnchorLinkError) -> Anchor {
    let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard
      !text.isEmpty, text.count <= maxLinkLength,
      !text.unicodeScalars.contains(where: { $0.properties.generalCategory == .control }),
      let components = URLComponents(string: text), let scheme = components.scheme?.lowercased()
    else { throw .invalid }
    let cleaned = AgentText.clean(title ?? "", maxLength: maxAgentTitleLength)
    let link = Link(text: text, components: components, title: cleaned.isEmpty ? nil : cleaned)

    // The allowlist. This is the only place it grows.
    switch scheme {
    case "http", "https": return try webLink(link)
    case "obsidian": return try obsidianLink(link)
    case "slack": return try slackAppLink(link)
    case "notion": return try notionLink(link)
    case "todoist": return try todoistLink(link)
    case "message": return try mailLink(link)
    default: throw .schemeNotAllowed(scheme)
    }
  }

  // MARK: Schemes

  private struct Link {
    let text: String
    let components: URLComponents
    let title: String?

    /// What the link asks the app to do: `obsidian://open?…` → "open".
    var action: String { components.host?.lowercased() ?? "" }
    var refused: AnchorLinkError {
      .actionNotAllowed("\(components.scheme?.lowercased() ?? "")://\(action)")
    }

    func query(_ name: String) -> String? {
      components.queryItems?.first { $0.name.lowercased() == name }?.value.flatMap { $0.isEmpty ? nil : $0 }
    }
  }

  private static func webLink(_ link: Link) throws(AnchorLinkError) -> Anchor {
    if let slack = slackLink(link.text, title: link.title) { return slack }
    if let notion = copiedLink(link.text, for: Source.notionBundleID, title: link.title) { return notion }
    if let todoist = copiedLink(link.text, for: Source.todoistBundleID, title: link.title) { return todoist }
    guard let page = webPage(url: link.text, title: link.title ?? "", source: .web) else { throw .invalid }
    return page
  }

  /// `obsidian://open?vault=…&file=…` or `obsidian://vault/<vault>/<note>`. The identifier matches
  /// Activity, which only knows the vault and the note's name, not its folder (ADR 0009).
  private static func obsidianLink(_ link: Link) throws(AnchorLinkError) -> Anchor {
    let vault: String?
    let file: String?
    switch link.action {
    case "open":
      vault = link.query("vault")
      file = link.query("file")
      if file == nil, let path = link.query("path") {
        return app(Source.obsidianBundleID, "obsidian-path:\(path)", link, title: noteName(path))
      }
    case "vault":
      let parts = link.components.path.split(separator: "/", maxSplits: 1).map(String.init)
      vault = parts.first
      file = parts.dropFirst().first
    default: throw link.refused
    }
    guard let vault, let file else { return appOnly(Source.obsidianBundleID, link, name: vault ?? "Obsidian") }
    let note = noteName(file)
    return app(Source.obsidianBundleID, "obsidian:\(vault)/\(note)", link, title: note)
  }

  /// "Projects/Weekly plan.md#Monday" → "Weekly plan".
  private static func noteName(_ file: String) -> String {
    let path = file.split(separator: "#", maxSplits: 1).first.map(String.init) ?? file
    let name = path.split(separator: "/").last.map(String.init) ?? path
    return name.lowercased().hasSuffix(".md") ? String(name.dropLast(3)) : name
  }

  /// `slack://channel?team=…&id=…`, optionally with a message. The same spot as a copied message
  /// link: Slack's channel IDs identify the conversation on their own.
  private static func slackAppLink(_ link: Link) throws(AnchorLinkError) -> Anchor {
    guard ["channel", "user", "file", "open"].contains(link.action) else { throw link.refused }
    guard link.action != "open", let id = link.query("id") else {
      return appOnly(Source.slackBundleID, link, name: "Slack")
    }
    let message = (link.query("thread_ts") ?? link.query("message")).flatMap(slackTimestamp)
    return app(
      Source.slackBundleID,
      slackIdentifier(conversation: id, thread: message),
      link,
      title: message == nil ? "Slack conversation" : "Slack thread"
    )
  }

  /// `notion://www.notion.so/…`: the same page as its web link, opened in the app.
  private static func notionLink(_ link: Link) throws(AnchorLinkError) -> Anchor {
    guard !link.action.isEmpty else { return appOnly(Source.notionBundleID, link, name: "Notion") }
    var web = link.components
    web.scheme = "https"
    guard let url = web.string, let page = copiedLink(url, for: Source.notionBundleID) else { throw link.refused }
    if page.isCoarse { return appOnly(Source.notionBundleID, link, name: "Notion") }
    return app(Source.notionBundleID, page.identifier, link, title: "Notion page")
  }

  private static func todoistLink(_ link: Link) throws(AnchorLinkError) -> Anchor {
    guard ["task", "project", "section", "label", "filter"].contains(link.action) else { throw link.refused }
    guard let id = link.query("id") else { return appOnly(Source.todoistBundleID, link, name: "Todoist") }
    return app(Source.todoistBundleID, "todoist:\(link.action)/\(id)", link, title: "Todoist \(link.action)")
  }

  /// `message://%3C<Message-ID>%3E`, as Mail makes it.
  private static func mailLink(_ link: Link) throws(AnchorLinkError) -> Anchor {
    let rest = link.text.dropFirst("message:".count).drop { $0 == "/" }
    guard
      let id = String(rest).removingPercentEncoding,
      let message = mailMessage(messageID: id, subject: link.title ?? "")
    else { throw .invalid }
    return message
  }

  // MARK: Building

  private static func app(_ bundleID: String, _ identifier: String, _ link: Link, title: String) -> Anchor {
    Anchor(source: .app(bundleID), identifier: identifier, link: link.text, title: link.title ?? title)
  }

  /// A link that names no spot inside the app: a Coarse Anchor.
  private static func appOnly(_ bundleID: String, _ link: Link, name: String) -> Anchor {
    app(bundleID, appWindow(bundleID: bundleID, appName: name, windowTitle: nil).identifier, link, title: name)
  }
}
