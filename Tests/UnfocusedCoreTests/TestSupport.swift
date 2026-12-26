import Foundation
import Synchronization
import Testing
import UnfocusedCore

/// A clock the test controls. Starts at a fixed date and only moves when told to.
final class TestTime: TimeSource, Sendable {
  private let current: Mutex<Date>

  init(_ start: Date = Date(timeIntervalSince1970: 1_800_000_000)) {
    current = Mutex(start)
  }

  var now: Date { current.withLock { $0 } }

  func advance(by interval: TimeInterval) {
    current.withLock { $0 = $0.addingTimeInterval(interval) }
  }
}

extension TimeInterval {
  static func minutes(_ value: Double) -> TimeInterval { value * 60 }
  static func hours(_ value: Double) -> TimeInterval { value * 3600 }
  static func days(_ value: Double) -> TimeInterval { value * 86_400 }
}

/// A Gregorian calendar in UTC, so day boundaries don't depend on where tests run.
let utcCalendar: Calendar = {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
  return calendar
}()

/// A fresh Core on an in-memory database with a controllable clock and a UTC calendar.
/// The clock starts at 08:00 UTC.
func makeCore(time: TestTime = TestTime()) throws -> (Core, TestTime) {
  (try Core(database: .inMemory(), time: time, calendar: utcCalendar), time)
}

/// A temporary folder with a database path inside it, removed afterwards.
struct Scratch {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  var url: URL { folder.appendingPathComponent("data").appendingPathComponent("unfocused.sqlite") }
  func cleanUp() { try? FileManager.default.removeItem(at: folder) }

  func exists(_ suffix: String = "") -> Bool {
    FileManager.default.fileExists(atPath: url.path + suffix)
  }

  /// Runs SQL against the file with the system `sqlite3`, like a different build would.
  func sql(_ statement: String) throws {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/sqlite3")
    process.arguments = [url.path, statement]
    try process.run()
    process.waitUntilExit()
    #expect(process.terminationStatus == 0)
  }

  /// Takes the file back to the schema of the last build before Agents could Capture (v9).
  func rewindToBeforeAgentCapture() throws {
    try sql(
      """
      ALTER TABLE loopEvent DROP COLUMN agent;
      ALTER TABLE loop DROP COLUMN agent;
      ALTER TABLE loop DROP COLUMN agentBatch;
      DELETE FROM grdb_migrations WHERE identifier NOT IN (
        'v1-settings', 'v2-loops', 'v3-focus', 'v4-lifecycle', 'v5-anchors', 'v6-people', 'v7-activity',
        'v8-engagement', 'v9-judgements'
      );
      """
    )
  }
}
