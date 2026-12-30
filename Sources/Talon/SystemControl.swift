import AppKit
import CMultitouch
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

    /// Types text into the front app, one character at a time, as if on the keyboard.
    static func type(_ text: String) {
        let source = CGEventSource(stateID: .privateState)
        for character in text {
            let units = Array(String(character).utf16)
            for down in [true, false] {
                guard let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: down) else { continue }
                event.flags = []
                event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
                event.setIntegerValueField(.eventSourceUserData, value: talonEventMarker)
                event.post(tap: .cghidEventTap)
            }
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

/// Asks the Dock to do what its own hot keys do. A private call; the Mission Control app's
/// command-line arguments stopped doing anything on recent macOS.
enum Dock {
    private typealias Send = @convention(c) (CFString, Int32) -> Void
    private static let send: Send? = {
        guard let handle = dlopen("/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices", RTLD_LAZY),
              let symbol = dlsym(handle, "CoreDockSendNotification") else { return nil }
        return unsafeBitCast(symbol, to: Send.self)
    }()

    /// "com.apple.showdesktop.awake" shows the desktop, "com.apple.expose.awake" opens Mission Control.
    static func send(_ name: String) {
        send?(name as CFString, 0)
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

/// Taps you feel through the trackpad. Uses the trackpad's own motor directly, which has more
/// strengths than the public API and works while another app is in front. Felt only while a
/// finger is on the pad.
enum Haptics {
    enum Tap: Int32 {
        case weakClick = 1, strongClick = 2, buzz = 3, light = 4, medium = 5, firm = 6, softThud = 15, thud = 16
    }

    private static var actuator: CFTypeRef?

    /// Call once the trackpad is known. Without it, taps fall back to the public API.
    static func open(deviceID: UInt64?) {
        guard actuator == nil, let deviceID,
              let made = MTActuatorCreateFromDeviceID(deviceID)?.takeRetainedValue() else { return }
        if MTActuatorOpen(made) == 0 { actuator = made }
        Log.write("haptic motor \(actuator == nil ? "not available, using the public API" : "open")")
    }

    static func close() {
        if let actuator { _ = MTActuatorClose(actuator) }
        actuator = nil
    }

    static func play(_ tap: Tap) {
        if let actuator, MTActuatorActuate(actuator, tap.rawValue, 0, 0, 0) == 0 { return }
        NSHapticFeedbackManager.defaultPerformer.perform(tap == .light ? .levelChange : .generic, performanceTime: .now)
    }

    /// Several taps in a row, `gap` seconds apart.
    static func play(_ taps: [Tap], gap: Double = 0.13) {
        for (i, tap) in taps.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * gap) { play(tap) }
        }
    }

    /// A light click, for each step of a slider or item of a strip.
    static func tick() { play(.light) }

    /// Three firm taps, for "something needs you".
    static func nudge() { play([.firm, .firm, .firm]) }
}
