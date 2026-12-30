import AppKit
import Foundation

/// Something a slot on the top strip can do.
struct PadAction: Identifiable, Hashable {
    let id: String
    let label: String
    /// An SF Symbol name.
    let symbol: String
    /// A shell command for custom actions; nil for built-in ones.
    var command: String?
}

enum ActionCatalog {
    static let builtIn: [PadAction] = [
        PadAction(id: "notes", label: "Notes", symbol: "note.text"),
        PadAction(id: "screenshot", label: "Screenshot", symbol: "camera.viewfinder"),
        PadAction(id: "showDesktop", label: "Show Desktop", symbol: "macwindow"),
        PadAction(id: "playPause", label: "Play/Pause", symbol: "playpause.fill"),
        PadAction(id: "mute", label: "Mute", symbol: "speaker.slash.fill"),
        PadAction(id: "micMute", label: "Mic Mute", symbol: "mic.slash.fill"),
        PadAction(id: "missionControl", label: "Mission Control", symbol: "rectangle.3.group"),
        PadAction(id: "desktopLeft", label: "Desktop ←", symbol: "arrow.left.to.line"),
        PadAction(id: "desktopRight", label: "Desktop →", symbol: "arrow.right.to.line"),
        PadAction(id: "snapLeft", label: "Window Left", symbol: "rectangle.lefthalf.filled"),
        PadAction(id: "snapRight", label: "Window Right", symbol: "rectangle.righthalf.filled"),
        PadAction(id: "snapFull", label: "Window Full", symbol: "rectangle.fill"),
        PadAction(id: "darkMode", label: "Dark Mode", symbol: "circle.lefthalf.filled"),
        PadAction(id: "keepAwake", label: "Keep Awake", symbol: "cup.and.saucer.fill"),
        PadAction(id: "lock", label: "Lock", symbol: "lock.fill"),
        // For a terminal running Claude Code.
        PadAction(id: "claude", label: "New Claude", symbol: "terminal"),
        PadAction(id: "claudeStop", label: "Interrupt", symbol: "stop.circle"),
        PadAction(id: "claudeMode", label: "Switch Mode", symbol: "arrow.triangle.2.circlepath"),
        PadAction(id: "claudeAccept", label: "Accept", symbol: "return"),
        PadAction(id: "shotPath", label: "Shot → Path", symbol: "photo.badge.arrow.down"),
    ]

    static let defaultSlots = ["notes", "screenshot", "clip.history", "ink.sign", "keys.show", "showDesktop", "playPause", "mute"]
    /// Actions added after the first release, by the strip version that introduced them. Each is
    /// appended once to a strip that was saved before it existed.
    static let laterSlots = [2: ["clip.history", "ink.sign"], 3: ["keys.show"]]
    static let stripsVersion = 3
    static let terminalSlots = ["claudeStop", "claudeMode", "claudeAccept", "shotPath", "claude"]
    /// Apps that get the terminal strip until you change it.
    static let terminalApps = [
        "com.apple.Terminal": "Terminal",
        "com.googlecode.iterm2": "iTerm",
        "com.mitchellh.ghostty": "Ghostty",
    ]

