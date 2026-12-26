import Foundation
import Testing
import UnfocusedCore

/// Two processes write to one file (ADR 0008): the app through `open`, `unfocused-mcp` through
/// `openForAgentWriting`.
@Suite("UnfocusedDatabase.openForAgentWriting")
struct AgentWritingDatabaseTests {
  private let agent = AgentIdentity(name: "Claude", batch: UUID())

  /// The app's Core on a real file, with Agents allowed to Capture.
  private func openApp(_ scratch: Scratch) throws -> Core {
    let app = try Core(database: .open(at: scratch.url))
    try app.setAgentAccess(.loops, allowed: true)
    try app.setAgentAccess(.capture, allowed: true)
    return app
  }

  @Test("it never creates the file or its folder")
  func neverOpened() {
    let scratch = Scratch()
    defer { scratch.cleanUp() }
    #expect(throws: ReadOnlyDatabaseError.neverOpened) { try UnfocusedDatabase.openForAgentWriting(at: scratch.url) }
    #expect(!FileManager.default.fileExists(atPath: scratch.folder.path))
  }

  @Test("it refuses an empty, a half-migrated and a superseded database, and never migrates")
  func schema() throws {
    let empty = Scratch()
    defer { empty.cleanUp() }
    try FileManager.default.createDirectory(
      at: empty.url.deletingLastPathComponent(),
      withIntermediateDirectories: true
    )
    try Data().write(to: empty.url)
    #expect(throws: ReadOnlyDatabaseError.neverOpened) { try UnfocusedDatabase.openForAgentWriting(at: empty.url) }

    let scratch = Scratch()
    defer { scratch.cleanUp() }
    try openApp(scratch).database.close()
    try scratch.sql("DELETE FROM grdb_migrations WHERE identifier = 'v12-agent-captures'")
    for _ in 0..<2 {
      #expect(throws: ReadOnlyDatabaseError.notYetMigrated) {
        try UnfocusedDatabase.openForAgentWriting(at: scratch.url)
      }
    }
    try scratch.sql(
      "INSERT INTO grdb_migrations (identifier) VALUES ('v12-agent-captures'), ('v99-from-the-future')"
    )
    #expect(throws: ReadOnlyDatabaseError.superseded) { try UnfocusedDatabase.openForAgentWriting(at: scratch.url) }
  }

  @Test("a database migrated past it while it was open is refused at the next write")
  func supersededLater() throws {
    let scratch = Scratch()
    defer { scratch.cleanUp() }
    let app = try openApp(scratch)
    let binary = try Core(database: .openForAgentWriting(at: scratch.url))
    _ = try binary.capture(title: "First", as: agent)
    try scratch.sql("INSERT INTO grdb_migrations (identifier) VALUES ('v99-from-the-future')")

    #expect(throws: ReadOnlyDatabaseError.superseded) { _ = try binary.capture(title: "Second", as: agent) }
    #expect(try app.openLoops().map(\.title) == ["First"])
  }

  @Test("the app sees what it wrote, and it obeys the app's switch at the next write")
  func besideTheApp() throws {
    let scratch = Scratch()
    defer { scratch.cleanUp() }
    let app = try openApp(scratch)
    let binary = try Core(database: .openForAgentWriting(at: scratch.url))
    _ = try binary.capture(title: "From the Agent", as: agent)
    #expect(try app.openLoops().map(\.title) == ["From the Agent"])
    try app.setAgentAccess(.capture, allowed: false)
    #expect(throws: AgentChangeError.accessOff(.captureOff)) { _ = try binary.capture(title: "No", as: agent) }
  }

  @Test("it works while the app is closed, also without the -wal and -shm files")
  func appClosed() throws {
    let scratch = Scratch()
    defer { scratch.cleanUp() }
    try openApp(scratch).database.close()
    try scratch.sql("PRAGMA wal_checkpoint(TRUNCATE)")
    for suffix in ["-wal", "-shm"] where scratch.exists(suffix) {
      try FileManager.default.removeItem(atPath: scratch.url.path + suffix)
    }
    let binary = try Core(database: .openForAgentWriting(at: scratch.url))
    _ = try binary.capture(title: "From the Agent", as: agent)
    #expect(try binary.openLoops().count == 1)
  }

  @Test("writes from both sides at once wait for each other and all succeed")
  func concurrentWrites() async throws {
    let scratch = Scratch()
    defer { scratch.cleanUp() }
    let app = try openApp(scratch)
    try app.setAgentCaptureLimit(100)
    let binary = try Core(database: .openForAgentWriting(at: scratch.url))
    let agent = agent
    try await withThrowingTaskGroup(of: Void.self) { group in
      for index in 0..<40 {
        group.addTask { try app.capture(title: "App \(index)") }
        group.addTask { _ = try binary.capture(title: "Agent \(index)", as: agent) }
      }
      try await group.waitForAll()
    }
    #expect(try app.openLoops().count == 80)
  }

  @Test("a write waits for another process that holds the database briefly")
  func waitsForAnotherProcess() throws {
    let scratch = Scratch()
    defer { scratch.cleanUp() }
    let app = try openApp(scratch)
    let binary = try Core(database: .openForAgentWriting(at: scratch.url))

    let process = Process()
    let input = Pipe()
    let output = Pipe()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/sqlite3")
    process.arguments = [scratch.url.path]
    process.standardInput = input
    process.standardOutput = output
    try process.run()
    input.fileHandleForWriting.write(Data("BEGIN IMMEDIATE;\nSELECT 'locked';\n.shell sleep 1\nCOMMIT;\n".utf8))
    #expect(!output.fileHandleForReading.availableData.isEmpty)

    _ = try binary.capture(title: "From the Agent", as: agent)
    try app.capture(title: "From the app")
    #expect(try app.openLoops().count == 2)
    try input.fileHandleForWriting.close()
    process.waitUntilExit()
  }
}
