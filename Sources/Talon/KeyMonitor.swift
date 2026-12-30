import CoreGraphics
import Foundation
import TalonCore

/// Marks key events Talon posts itself, so they are not mistaken for the user typing.
let talonEventMarker: Int64 = 0x7A10_4E

/// Watches the keyboard for the trigger key and, during a gesture, holds back pointer events
/// so the cursor does not click or scroll. Needs the Accessibility permission.
final class KeyMonitor {
    var trigger: TriggerKey = .rightCommand
    /// Called on the main thread when the trigger becomes held alone, or stops being so.
    var onArmedChange: ((Bool) -> Void)?
    var shouldHoldPointer: (() -> Bool)?
    /// Called when the pointer moves while the trigger is held: a finger is probably on the pad.
    var onPointerWhileArmed: (() -> Void)?

    private(set) var armed = false
    /// Set when another key joins the trigger: it is a normal shortcut until the trigger is let go.
    private var spoiled = false
    private var tap: CFMachPort?

    var isRunning: Bool { tap != nil }

    func start() -> Bool {
        if tap != nil { return true }
        let types: [CGEventType] = [.flagsChanged, .keyDown, .mouseMoved, .leftMouseDown, .leftMouseUp,
                                    .leftMouseDragged, .rightMouseDown, .rightMouseUp, .scrollWheel]
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << CGEventMask($1.rawValue)) }
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                           options: .defaultTap, eventsOfInterest: mask,
                                           callback: tapCallback,
                                           userInfo: Unmanaged.passUnretained(self).toOpaque()) else {
            return false
        }
        tap = port
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        return true
    }

    func reset() {
        spoiled = false
        setArmed(false)
    }

    /// Returns false to drop the event.
    fileprivate func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return true
        case .flagsChanged:
            let flags = event.flags.rawValue
            let held = trigger.isHeld(flags: flags)
            if !held {
                spoiled = false
            } else if trigger.othersHeld(flags: flags) {
                spoiled = true
            }
            setArmed(held && !spoiled)
            return true
        case .keyDown:
            if event.getIntegerValueField(.eventSourceUserData) == talonEventMarker { return true }
            if trigger.isHeld(flags: event.flags.rawValue) {
                spoiled = true
                setArmed(false)
            }
            return true
        default:
            if armed { onPointerWhileArmed?() }
            return !(shouldHoldPointer?() ?? false)
        }
    }

    private func setArmed(_ on: Bool) {
        guard on != armed else { return }
        armed = on
        onArmedChange?(on)
    }
}

private let tapCallback: CGEventTapCallBack = { _, type, event, info in
    guard let info else { return Unmanaged.passUnretained(event) }
    let monitor = Unmanaged<KeyMonitor>.fromOpaque(info).takeUnretainedValue()
    return monitor.handle(type, event) ? Unmanaged.passUnretained(event) : nil
}
