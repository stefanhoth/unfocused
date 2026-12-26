public import Dispatch
import notify

/// Tells the running app that another process changed the database (ADR 0008): `unfocused-mcp`
/// posts it after each write and the app refreshes. SQLite observation doesn't cross processes.
///
/// A Darwin notification carries no data and no sender. A forged one only causes an extra refresh.
public enum ChangeSignal {
  /// The one name both sides use.
  public static let name = "com.stefanhoth.unfocused.changed"

  public static func post(name: String = ChangeSignal.name) {
    notify_post(name)
  }

  /// Calls `handler` on `queue` for each signal, until the returned observation is
  /// released. `nil` if the system refuses the registration.
  public static func observe(
    name: String = ChangeSignal.name,
    on queue: DispatchQueue = .main,
    handler: @escaping @Sendable () -> Void
  ) -> Observation? {
    var token: Int32 = 0
    guard notify_register_dispatch(name, &token, queue, { _ in handler() }) == NOTIFY_STATUS_OK else { return nil }
    return Observation(token: token)
  }

  public final class Observation: Sendable {
    private let token: Int32

    fileprivate init(token: Int32) {
      self.token = token
    }

    deinit { notify_cancel(token) }
  }
}
