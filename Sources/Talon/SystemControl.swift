import AppKit
import CoreAudio
import TalonCore

/// Volume and mute of the current output device.
enum Audio {
    private static func outputDevice() -> AudioDeviceID? { device(input: false) }

    private static func device(input: Bool) -> AudioDeviceID? {
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let selector = input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice
        var address = AudioObjectPropertyAddress(mSelector: selector,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id)
        return status == noErr && id != 0 ? id : nil
    }

    /// 'vmvc', the device's overall volume, the one the volume keys move.
    private static var volumeAddress = AudioObjectPropertyAddress(mSelector: 0x766D_7663,
                                                                  mScope: kAudioDevicePropertyScopeOutput,
                                                                  mElement: kAudioObjectPropertyElementMain)

    static func volume() -> Double? {
        guard let device = outputDevice() else { return nil }
        var value = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectGetPropertyData(device, &volumeAddress, 0, nil, &size, &value) == noErr else { return nil }
        return Double(value)
    }

    static func setVolume(_ value: Double) {
        guard let device = outputDevice() else { return }
        var v = Float32(min(1, max(0, value)))
        AudioObjectSetPropertyData(device, &volumeAddress, 0, nil, UInt32(MemoryLayout<Float32>.size), &v)
    }

    /// The speakers, or with `input` the microphone.
    static func toggleMute(input: Bool) {
        guard let device = device(input: input) else { return }
        var muteAddress = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute,
                                                     mScope: input ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput,
                                                     mElement: kAudioObjectPropertyElementMain)
        var muted = UInt32(0)
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(device, &muteAddress, 0, nil, &size, &muted) == noErr else { return }
        muted = muted == 0 ? 1 : 0
        AudioObjectSetPropertyData(device, &muteAddress, 0, nil, size, &muted)
    }
}

/// Brightness of the built-in display, through the private DisplayServices framework.
/// External monitors are not covered: they need DDC, which is a separate piece of work.
enum Brightness {
    private typealias Getter = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Setter = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private static let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
    private static let getter: Getter? = symbol("DisplayServicesGetBrightness")
    private static let setter: Setter? = symbol("DisplayServicesSetBrightness")

    private static func symbol<T>(_ name: String) -> T? {
        guard let handle, let sym = dlsym(handle, name) else { return nil }
        return unsafeBitCast(sym, to: T.self)
    }

    static func get() -> Double? {
        guard let getter else { return nil }
        var value: Float = 0
        return getter(CGMainDisplayID(), &value) == 0 ? Double(value) : nil
    }

    static func set(_ value: Double) {
        _ = setter?(CGMainDisplayID(), Float(min(1, max(0, value))))
    }
}

enum Keys {
    /// Presses a key with exactly these modifiers, whatever the user is holding.
    static func press(_ code: CGKeyCode, _ flags: CGEventFlags = []) {
        let source = CGEventSource(stateID: .privateState)
        for down in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { continue }
            event.flags = flags
            event.setIntegerValueField(.eventSourceUserData, value: talonEventMarker)
            event.post(tap: .cghidEventTap)
        }
    }

    /// The keyboard's media keys: 16 play/pause, 17 next, 18 previous.
    static func media(_ command: MediaCommand) {
        let key: Int
        switch command {
        case .playPause: key = 16
        case .next: key = 17
        case .previous: key = 18
        }
        for down in [true, false] {
            let state = down ? 0xA : 0xB
            let event = NSEvent.otherEvent(with: .systemDefined, location: .zero,
                                           modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)),
                                           timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                                           data1: (key << 16) | (state << 8), data2: -1)
            event?.cgEvent?.post(tap: .cghidEventTap)
        }
    }
}

enum Shell {
    @discardableResult
    static func run(_ launchPath: String, _ arguments: [String]) -> Process? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launchPath)
        process.arguments = arguments
        do { try process.run() } catch { return nil }
        return process
    }

    static func appleScript(_ lines: String...) {
        run("/usr/bin/osascript", lines.flatMap { ["-e", $0] })
    }

    /// A login shell, so the command sees the same PATH as a terminal (claude, gh, sf...).
    static func command(_ text: String) {
        run("/bin/zsh", ["-lc", text])
    }
}

enum Haptics {
    /// A light click in the trackpad. Felt only while a finger is on it.
    static func tick() {
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
    }

    /// Three firmer clicks, for "something needs you".
    static func nudge() {
        for i in 0..<3 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.12) {
                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
            }
        }
    }
}
