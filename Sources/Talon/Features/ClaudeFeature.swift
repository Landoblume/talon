import AppKit
import SwiftUI
import TalonCore

/// What your Claude Code sessions are doing: a tap when one finishes or needs you, a list while
/// the key is held, and a long press to allow a permission request.
final class ClaudeFeature: PadFeature {
    let id = "claude"
    let title = "Claude Code sessions"
    let blurb = "Feel a tap when a Claude Code session finishes or needs you, hold the key to see them all, "
        + "and press hard in the middle to allow a request. Adds hooks to Claude Code's settings."
    let onByDefault = false

    private let folder = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Talon")
    private var sessionsFolder: URL { folder.appendingPathComponent("sessions") }
    private var requestsFolder: URL { folder.appendingPathComponent("requests") }
    private var script: URL { folder.appendingPathComponent("claude-hook.sh") }
    private var pidFile: URL { folder.appendingPathComponent("claude.pid") }
    /// The real file, so a link into a dotfiles folder stays a link.
    private var settingsFile: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/settings.json").resolvingSymlinksInPath()
    }

    private var tracker = SessionTracker()
    private var hold = PressHold()
    private var waiting: [PermissionRequest] = []
    /// Answered or handed back, so a file that lingers is not offered again.
    private var handled: Set<String> = []
    private var timer: Timer?
    private var showRadar: DispatchWorkItem?
    private var armed = false
    /// The key has been held long enough for the list to show.
    private var radarDue = false
    private var owning = false
    private let model = ClaudeRadarModel()
    private lazy var panel = OverlayPanel(size: NSSize(width: 460, height: 640)) { [model] in
        ClaudeRadarView(model: model)
    }

    /// Window flicks would otherwise take a finger in the middle before this feature sees it.
    var isExclusive: Bool { armed && Settings.shared.flicks && allowable != nil }

    private var allowable: PermissionRequest? {
        model.request.flatMap { $0.fitsOnScreen ? $0 : nil }
    }

    // MARK: On and off

    func start() {
        let files = FileManager.default
        do {
            for url in [folder, sessionsFolder, requestsFolder] {
                try files.createDirectory(at: url, withIntermediateDirectories: true,
                                          attributes: [.posixPermissions: 0o700])
            }
            try Data(ClaudeSettings.script(folder: folder.path).utf8).write(to: script, options: .atomic)
            try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script.path)
            // The script only does anything while the process named here runs.
            try Data("\(ProcessInfo.processInfo.processIdentifier)".utf8).write(to: pidFile, options: .atomic)
        } catch {
            Log.write("claude: could not set up its folder: \(error.localizedDescription)")
            return
        }
        editSettings(installing: true)
        tracker = SessionTracker()
        timer?.invalidate()
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.poll() }
        // Common modes, so it keeps going while a menu is open.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        poll()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        armed = false
        hide()
        editSettings(installing: false)
        // Removing these lets any waiting hook give up.
        try? FileManager.default.removeItem(at: pidFile)
        for file in contents(requestsFolder) { try? FileManager.default.removeItem(at: file) }
        waiting = []
        model.request = nil
    }

    private func editSettings(installing: Bool) {
        let files = FileManager.default
        let settings = settingsFile
        do {
            let exists = files.fileExists(atPath: settings.path)
            if !exists, !installing { return }
            let old = exists ? try Data(contentsOf: settings) : nil
            guard let new = try ClaudeSettings.edit(old, installing: installing, script: script.path) else { return }
            var mode = 0o600
            if exists {
                // The first copy is the one from before Talon changed anything.
                let backup = settings.appendingPathExtension("talon-backup")
                if !files.fileExists(atPath: backup.path) { try files.copyItem(at: settings, to: backup) }
                mode = try files.attributesOfItem(atPath: settings.path)[.posixPermissions] as? Int ?? mode
            }
            try files.createDirectory(at: settings.deletingLastPathComponent(), withIntermediateDirectories: true)
            // Written beside it with the same permissions, then swapped in, since it can hold secrets.
            let temp = settings.appendingPathExtension("talon-new")
            guard files.createFile(atPath: temp.path, contents: new, attributes: [.posixPermissions: mode]),
                  rename(temp.path, settings.path) == 0 else {
                try? files.removeItem(at: temp)
                Log.write("claude: could not write the settings file")
                return
            }
            Log.write("claude: hooks \(installing ? "added" : "removed")")
        } catch is ClaudeSettings.Unreadable {
            Log.write("claude: settings.json is not JSON Talon understands, so it was left alone")
        } catch {
            Log.write("claude: could not change settings.json: \(error.localizedDescription)")
        }
    }

    // MARK: Watching

    private func contents(_ url: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
    }

    private func modified(_ url: URL) -> Date {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate] as? Date) ?? Date()
    }

    private func poll() {
        let now = Date()
        readRequests(now)
        var events: [(event: SessionEvent, date: Date)] = []
        for file in contents(sessionsFolder) where file.pathExtension == "json" {
            let date = modified(file)
            guard now.timeIntervalSince(date) < SessionTracker.expiry else {
                try? FileManager.default.removeItem(at: file)
                continue
            }
            guard let data = try? Data(contentsOf: file), let event = SessionEvent(data) else { continue }
            events.append((event, date))
        }
        let pulses = tracker.update(events, now: now)
        if pulses.contains(.needsYou) {
            Haptics.play([.firm, .firm])
        } else if pulses.contains(.finished) {
            Haptics.play([.thud])
        }
        model.sessions = Array(tracker.sessions.prefix(8))
        model.now = now
        // Something may have appeared, or gone, while the key is held.
        if radarDue { show() }
    }

    private func readRequests(_ now: Date) {
        var found: [(request: PermissionRequest, date: Date)] = []
        for file in contents(requestsFolder) where file.pathExtension == "request" {
            let name = file.deletingPathExtension().lastPathComponent
            guard !handled.contains(name) else { continue }
            let date = modified(file)
            // A hook that is gone, or past its own wait, cannot take an answer.
            guard hookIsWaiting(name), now.timeIntervalSince(date) < 120 else {
                try? FileManager.default.removeItem(at: file)
                continue
            }
            guard let data = try? Data(contentsOf: file),
                  let request = PermissionRequest(id: name, hookInput: data) else { continue }
            if request.needsTerminal {
                handled.insert(name)
                reply("skip", to: name)
                continue
            }
            if !request.transcript.isEmpty,
               request.wasAnswered(after: date, log: tail(URL(fileURLWithPath: request.transcript))) {
                try? FileManager.default.removeItem(at: file)
                markWorking(request)
                continue
            }
            found.append((request, date))
        }
        waiting = found.sorted { ($0.date, $0.request.id) < ($1.date, $1.request.id) }.map(\.request)
        if model.request != waiting.first { model.request = waiting.first }
    }

    /// The request's name starts with the hook's process id.
    private func hookIsWaiting(_ name: String) -> Bool {
        guard let pid = name.split(separator: "-").first.flatMap({ pid_t($0) }), pid > 0 else { return false }
        return kill(pid, 0) == 0
    }

    private func tail(_ file: URL) -> String {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return "" }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        try? handle.seek(toOffset: size > 65_536 ? size - 65_536 : 0)
        return String(decoding: (try? handle.readToEnd()) ?? Data(), as: UTF8.self)
    }

    @discardableResult
    private func reply(_ text: String, to name: String) -> Bool {
        let file = requestsFolder.appendingPathComponent(name + ".answer")
        return (try? Data(text.utf8).write(to: file, options: .atomic)) != nil
    }

    /// No hook says a request was answered, so the session would stay "needs you" until it stops.
    private func markWorking(_ request: PermissionRequest) {
        guard !request.sessionID.isEmpty, !request.sessionID.contains("/") else { return }
        let file = sessionsFolder.appendingPathComponent(request.sessionID + ".json")
        // Only if the request is still the last word: a finished session stays finished.
        guard let data = try? Data(contentsOf: file), SessionEvent(data)?.state == .needsYou else { return }
        try? SessionEvent.answered(sessionID: request.sessionID, folder: request.folder)
            .write(to: file, options: .atomic)
    }

    private func allow(_ name: String) {
        guard panel.isVisible, let request = allowable, request.id == name, hookIsWaiting(name),
              FileManager.default.fileExists(atPath: requestsFolder.appendingPathComponent(name + ".request").path),
              reply("allow", to: name) else { return }
        handled.insert(name)
        markWorking(request)
        Haptics.play(.thud)
        Log.write("claude: allowed a request from the trackpad")
        poll()
    }

    // MARK: Pad

    func armedChanged(_ armed: Bool) {
        self.armed = armed
        showRadar?.cancel()
        guard armed else {
            hide()
            return
        }
        guard timer != nil else { return }
        poll()
        // A short wait, so a quick ⌘C does not flash the list.
        let work = DispatchWorkItem { [weak self] in
            self?.radarDue = true
            self?.show()
        }
        showRadar = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
    }

    private func show() {
        guard armed, !model.sessions.isEmpty || model.request != nil else {
            panel.hide()
            return
        }
        guard !panel.isVisible,
              let area = OverlayPanel<ClaudeRadarView>.screen?.visibleFrame else { return }
        let size = NSSize(width: 460, height: 640)
        panel.show(frame: NSRect(x: area.midX - size.width / 2, y: area.maxY - size.height - 12,
                                 width: size.width, height: size.height))
    }

    private func hide() {
        showRadar?.cancel()
        radarDue = false
        hold.cancel()
        owning = false
        model.progress = 0
        if timer != nil || armed == false { panel.hide() }
    }

    func touches(_ touches: [TouchPoint]) -> Bool {
        guard armed else { return false }
        let request = allowable
        switch hold.update(touches, request: panel.isVisible ? request?.id : nil,
                           now: ProcessInfo.processInfo.systemUptime) {
        case .started:
            Haptics.tick()
            model.progress = 0.02
        case .holding(let progress):
            model.progress = progress
        case .committed(let name):
            model.progress = 0
            allow(name)
        case .cancelled:
            model.progress = 0
        case .none:
            break
        }
        if touches.isEmpty {
            owning = false
        } else if !owning, request != nil, touches.count == 1, PressHold.inMiddle(touches[0]) {
            // Owned from the first touch, so the click that comes with the press is held back.
            owning = true
        }
        return owning
    }
}

