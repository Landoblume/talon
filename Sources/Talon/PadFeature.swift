import AppKit
import SwiftUI
import TalonCore

/// A self-contained Talon feature. Each one lives in its own file, is listed in
/// `FeatureRegistry.all`, and gets a switch in Settings without touching any other file.
///
/// How frames reach a feature, while the trigger key is held:
/// - A feature whose `isExclusive` is true gets every frame first, and nothing else runs.
/// - Otherwise the edge zones get the frame. If no edge gesture is running, features are
///   offered the frame in registry order; the first to return true owns the fingers until it
///   returns false. While a feature owns them the pointer is held still.
protocol PadFeature: AnyObject {
    /// Short, stable, lowercase. Used as the settings key and as the prefix of its action ids.
    var id: String { get }
    /// Name shown in Settings.
    var title: String { get }
    /// One or two plain sentences for Settings: what you do and what you get.
    var blurb: String { get }
    var onByDefault: Bool { get }

    /// Actions this feature adds to the top strip pickers. Ids must start with "<id>.".
    var actions: [PadAction] { get }
    /// Runs one of `actions`.
    func perform(_ actionID: String)

    /// Called once at launch if the feature is on, and again when it is switched on.
    func start()
    /// Called when the feature is switched off, and at quit.
    func stop()

    /// The trigger key went down alone, or came up. On release, finish or cancel.
    func armedChanged(_ armed: Bool)
    /// A touch frame while the key is held. Return true to own the fingers.
    func touches(_ touches: [TouchPoint]) -> Bool
    /// True while the feature has taken over the whole pad (for example, drawing).
    var isExclusive: Bool { get }
}

extension PadFeature {
    var onByDefault: Bool { true }
    var actions: [PadAction] { [] }
    func perform(_ actionID: String) {}
    func start() {}
    func stop() {}
    func armedChanged(_ armed: Bool) {}
    func touches(_ touches: [TouchPoint]) -> Bool { false }
    var isExclusive: Bool { false }
}

enum FeatureRegistry {
    /// Every feature, in the order they are offered touches. Add new ones here.
    static let all: [PadFeature] = [
        ClaudeFeature(),
        StretchFeature(),
        ClipboardFeature(),
        InkFeature(),
        ShortcutsFeature(),
        ScaleFeature(),
    ]

    static func isOn(_ feature: PadFeature) -> Bool {
        UserDefaults.standard.object(forKey: "feature." + feature.id) as? Bool ?? feature.onByDefault
    }

    static func setOn(_ feature: PadFeature, _ on: Bool) {
        UserDefaults.standard.set(on, forKey: "feature." + feature.id)
        on ? feature.start() : feature.stop()
    }

    static var active: [PadFeature] { all.filter(isOn) }

    static var actions: [PadAction] { active.flatMap(\.actions) }

    /// Runs a feature's action. False if no active feature owns the id.
    static func perform(_ actionID: String) -> Bool {
        guard let feature = active.first(where: { actionID.hasPrefix($0.id + ".") }) else { return false }
        feature.perform(actionID)
        return true
    }
}

/// A see-through panel for a feature's own on-screen drawing. It never takes clicks or focus,
/// and shows on every desktop and over full-screen apps.
final class OverlayPanel<Content: View> {
    private let panel: NSPanel

    init(size: NSSize, @ViewBuilder content: () -> Content) {
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.contentView = NSHostingView(rootView: content())
    }

    var isVisible: Bool { panel.isVisible }

    /// The screen the pointer is on.
    static var screen: NSScreen? {
        NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
    }

    /// Shows the panel with this frame, in AppKit screen coordinates (origin bottom left).
    func show(frame: NSRect) {
        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
    }

    /// Shows the panel at its own size, centered on the pointer's screen, `above` points up from the bottom.
    func showCentered(above: CGFloat = 400) {
        guard let area = Self.screen?.visibleFrame else { return }
        let size = panel.frame.size
        show(frame: NSRect(x: area.midX - size.width / 2, y: area.minY + above, width: size.width, height: size.height))
    }

    func hide() { panel.orderOut(nil) }
}
