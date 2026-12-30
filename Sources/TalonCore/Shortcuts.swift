/// The keyboard shortcut cheat sheet: plain data, so adding a line is a one-line change.
public struct ShortcutPage: Equatable, Identifiable {
    public let id: String
    public let title: String
    /// Keys, then what they do.
    public let rows: [(keys: String, does: String)]

    public static func == (a: ShortcutPage, b: ShortcutPage) -> Bool { a.id == b.id }
}

public enum ShortcutSheet {
    public static let pages: [ShortcutPage] = [
        ShortcutPage(id: "general", title: "Everywhere", rows: [
            ("⌘ Space", "Spotlight search"),
            ("⌘ Tab", "Switch apps"),
            ("⌘ `", "Switch windows of this app"),
            ("⌘ Q", "Quit the app"),
            ("⌘ W", "Close the window or tab"),
            ("⌘ H", "Hide the app"),
            ("⌥ ⌘ H", "Hide every other app"),
            ("⌘ M", "Minimize the window"),
            ("⌘ ,", "The app's settings"),
            ("⌘ Z   ⇧ ⌘ Z", "Undo, redo"),
            ("⌥ ⌘ Esc", "Force quit an app"),
            ("⌃ ⌘ Q", "Lock the screen"),
            ("⌃ ⌘ Space", "Emoji and symbols (⌘ ⌥ ⌃ ⇧ live here)"),
            ("⌘ ⇧ /", "Search this app's menus"),
        ]),
        ShortcutPage(id: "screenshots", title: "Screenshots", rows: [
            ("⇧ ⌘ 3", "The whole screen"),
            ("⇧ ⌘ 4", "Drag an area"),
            ("⇧ ⌘ 4, then Space", "One window"),
            ("⇧ ⌘ 5", "Screenshot and recording tools"),
            ("Add ⌃ to any of them", "Copy to the clipboard, no file"),
            ("Space while dragging", "Move the area"),
            ("Esc", "Cancel"),
        ]),
        ShortcutPage(id: "windows", title: "Windows and desktops", rows: [
            ("⌃ ↑", "Mission Control"),
            ("⌃ ↓", "This app's windows"),
            ("⌃ ←   ⌃ →", "Previous, next desktop"),
            ("⌃ ⌘ F", "Full screen on and off"),
            ("fn ⌃ ←   fn ⌃ →", "Tile to the left or right half"),
            ("fn ⌃ ↑   fn ⌃ ↓", "Tile to the top or bottom half"),
            ("fn ⌃ F", "Fill the screen"),
            ("fn ⌃ C", "Center the window"),
            ("fn ⌃ R", "Back to its last size"),
            ("fn F11", "Show the desktop"),
        ]),
        ShortcutPage(id: "text", title: "Text", rows: [
            ("⌥ ←   ⌥ →", "Jump a word"),
            ("⌘ ←   ⌘ →", "Start, end of the line"),
            ("⌘ ↑   ⌘ ↓", "Start, end of the document"),
            ("Add ⇧ to any of them", "Select as you go"),
            ("⌥ ⌫", "Delete the word before"),
            ("⌘ ⌫", "Delete back to the line start"),
            ("fn ⌫", "Delete forward"),
            ("⌃ K", "Delete to the end of the line"),
            ("⌥ ⇧ ⌘ V", "Paste without formatting"),
            ("⌘ A", "Select all"),
            ("⌘ F   ⌘ G", "Find, find next"),
        ]),
        ShortcutPage(id: "finder", title: "Finder", rows: [
            ("Space", "Quick Look"),
            ("Return", "Rename"),
            ("⌘ ↓   ⌘ ↑", "Open, go up a folder"),
            ("⇧ ⌘ N", "New folder"),
            ("⌘ D", "Duplicate"),
            ("⌘ C, then ⌥ ⌘ V", "Move a file (cut and paste)"),
            ("⌥ ⌘ C", "Copy the file's path"),
            ("⌘ ⌫", "Move to the Trash"),
            ("⌘ I", "Get Info"),
            ("⇧ ⌘ G", "Go to a folder by typing its path"),
            ("⇧ ⌘ .", "Show hidden files"),
            ("⌘ 1 to ⌘ 4", "Icons, list, columns, gallery"),
        ]),
        ShortcutPage(id: "browser", title: "Browser", rows: [
            ("⌘ T", "New tab"),
            ("⇧ ⌘ T", "Reopen the tab you just closed"),
            ("⌘ L", "Jump to the address bar"),
            ("⌘ R", "Reload"),
            ("⌃ Tab   ⌃ ⇧ Tab", "Next, previous tab"),
            ("⌘ 1 to ⌘ 9", "Go to that tab"),
            ("⌘ [   ⌘ ]", "Back, forward"),
            ("⌘ +   ⌘ −   ⌘ 0", "Zoom in, out, reset"),
            ("⌘ F", "Find on the page"),
            ("⌥ ⌘ I", "Developer tools"),
        ]),
        ShortcutPage(id: "claude", title: "Claude Code", rows: [
            ("Esc", "Interrupt Claude"),
            ("Esc Esc", "Rewind to an earlier point"),
            ("⇧ Tab", "Switch mode"),
            ("\\ then Return", "New line without sending"),
            ("/", "Commands"),
            ("@", "Mention a file"),
            ("!", "Run a shell command"),
            ("⌃ R", "Search your earlier prompts"),
            ("⌃ C", "Cancel what you typed"),
            ("⌃ D", "Exit"),
        ]),
        ShortcutPage(id: "talon", title: "Talon (hold the key)", rows: [
            ("Right edge", "Volume"),
            ("Left edge", "Brightness"),
            ("Bottom edge", "Previous, play or pause, next"),
            ("Top edge", "Your strip: slide, lift to pick"),
            ("Two fingers", "Stretch the window to that rectangle"),
            ("Any other key", "Cancels Talon: it is a normal shortcut"),
        ]),
    ]

    /// The page to open on for the app in front, so the sheet starts where you are.
    public static func startPage(forBundleID id: String?) -> Int {
        let id = (id ?? "").lowercased()
        let wanted: String
        if ["terminal", "iterm", "ghostty", "warp", "vscode", "cursor"].contains(where: id.contains) {
            wanted = "claude"
        } else if id.contains("finder") {
            wanted = "finder"
        } else if ["safari", "chrome", "firefox", "edgemac", "arc", "brave"].contains(where: id.contains) {
            wanted = "browser"
        } else {
            wanted = "general"
        }
        return pages.firstIndex { $0.id == wanted } ?? 0
    }
}

/// Flips pages as a finger slides sideways: each `step` of pad width is one page, counted from
/// where the finger landed. A new touch starts counting again from the page then showing.
public struct PageSlide {
    public static let step = 0.16
    public let count: Int
    public private(set) var page: Int

    private var finger: Int?
    private var startX = 0.0
    private var startPage = 0

    public init(count: Int, page: Int) {
        self.count = max(1, count)
        self.page = min(max(0, page), max(0, count - 1))
    }

    /// True when the page changed.
    public mutating func frame(_ touches: [TouchPoint]) -> Bool {
        guard let touch = touches.first(where: { $0.id == finger }) ?? touches.first else {
            finger = nil
            return false
        }
        if touch.id != finger {
            finger = touch.id
            startX = touch.x
            startPage = page
            return false
        }
        // Sliding left brings the next page in from the right, the way scrolling does.
        let moved = Int(((startX - touch.x) / Self.step).rounded(.towardZero))
        let next = min(count - 1, max(0, startPage + moved))
        guard next != page else { return false }
        page = next
        return true
    }
}