    /// Your own actions: a JSON list of {"id", "label", "symbol", "command"}.
    static let customFile = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".config/talon/actions.json")

    private struct Custom: Decodable {
        let id: String
        let label: String
        let symbol: String?
        let command: String
    }

    static func loadCustom() -> [PadAction] {
        guard let data = try? Data(contentsOf: customFile),
              let items = try? JSONDecoder().decode([Custom].self, from: data) else { return [] }
        return items.map {
            PadAction(id: "custom." + $0.id, label: $0.label, symbol: $0.symbol ?? "bolt.fill", command: $0.command)
        }
    }

    private static var awake: Process?

    static func perform(_ action: PadAction) {
        Log.write("action \(action.id)")
        if let command = action.command {
            Shell.command(command)
            return
        }
        switch action.id {
        case "notes":
            Shell.appleScript("tell application \"Notes\"", "activate", "show (make new note)", "end tell")
        case "screenshot":
            Keys.press(21, [.maskCommand, .maskShift]) // ⇧⌘4
        case "showDesktop":
            Dock.send("com.apple.showdesktop.awake")
        case "missionControl":
            Dock.send("com.apple.expose.awake")
        case "playPause":
            Keys.media(.playPause)
        case "mute":
            Audio.toggleMute(input: false)
        case "micMute":
            Audio.toggleMute(input: true)
        case "desktopLeft":
            Keys.press(123, [.maskControl]) // ⌃←
        case "desktopRight":
            Keys.press(124, [.maskControl]) // ⌃→
        case "snapLeft":
            Windows.snap(.left)
        case "snapRight":
            Windows.snap(.right)
        case "snapFull":
            Windows.snap(.full)
        case "darkMode":
            Shell.appleScript("tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode")
        case "keepAwake":
            // On: the display stays awake until you pick this again or quit Talon.
            if let running = awake {
                running.terminate()
                awake = nil
            } else {
                awake = Shell.run("/usr/bin/caffeinate", ["-d", "-w", "\(ProcessInfo.processInfo.processIdentifier)"])
            }
        case "lock":
            Keys.press(12, [.maskCommand, .maskControl]) // ⌃⌘Q
        case "claude":
            ClaudeLauncher.open()
        case "claudeStop":
            Keys.press(53) // Escape
        case "claudeMode":
            Keys.press(48, [.maskShift]) // ⇧Tab
        case "claudeAccept":
            Keys.press(36) // Return
        case "shotPath":
            // Pick an area; the saved file's path lands on the clipboard, ready to paste into a prompt.
            Shell.command("""
            mkdir -p ~/Pictures/Talon && f=~/Pictures/Talon/shot-$(date +%Y%m%d-%H%M%S).png \
            && screencapture -i "$f" && [ -f "$f" ] && printf %s "$f" | pbcopy
            """)
        default:
            break
        }
    }
}

/// Where the New Claude action starts a session.
enum ClaudeHome: String, CaseIterable, Identifiable {
    case auto, vscode, cursor, terminal, iterm, ghostty

    var id: String { rawValue }

    var label: String {
        switch self {
        case .auto: return "Automatic (your editor if it is open)"
        case .vscode: return "VS Code"
        case .cursor: return "Cursor"
        case .terminal: return "Terminal"
        case .iterm: return "iTerm"
        case .ghostty: return "Ghostty"
        }
    }

    var bundleID: String? {
        switch self {
        case .auto: return nil
        case .vscode: return "com.microsoft.VSCode"
        case .cursor: return "com.todesktop.230313mzl4w4u92"
        case .terminal: return "com.apple.Terminal"
        case .iterm: return "com.googlecode.iterm2"
        case .ghostty: return "com.mitchellh.ghostty"
        }
    }
}

enum ClaudeLauncher {
    /// Automatic means: the first of these that is already running, else Terminal.
    private static let preference: [ClaudeHome] = [.vscode, .cursor, .iterm, .ghostty]

    static func open() {
        var home = Settings.shared.claudeHome
        if home == .auto {
            let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
            home = preference.first { running.contains($0.bundleID ?? "") } ?? .terminal
        }
        // Single quotes keep a folder name with spaces in one piece.
        let folder = Settings.shared.claudeFolder.replacingOccurrences(of: "'", with: "'\\''")
        let command = folder.isEmpty ? "claude" : "cd '\(folder)' && claude"
        Log.write("new claude session in \(home.rawValue)")

        switch home {
        case .terminal, .auto:
            let script = command.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
            Shell.appleScript("tell application \"Terminal\"", "activate", "do script \"\(script)\"", "end tell")
        case .vscode, .cursor:
            // A new terminal tab in the editor's front window. ⌃⇧` is the editor's own "new
            // terminal" key. A window with several project folders first asks which one to start
            // in; Return takes the first, and the cd then goes to the folder you chose anyway.
            // With one folder there is no question and the Return is just an empty line.
            typeInto(home, opening: { Keys.press(50, [.maskControl, .maskShift]) }, text: command, confirmFirst: true)
        case .iterm, .ghostty:
            typeInto(home, opening: { Keys.press(45, [.maskCommand]) }, text: command) // ⌘N
        }
    }

    /// Brings the app forward, opens a fresh terminal in it with its own shortcut, then types.
    /// The waits give the app time to come forward and the shell time to start.
    private static func typeInto(_ home: ClaudeHome, opening: @escaping () -> Void, text: String,
                                 confirmFirst: Bool = false) {
        guard let id = home.bundleID,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else {
            Log.write("new claude session: \(home.rawValue) is not installed")
            return
        }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                opening()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                    if confirmFirst { Keys.press(36) }
                    DispatchQueue.main.asyncAfter(deadline: .now() + (confirmFirst ? 1.0 : 0.3)) {
                        Keys.type(text)
                        Keys.press(36) // Return
                    }
                }
            }
        }
    }
}
