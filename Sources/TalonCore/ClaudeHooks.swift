import Foundation

/// The logic behind the "Claude Code sessions" feature: editing Claude Code's settings file,
/// reading what its hooks send, and the press that allows a request. No UI and no files here.

// MARK: - Settings file

/// Adds and removes Talon's hooks in Claude Code's settings.json, leaving everything else alone.
public enum ClaudeSettings {
    public struct Unreadable: Error {}

    /// Seconds Claude Code gives the permission hook. Longer than the script's own wait.
    public static let askTimeout = 150

    /// idle_prompt and the rest are left out: a finished session is not one that needs you.
    public static let notificationTypes = [
        "permission_prompt", "elicitation_dialog", "elicitation_url_dialog", "agent_needs_input",
    ]

    public static func quoted(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// The new contents, or nil when there is nothing to change. `data` is nil when the file does
    /// not exist. Throws instead of replacing a file it does not understand.
    public static func edit(_ data: Data?, installing: Bool, script: String) throws -> Data? {
        var root: [String: Any] = [:]
        if let data {
            guard let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw Unreadable()
            }
            root = parsed
        }
        let before = root
        if let hooks = root["hooks"], !(hooks is [String: Any]) { throw Unreadable() }
        var hooks = root["hooks"] as? [String: Any] ?? [:]
        let command = quoted(script)
        var removed = false

        // Every event is swept, so hooks from an older Talon go too.
        for (event, value) in hooks {
            guard let groups = value as? [Any] else { continue }
            var changed = false
            let kept: [Any] = groups.compactMap { group in
                guard var entry = group as? [String: Any], let handlers = entry["hooks"] as? [Any] else { return group }
                let others = handlers.filter { !isOurs($0, command) }
                guard others.count != handlers.count else { return group }
                changed = true
                // A group the user added their own handler to stays.
                if others.isEmpty { return nil }
                entry["hooks"] = others
                return entry
            }
            if changed {
                removed = true
                hooks[event] = kept.isEmpty ? nil : kept
            }
        }

        if installing {
            func add(_ event: String, matcher: String? = nil, argument: String = "", timeout: Int = 5) throws {
                if let current = hooks[event], !(current is [Any]) { throw Unreadable() }
                var entry: [String: Any] = ["hooks": [
                    ["type": "command", "command": command + argument, "timeout": timeout] as [String: Any],
                ]]
                if let matcher { entry["matcher"] = matcher }
                hooks[event] = (hooks[event] as? [Any] ?? []) + [entry]
            }
            try add("UserPromptSubmit")
            try add("Stop")
            try add("SessionEnd")
            try add("Notification", matcher: notificationTypes.joined(separator: "|"))
            try add("PermissionRequest", matcher: "*", argument: " ask", timeout: askTimeout)
        }

        if !hooks.isEmpty {
            root["hooks"] = hooks
        } else if removed {
            root["hooks"] = nil
        }
        if NSDictionary(dictionary: root).isEqual(to: before) { return nil }
        return try JSONSerialization.data(withJSONObject: root,
                                          options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    }

    private static func isOurs(_ handler: Any, _ command: String) -> Bool {
        guard let text = (handler as? [String: Any])?["command"] as? String else { return false }
        return text == command || text.hasPrefix(command + " ")
    }

    /// The one script behind every hook. It must print nothing but an "allow" decision, because
    /// Claude Code reads what hooks print. `folder` is Talon's own support folder.
    public static func script(folder: String) -> String {
        """
        #!/bin/sh
        # Installed by Talon for "Claude Code sessions". Notes what each session is doing and, for a
        # permission prompt, waits for a press on the trackpad. With no answer it prints nothing,
        # so Claude Code's own prompt decides.
        dir=\(quoted(folder))
        # Do nothing unless Talon is running.
        pid=$(cat "$dir/claude.pid" 2>/dev/null) && kill -0 "$pid" 2>/dev/null || exit 0
        umask 077
        name="$$-$(date +%s)"
        tmp="$dir/requests/$name.tmp"
        request="$dir/requests/$name.request"
        answer="$dir/requests/$name.answer"
        trap 'rm -f "$tmp" "$tmp.copy" "$request" "$answer"' EXIT
        trap 'exit 0' HUP INT TERM
        cat 2>/dev/null > "$tmp" || exit 0
        session=$(grep -o '"session_id"[[:space:]]*:[[:space:]]*"[A-Za-z0-9_-]*"' "$tmp" | head -n 1 | sed 's/.*"\\([^"]*\\)"$/\\1/')
        [ -n "$session" ] || exit 0
        # Keep only what the session list needs. The prompt and the tool input are not stored.
        out=""
        for key in session_id cwd hook_event_name notification_type; do
            pair=$(grep -o "\\"$key\\"[[:space:]]*:[[:space:]]*\\"[^\\"]*\\"" "$tmp" | head -n 1)
            [ -n "$pair" ] && out="${out:+$out,}$pair"
        done
        printf '{%s}\\n' "$out" > "$tmp.copy" 2>/dev/null && mv -f "$tmp.copy" "$dir/sessions/$session.json" 2>/dev/null
        [ "$1" = ask ] || exit 0
        mv -f "$tmp" "$request" 2>/dev/null || exit 0
        tries=0
        while [ "$tries" -lt 480 ]; do
            if [ -f "$answer" ]; then
                [ "$(cat "$answer")" = allow ] && printf '%s\\n' '\(allowDecision)'
                exit 0
            fi
            # Talon removes the request when it was answered in the terminal.
            [ -f "$request" ] && kill -0 "$pid" 2>/dev/null || exit 0
            sleep 0.25
            tries=$((tries + 1))
        done
        exit 0
        """ + "\n"
    }

    /// Covers this one request only: no rules are added.
    public static let allowDecision =
        #"{"hookSpecificOutput":{"hookEventName":"PermissionRequest","decision":{"behavior":"allow"}}}"#
}

// MARK: - Sessions

/// In order of urgency.
public enum SessionState: Int, Comparable {
    case needsYou, done, working

