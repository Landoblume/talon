/// The key you hold to turn the trackpad edges into controls. Modifier keys only: they can be
/// held without typing anything, and macOS reports left and right ones separately.
public enum TriggerKey: String, CaseIterable, Identifiable {
    case rightCommand, leftCommand, rightOption, leftOption, control, fn

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .rightCommand: return "Right ⌘ Command"
        case .leftCommand: return "Left ⌘ Command"
        case .rightOption: return "Right ⌥ Option"
        case .leftOption: return "Left ⌥ Option"
        case .control: return "⌃ Control"
        case .fn: return "Fn / Globe"
        }
    }

    /// The bits this key sets in a keyboard event's flags (the left/right device bits).
    public var mask: UInt64 {
        switch self {
        case .rightCommand: return 0x10
        case .leftCommand: return 0x08
        case .rightOption: return 0x40
        case .leftOption: return 0x20
        case .control: return 0x01 | 0x2000
        case .fn: return 0x80_0000
        }
    }

    /// Both shifts, controls, options, commands, and fn. Caps lock is left out on purpose.
    static let allModifiers: UInt64 = 0x01 | 0x02 | 0x04 | 0x08 | 0x10 | 0x20 | 0x40 | 0x2000 | 0x80_0000

    public func isHeld(flags: UInt64) -> Bool { flags & mask != 0 }

    /// True when any other modifier is down too, which means a normal shortcut is coming.
    public func othersHeld(flags: UInt64) -> Bool { flags & Self.allModifiers & ~mask != 0 }
}