private final class ClaudeRadarModel: ObservableObject {
    @Published var sessions: [Session] = []
    @Published var request: PermissionRequest?
    @Published var progress: Double = 0
    @Published var now = Date()
}

private struct ClaudeRadarView: View {
    @ObservedObject var model: ClaudeRadarModel

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                if let request = model.request {
                    ask(request)
                    if !model.sessions.isEmpty { Divider().overlay(Color.white.opacity(0.14)) }
                }
                ForEach(model.sessions) { row($0) }
            }
            .padding(16)
            .frame(width: 440, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 22).fill(Color.black.opacity(0.86)))
            .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Color.white.opacity(0.14)))
            .foregroundStyle(.white)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func ask(_ request: PermissionRequest) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(request.tool) · \(request.project)")
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                Spacer()
                ZStack {
                    Circle().stroke(Color.white.opacity(0.14), lineWidth: 4)
                    Circle().trim(from: 0, to: model.progress)
                        .stroke(Color.green, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 24, height: 24)
                .opacity(request.fitsOnScreen ? 1 : 0)
            }
            Text(request.shownDetail)
                .font(.system(size: 11, design: .monospaced))
                .fixedSize(horizontal: false, vertical: true)
            Text(request.fitsOnScreen
                 ? "Press hard in the middle to allow once. Deny in the terminal."
                 : "Too long to show in full. Answer in the terminal.")
                .font(.system(size: 10))
                .opacity(0.6)
        }
    }

    private func row(_ session: Session) -> some View {
        HStack(spacing: 8) {
            Circle().fill(colour(session.state)).frame(width: 8, height: 8)
            Text(session.project).font(.system(size: 13, weight: .medium)).lineLimit(1)
            Spacer()
            Text(session.state.words).font(.system(size: 11))
            Text(SessionTracker.age(model.now.timeIntervalSince(session.since)))
                .font(.system(size: 11).monospacedDigit())
                .opacity(0.6)
                .frame(width: 48, alignment: .trailing)
        }
    }

    private func colour(_ state: SessionState) -> Color {
        switch state {
        case .needsYou: return .orange
        case .done: return .green
        case .working: return .blue
        }
    }
}