    public static func < (a: SessionState, b: SessionState) -> Bool { a.rawValue < b.rawValue }

    public var words: String {
        switch self {
        case .needsYou: return "needs you"
        case .done: return "done"
        case .working: return "working"
        }
    }
}

/// The last thing a session's hooks said.
public struct SessionEvent: Equatable {
    /// Talon writes this itself once a request is answered, since no hook fires for that.
    public static let answeredName = "TalonAnswered"

    public let sessionID: String
    public let folder: String
    /// Nil when the session has ended.
    public let state: SessionState?

    public var project: String { folder.isEmpty ? "unknown" : (folder as NSString).lastPathComponent }

    /// Nil for anything that does not change a session's state.
    public init?(_ data: Data) {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let id = root["session_id"] as? String, !id.isEmpty,
              let name = root["hook_event_name"] as? String else { return nil }
        sessionID = id
        folder = root["cwd"] as? String ?? ""
        switch name {
        case "UserPromptSubmit", Self.answeredName: state = .working
        case "Stop": state = .done
        case "PermissionRequest": state = .needsYou
        case "Notification":
            if let type = root["notification_type"] as? String,
               !ClaudeSettings.notificationTypes.contains(type) { return nil }
            state = .needsYou
        case "SessionEnd": state = nil
        default: return nil
        }
    }

    public static func answered(sessionID: String, folder: String) -> Data {
        let body = ["session_id": sessionID, "cwd": folder, "hook_event_name": answeredName]
        return (try? JSONSerialization.data(withJSONObject: body)) ?? Data()
    }
}

public struct Session: Equatable, Identifiable {
    public let id: String
    public let project: String
    public let state: SessionState
    /// When the state last changed, not when the last event came.
    public let since: Date

