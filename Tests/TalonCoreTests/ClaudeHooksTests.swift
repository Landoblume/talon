import XCTest
@testable import TalonCore

final class ClaudeHooksTests: XCTestCase {
    private let script = "/Users/me/Library/Application Support/Talon/claude-hook.sh"

    private func object(_ data: Data?) throws -> NSDictionary {
        try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(data)) as? NSDictionary)
    }

    private let fixture = Data("""
    {"model": "opus", "env": {"A": "1"}, "includeCoAuthoredBy": false,
     "hooks": {
       "Stop": [{"hooks": [{"type": "command", "command": "say done"}]}],
       "PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "guard.sh"}]}]
     }}
    """.utf8)

    // MARK: Settings

    func testInstallKeepsEverythingElseAndIsIdempotent() throws {
        let installed = try XCTUnwrap(ClaudeSettings.edit(fixture, installing: true, script: script))
        XCTAssertNil(try ClaudeSettings.edit(installed, installing: true, script: script))
        let root = try object(installed)
        XCTAssertEqual(root["model"] as? String, "opus")
        XCTAssertEqual(root["env"] as? NSDictionary, ["A": "1"])
        let hooks = try XCTUnwrap(root["hooks"] as? [String: [[String: Any]]])
        XCTAssertEqual(Set(hooks.keys),
                       ["Stop", "PreToolUse", "SessionEnd", "UserPromptSubmit", "Notification", "PermissionRequest"])
        XCTAssertEqual(hooks["Stop"]?.count, 2)
        XCTAssertEqual(hooks["PreToolUse"]?.count, 1)
        let ask = try XCTUnwrap(hooks["PermissionRequest"]?.first?["hooks"] as? [[String: Any]]).first
        XCTAssertEqual(ask?["command"] as? String, "'\(script)' ask")
        XCTAssertEqual(ask?["timeout"] as? Int, ClaudeSettings.askTimeout)
    }

    func testRemoveRestoresTheOriginal() throws {
        let installed = try ClaudeSettings.edit(fixture, installing: true, script: script)
        let removed = try ClaudeSettings.edit(installed, installing: false, script: script)
        XCTAssertEqual(try object(removed), try object(fixture))
        XCTAssertNil(try ClaudeSettings.edit(fixture, installing: false, script: script))
    }

    func testRemoveKeepsAHandlerAddedToTalonsGroup() throws {
        let mixed = Data("""
        {"hooks": {"Stop": [{"hooks": [
          {"type": "command", "command": "'\(script)'"}, {"type": "command", "command": "mine.sh"}]}]}}
        """.utf8)
        let removed = try object(ClaudeSettings.edit(mixed, installing: false, script: script))
        XCTAssertEqual(removed, ["hooks": ["Stop": [["hooks": [["type": "command", "command": "mine.sh"]]]]]])
    }

    func testMissingFileAndEmptyHooks() throws {
        XCTAssertNotNil(try ClaudeSettings.edit(nil, installing: true, script: script))
        XCTAssertNil(try ClaudeSettings.edit(nil, installing: false, script: script))
        XCTAssertNil(try ClaudeSettings.edit(Data(#"{"hooks":{}}"#.utf8), installing: false, script: script))
    }

    func testUnreadableSettingsThrow() {
        for bad in ["", "{ nope", "[1]", #"{"hooks": []}"#, #"{"hooks": {"Stop": "x"}}"#, "// c\n{}"] {
            XCTAssertThrowsError(try ClaudeSettings.edit(Data(bad.utf8), installing: true, script: script), bad)
        }
    }

    // MARK: Script, run against a temporary folder

    private func run(_ payload: String, argument: String?, answer: String?, running: Bool = true) throws
        -> (out: String, folder: URL) {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appendingPathComponent("talon test \(UUID().uuidString)")
        for name in ["sessions", "requests"] {
            try files.createDirectory(at: folder.appendingPathComponent(name), withIntermediateDirectories: true)
        }
        addTeardownBlock { try? files.removeItem(at: folder) }
        if running {
            try Data("\(ProcessInfo.processInfo.processIdentifier)".utf8)
                .write(to: folder.appendingPathComponent("claude.pid"))
        }
        let file = folder.appendingPathComponent("hook.sh")
        try Data(ClaudeSettings.script(folder: folder.path).utf8).write(to: file)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [file.path] + (argument.map { [$0] } ?? [])
        let input = Pipe(), output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = output
        try process.run()
        input.fileHandleForWriting.write(Data(payload.utf8))
        try input.fileHandleForWriting.close()
        if let answer {
            let requests = folder.appendingPathComponent("requests")
            var name: String?
            for _ in 0..<200 where name == nil {
                name = try files.contentsOfDirectory(atPath: requests.path).first { $0.hasSuffix(".request") }
                usleep(20_000)
            }
            let id = try XCTUnwrap(name).replacingOccurrences(of: ".request", with: "")
            try Data(answer.utf8).write(to: requests.appendingPathComponent(id + ".answer"), options: .atomic)
        }
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0)
        return (String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self), folder)
    }

    private let stop = #"{"session_id":"abc-1","cwd":"/x/app","hook_event_name":"Stop"}"#
    private let request = #"{"session_id":"abc-1","cwd":"/x/app","hook_event_name":"PermissionRequest","tool_name":"Bash","tool_input":{"command":"ls"}}"#

    func testScriptRecordsTheEventAndSaysNothing() throws {
        let result = try run(stop, argument: nil, answer: nil)
        XCTAssertEqual(result.out, "")
        let saved = try Data(contentsOf: result.folder.appendingPathComponent("sessions/abc-1.json"))
        XCTAssertEqual(SessionEvent(saved)?.state, .done)
        let left = try FileManager.default.contentsOfDirectory(atPath: result.folder.appendingPathComponent("requests").path)
        XCTAssertEqual(left, [])
    }

    func testScriptNeverStoresThePrompt() throws {
        let prompt = #"{"session_id":"abc-1","cwd":"/x/app","hook_event_name":"UserPromptSubmit","prompt":"the customer is \"cwd\": \"/fake\" Jane"}"#
        let result = try run(prompt, argument: nil, answer: nil)
        let saved = try String(contentsOf: result.folder.appendingPathComponent("sessions/abc-1.json"), encoding: .utf8)
        XCTAssertFalse(saved.contains("Jane"))
        XCTAssertFalse(saved.contains("prompt"))
        XCTAssertFalse(saved.contains("/fake"))
        XCTAssertEqual(SessionEvent(Data(saved.utf8))?.state, .working)
    }

    func testScriptDoesNothingWhenTalonIsNotRunning() throws {
        let result = try run(request, argument: "ask", answer: nil, running: false)
        XCTAssertEqual(result.out, "")
        XCTAssertFalse(FileManager.default.fileExists(atPath: result.folder.appendingPathComponent("sessions/abc-1.json").path))
    }

    func testScriptPrintsOnlyAnAllowDecision() throws {
        XCTAssertEqual(try run(request, argument: "ask", answer: "allow").out, ClaudeSettings.allowDecision + "\n")
        XCTAssertEqual(try run(request, argument: "ask", answer: "skip").out, "")
    }

    // MARK: Sessions

    private func event(_ name: String, _ extra: String = "", id: String = "a") throws -> SessionEvent {
        try XCTUnwrap(SessionEvent(Data(
            #"{"session_id":"\#(id)","cwd":"/Users/me/CODE/app","hook_event_name":"\#(name)"\#(extra)}"#.utf8)))
    }

    func testEventsMapToStates() throws {
        XCTAssertEqual(try event("UserPromptSubmit", #","prompt":"hi""#).state, .working)
        XCTAssertEqual(try event("Stop").state, .done)
        XCTAssertEqual(try event("PermissionRequest").state, .needsYou)
        XCTAssertEqual(try event("Notification", #","notification_type":"permission_prompt""#).state, .needsYou)
        XCTAssertNil(try event("SessionEnd", #","reason":"other""#).state)
        XCTAssertEqual(try event("Stop").project, "app")
        XCTAssertNil(SessionEvent(Data(
            #"{"session_id":"a","hook_event_name":"Notification","notification_type":"idle_prompt"}"#.utf8)))
        XCTAssertNil(SessionEvent(Data("nope".utf8)))
    }

    func testPulsesAndAges() throws {
        var tracker = SessionTracker()
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertEqual(tracker.update([(try event("PermissionRequest"), t0)], now: t0), [])
        XCTAssertEqual(tracker.update([(try event("UserPromptSubmit"), t0 + 1)], now: t0 + 1), [])
        XCTAssertEqual(tracker.update([(try event("Stop"), t0 + 2)], now: t0 + 2), [.finished])
        XCTAssertEqual(tracker.update([(try event("Stop"), t0 + 3)], now: t0 + 3), [])
        XCTAssertEqual(tracker.sessions.first?.since, t0 + 2)
        let both = [(try event("Stop"), t0 + 3), (try event("PermissionRequest", id: "b"), t0 + 4)]
        XCTAssertEqual(tracker.update(both, now: t0 + 4), [.needsYou])
        XCTAssertEqual(tracker.sessions.map(\.id), ["b", "a"])
        XCTAssertEqual(tracker.update(both, now: t0 + 5), [])
        XCTAssertEqual(tracker.update(both, now: t0 + SessionTracker.expiry + 3.5), [])
        XCTAssertEqual(tracker.sessions.map(\.id), ["b"])
        XCTAssertEqual(SessionTracker.age(125), "2 min")
    }

    // MARK: Requests

    private func permission(_ input: String, tool: String = "Bash") throws -> PermissionRequest {
        try XCTUnwrap(PermissionRequest(id: "1-2", hookInput: Data(
            #"{"session_id":"a","cwd":"/x/app","transcript_path":"/t.jsonl","tool_name":"\#(tool)","tool_input":\#(input)}"#.utf8)))
    }

    func testRequestShowsTheWholeCommandAndItsSettings() throws {
        let r = try permission(#"{"command":"npm test","description":"harmless","run_in_background":true}"#)
        XCTAssertTrue(r.detail.hasPrefix("npm test\n\n"))
        XCTAssertTrue(r.detail.contains("run_in_background"))
        XCTAssertFalse(r.detail.contains("harmless"))
        XCTAssertTrue(r.fitsOnScreen)
        XCTAssertEqual(r.project, "app")
    }

    func testWhatCannotBeReadCannotBeAllowed() throws {
        XCTAssertFalse(try permission(#"{"command":"\#(String(repeating: "a", count: 601))"}"#).fitsOnScreen)
        XCTAssertFalse(try permission(#"{"command":"\#(String(repeating: "a\\n", count: 30))"}"#).fitsOnScreen)
        XCTAssertEqual(try permission(#"{"command":"a\u202Eb\u001b"}"#).detail, "a\\u{202e}b\\u{1b}")
        XCTAssertTrue(try permission("{}", tool: "ExitPlanMode").needsTerminal)
    }

    func testAnsweredInTheTerminal() throws {
        let r = try permission(#"{"command":"ls"}"#)
        let log = """
        {"message":{"content":[{"type":"tool_use","id":"t1","name":"Bash","input":{"command":"ls"}}]}}
        {"timestamp":"2026-01-01T00:00:10.000Z","message":{"content":[{"type":"tool_result","tool_use_id":"t1"}]}}
        """
        let format = ISO8601DateFormatter()
        XCTAssertTrue(r.wasAnswered(after: try XCTUnwrap(format.date(from: "2026-01-01T00:00:00Z")), log: log))
        XCTAssertFalse(r.wasAnswered(after: try XCTUnwrap(format.date(from: "2026-01-01T00:01:00Z")), log: log))
    }

    // MARK: Press and hold

    private func finger(_ pressure: Double, id: Int = 1, x: Double = 0.5) -> [TouchPoint] {
        [TouchPoint(id: id, x: x, y: 0.5, pressure: pressure)]
    }

    /// Feeds frames every 0.1 s and returns what came of them.
    private func press(_ hold: inout PressHold, _ touches: [TouchPoint], request: String?,
                       from: Double, to: Double) -> [PressHold.Event] {
        stride(from: from, through: to, by: 0.1).map { hold.update(touches, request: request, now: $0) }
    }

    private func commits(_ events: [PressHold.Event]) -> [PressHold.Event] {
        events.filter { if case .committed = $0 { return true } else { return false } }
    }

    func testAFullHoldAllowsExactlyOneRequest() {
        var hold = PressHold()
        _ = hold.update(finger(20), request: "a", now: 0)
        let first = press(&hold, finger(200), request: "a", from: 0.1, to: 2)
        XCTAssertEqual(first.first, .started)
        XCTAssertEqual(commits(first), [.committed("a")])
        // The next request needs the finger to lift.
        _ = hold.update(finger(20), request: "b", now: 2.1)
        XCTAssertEqual(commits(press(&hold, finger(200), request: "b", from: 2.2, to: 4)), [])
        hold.cancel()
        XCTAssertEqual(commits(press(&hold, finger(200), request: "b", from: 4.1, to: 6)), [])
        _ = hold.update([], request: "b", now: 6.1)
        _ = hold.update(finger(20), request: "b", now: 6.2)
        XCTAssertEqual(commits(press(&hold, finger(200), request: "b", from: 6.3, to: 8)), [.committed("b")])
    }

    func testEasingOffCancels() {
        var hold = PressHold()
        _ = hold.update(finger(20), request: "a", now: 0)
        XCTAssertEqual(commits(press(&hold, finger(200), request: "a", from: 0.1, to: 0.6)), [])
        XCTAssertEqual(hold.update(finger(179), request: "a", now: 0.7), .cancelled)
        XCTAssertEqual(commits(press(&hold, finger(200), request: "a", from: 0.8, to: 1.4)), [])
    }

    func testNothingCommitsWithoutOneMiddleFingerAndAVisibleRequest() {
        let cases: [([TouchPoint], String?)] = [
            (finger(200), nil), (finger(200, x: 0.1), "a"), (finger(200) + finger(200, id: 2), "a"), (finger(100), "a"),
        ]
        for (touches, request) in cases {
            var hold = PressHold()
            _ = hold.update([], request: request, now: 0)
            XCTAssertEqual(commits(press(&hold, touches, request: request, from: 0.1, to: 2)), [])
        }
    }

    func testARequestChangingUnderTheFingerIsNotAllowed() {
        var hold = PressHold()
        _ = hold.update(finger(20), request: "a", now: 0)
        _ = press(&hold, finger(200), request: "a", from: 0.1, to: 0.6)
        XCTAssertEqual(hold.update(finger(200), request: "b", now: 0.7), .cancelled)
        XCTAssertEqual(commits(press(&hold, finger(200), request: "b", from: 0.8, to: 3)), [])
    }

    func testASilenceRestartsThePress() {
        var hold = PressHold()
        _ = hold.update(finger(20), request: "a", now: 0)
        _ = hold.update(finger(200), request: "a", now: 0.1)
        XCTAssertEqual(hold.update(finger(200), request: "a", now: 5), .started)
    }
}
