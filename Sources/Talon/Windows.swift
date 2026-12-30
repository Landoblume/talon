import AppKit
import ApplicationServices

/// Moves the front app's focused window. Uses the same Accessibility permission as the key watcher.
enum Windows {
    enum Snap { case left, right, full, center }

    static func snap(_ snap: Snap) {
        guard let app = NSWorkspace.shared.frontmostApplication else { return }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXFocusedWindowAttribute as CFString, &ref) == .success,
              let ref, CFGetTypeID(ref) == AXUIElementGetTypeID() else { return }
        let window = ref as! AXUIElement

        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        guard let visible = screen?.visibleFrame, let primary = NSScreen.screens.first else { return }
        var frame = visible
        switch snap {
        case .left: frame.size.width = visible.width / 2
        case .right:
            frame.size.width = visible.width / 2
            frame.origin.x = visible.midX
        case .full: break
        case .center: frame = visible.insetBy(dx: visible.width * 0.15, dy: visible.height * 0.1)
        }
        setFrame(frame, of: window)
    }

    /// Moves and sizes the front app's focused window. `frame` is in AppKit screen coordinates
    /// (origin at the bottom left of the main screen). False if there is no such window.
    @discardableResult
    static func setFrontWindowFrame(_ frame: NSRect) -> Bool {
        guard let app = NSWorkspace.shared.frontmostApplication else { return false }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXFocusedWindowAttribute as CFString, &ref) == .success,
              let ref, CFGetTypeID(ref) == AXUIElementGetTypeID() else { return false }
        setFrame(frame, of: ref as! AXUIElement)
        return true
    }

    private static func setFrame(_ frame: NSRect, of window: AXUIElement) {
        guard let primary = NSScreen.screens.first else { return }
        // Accessibility measures from the top left of the main screen; AppKit from the bottom left.
        var origin = CGPoint(x: frame.minX, y: primary.frame.height - frame.maxY)
        var size = frame.size
        guard let position = AXValueCreate(.cgPoint, &origin), let extent = AXValueCreate(.cgSize, &size) else { return }
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, position)
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, extent)
        // Again, for windows that limit their size by where they are.
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, position)
    }
}