    public init(id: String, project: String, state: SessionState, since: Date) {
        self.id = id
        self.project = project
        self.state = state
        self.since = since
    }
}

public enum SessionPulse: Hashable {
    case finished, needsYou
}

/// Keeps the list of sessions from what is on disk, and says when a tap is due.
public struct SessionTracker {
    public static let expiry: TimeInterval = 12 * 60 * 60

    private var known: [String: Session] = [:]
    private var started = false

    public init() {}

    /// Most urgent first, then newest.
    public var sessions: [Session] {
        known.values.sorted { ($0.state, $1.since, $0.id) < ($1.state, $0.since, $1.id) }
    }

    /// `events` is every session file with the time it was written. The first call is silent, so
    /// launching Talon does not tap for things that happened before.
    public mutating func update(_ events: [(event: SessionEvent, date: Date)], now: Date) -> Set<SessionPulse> {
        var next: [String: Session] = [:]
        var pulses: Set<SessionPulse> = []
        for (event, date) in events {
            guard let state = event.state, now.timeIntervalSince(date) < Self.expiry else { continue }
            let old = known[event.sessionID]
            next[event.sessionID] = Session(id: event.sessionID, project: event.project, state: state,
                                            since: old?.state == state ? old!.since : date)
            guard started, old?.state != state else { continue }
            if state == .needsYou { pulses.insert(.needsYou) }
            // "Needs you" counts too: after you allow something, the session was still working.
            if state == .done, old != nil { pulses.insert(.finished) }
        }
        known = next
        started = true
        return pulses
    }

    public static func age(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds))
        if s < 60 { return "\(s) s" }
        if s < 3600 { return "\(s / 60) min" }
        return "\(s / 3600) h"
    }
}

// MARK: - Permission requests

public struct PermissionRequest: Equatable, Identifiable {
    /// The request file's name.
    public let id: String
    public let sessionID: String
    public let folder: String
    public let tool: String
    /// The whole command and every other setting the tool was given, safe to draw.
    public let detail: String
    /// The session's log file.
    public let transcript: String
    private let input: Data

    public var project: String { folder.isEmpty ? "unknown" : (folder as NSString).lastPathComponent }

    /// How much fits in the overlay.
    public static let maxCharacters = 600
    static let columns = 60
    static let maxLines = 18

    /// You can only allow what you can read in full. Longer requests are left to the terminal.
    public var fitsOnScreen: Bool {
        guard detail.count <= Self.maxCharacters else { return false }
        let lines = detail.split(separator: "\n", omittingEmptySubsequences: false)
            .reduce(0) { $0 + max(1, ($1.utf16.count + Self.columns - 1) / Self.columns) }
        return lines <= Self.maxLines
    }

    /// Questions and plans need more than a yes, so they stay in the terminal.
    public var needsTerminal: Bool { tool == "AskUserQuestion" || tool == "ExitPlanMode" }

    public var shownDetail: String {
        fitsOnScreen ? detail : String(detail.prefix(Self.maxCharacters / 2)) + "…"
    }

    public init?(id: String, hookInput: Data) {
        guard let root = try? JSONSerialization.jsonObject(with: hookInput) as? [String: Any],
              let tool = root["tool_name"] as? String else { return nil }
        self.id = id
        self.tool = Self.visible(tool)
        sessionID = root["session_id"] as? String ?? ""
        folder = root["cwd"] as? String ?? ""
        transcript = root["transcript_path"] as? String ?? ""
        let input = root["tool_input"] as? [String: Any] ?? [:]
        self.input = Self.json(input)
        var rest = input
        let command = rest.removeValue(forKey: "command") as? String
        // Claude's own words about a command are not part of what runs.
        if tool == "Bash" { rest["description"] = nil }
        var text = command ?? ""
        if !rest.isEmpty {
            if !text.isEmpty { text += "\n\n" }
            text += String(decoding: Self.json(rest, pretty: true), as: UTF8.self)
        }
        detail = Self.visible(text)
    }

