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
        PadAction(id: "missionControl", label: "Mission Control", symbol: "rectangle.3.group"),
        PadAction(id: "desktopLeft", label: "Desktop ←", symbol: "arrow.left.to.line"),
        PadAction(id: "desktopRight", label: "Desktop →", symbol: "arrow.right.to.line"),
        PadAction(id: "lock", label: "Lock", symbol: "lock.fill"),
        PadAction(id: "claude", label: "New Claude", symbol: "terminal"),
    ]

    static let defaultSlots = ["notes", "screenshot", "showDesktop", "playPause", "mute"]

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

    static func perform(_ action: PadAction) {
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
            Shell.run("/System/Applications/Mission Control.app/Contents/MacOS/Mission Control", ["1"])
        case "missionControl":
            Shell.run("/System/Applications/Mission Control.app/Contents/MacOS/Mission Control", [])
        case "playPause":
            Keys.media(.playPause)
        case "mute":
            Audio.toggleMute()
        case "desktopLeft":
            Keys.press(123, [.maskControl]) // ⌃←
        case "desktopRight":
            Keys.press(124, [.maskControl]) // ⌃→
        case "lock":
            Keys.press(12, [.maskCommand, .maskControl]) // ⌃⌘Q
        case "claude":
            Shell.appleScript("tell application \"Terminal\"", "activate", "do script \"claude\"", "end tell")
        default:
            break
        }
    }
}