    /// Spells out characters that are invisible or reorder text, so nothing hides in a command.
    static func visible(_ text: String) -> String {
        var out = ""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\n": out += "\n"
            case "\t": out += "    "
            default:
                switch scalar.properties.generalCategory {
                case .control, .format, .lineSeparator, .paragraphSeparator:
                    out += "\\u{\(String(scalar.value, radix: 16))}"
                default:
                    out.unicodeScalars.append(scalar)
                }
            }
        }
        return out
    }

    private static func json(_ value: Any, pretty: Bool = false) -> Data {
        var options: JSONSerialization.WritingOptions = [.sortedKeys, .withoutEscapingSlashes]
        if pretty { options.insert(.prettyPrinted) }
        return (try? JSONSerialization.data(withJSONObject: value, options: options)) ?? Data()
    }

    /// Claude Code asks in the terminal too and does not say when you answered there. A result
    /// for this same tool call, logged after the request, tells. `log` is the end of the
    /// transcript, so its first line may be cut off.
    public func wasAnswered(after date: Date, log: String) -> Bool {
        let format = ISO8601DateFormatter()
        format.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var calls: Set<String> = []
        for line in log.split(separator: "\n") {
            guard let entry = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  let blocks = (entry["message"] as? [String: Any])?["content"] as? [[String: Any]] else { continue }
            for block in blocks {
                if block["type"] as? String == "tool_use", block["name"] as? String == tool,
                   let id = block["id"] as? String,
                   Self.json(block["input"] as? [String: Any] ?? [:]) == input {
                    calls.insert(id)
                } else if block["type"] as? String == "tool_result",
                          let id = block["tool_use_id"] as? String, calls.contains(id),
                          let time = (entry["timestamp"] as? String).flatMap(format.date(from:)), time > date {
                    return true
                }
            }
        }
        return false
    }
}

// MARK: - Press and hold

/// One finger in the middle of the pad, pressing hard for a moment, allows one request.
public struct PressHold {
    public static let pressure = 180.0
    public static let duration: TimeInterval = 0.8
    /// A longer silence between frames means the press was not watched, so it starts over.
    static let maxGap: TimeInterval = 0.3

    public enum Event: Equatable {
        case none
        case started
        case holding(Double)
        case cancelled
        case committed(String)
    }

    private struct Press {
        var finger: Int
        var request: String
        var start: TimeInterval
        var last: TimeInterval
    }

    private var press: Press?
    /// A finger that may not answer anything until it lifts.
    private var spent: Int?
    private var shown: String?

    public init() {}

    public static func inMiddle(_ p: TouchPoint) -> Bool {
        p.x > 0.2 && p.x < 0.8 && p.y > 0.25 && p.y < 0.75
    }

    /// Drops a press in progress. A spent finger stays spent.
    public mutating func cancel() {
        press = nil
        shown = nil
    }

    /// `request` is the one on screen right now, or nil when none can be read.
    public mutating func update(_ touches: [TouchPoint], request: String?, now: TimeInterval) -> Event {
        let wasPressing = press != nil
        let new = request != shown
        shown = request
        if let id = spent, !touches.contains(where: { $0.id == id }) { spent = nil }

        guard spent == nil, let request, touches.count == 1, let p = touches.first,
              Self.inMiddle(p), p.pressure >= Self.pressure else {
            press = nil
            return wasPressing ? .cancelled : .none
        }
        // A finger already bearing down when a request appears was not meant for it.
        if new {
            spent = p.id
            press = nil
            return wasPressing ? .cancelled : .none
        }
        if var current = press, current.finger == p.id, now - current.last <= Self.maxGap {
            if now - current.start >= Self.duration {
                press = nil
                spent = p.id
                return .committed(request)
            }
            current.last = now
            press = current
            return .holding((now - current.start) / Self.duration)
        }
        press = Press(finger: p.id, request: request, start: now, last: now)
        return .started
    }
}
