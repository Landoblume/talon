import CMultitouch
import Foundation
import TalonCore

/// Reads raw finger positions from every trackpad through the private MultitouchSupport
/// framework. Frames arrive on a framework thread and are handed to `handler` on the main one.
final class TouchMonitor {
    /// Set once before `start`. Called on the main thread.
    static var handler: (([TouchPoint]) -> Void)?
    /// The trackpad a touch is on. Frames from other trackpads are ignored until it is empty,
    /// so a built-in pad and a Magic Trackpad cannot cancel each other's gesture.
    private static var activeDevice: Int?

    private var list: CFMutableArray?
    private var devices: [MTDeviceRef] = []

    var deviceCount: Int { devices.count }

    /// The id the haptic motor is opened with. Prefers the built-in trackpad.
    var hapticDeviceID: UInt64? {
        let device = devices.first(where: { MTDeviceIsBuiltIn($0) }) ?? devices.first
        guard let device else { return nil }
        var id: UInt64 = 0
        return MTDeviceGetDeviceID(device, &id) == 0 ? id : nil
    }

    func start() {
        guard devices.isEmpty, let list = MTDeviceCreateList()?.takeRetainedValue() else { return }
        self.list = list
        for i in 0..<CFArrayGetCount(list) {
            guard let raw = CFArrayGetValueAtIndex(list, i) else { continue }
            let device = UnsafeMutableRawPointer(mutating: raw)
            MTRegisterContactFrameCallback(device, touchCallback)
            MTDeviceStart(device, 0)
            devices.append(device)
        }
    }

    func stop() {
        devices.forEach { MTDeviceStop($0) }
        devices = []
        list = nil
    }

    /// Starts over with a fresh list of trackpads. The feed goes quiet after the Mac or its
    /// display sleeps, and when a Magic Trackpad connects, and does not come back by itself.
    func restart() {
        stop()
        TouchMonitor.activeDevice = nil
        start()
    }

    fileprivate static func deliver(device: Int, points: [TouchPoint]) {
        if let active = activeDevice, active != device { return }
        activeDevice = points.isEmpty ? nil : device
        handler?(points)
    }
}

private let touchCallback: MTContactCallbackFunction = { device, touches, count, _, _ in
    var points: [TouchPoint] = []
    if let touches, count > 0 {
        for i in 0..<Int(count) {
            let t = touches[i]
            guard t.state == 3 || t.state == 4 else { continue }
            points.append(TouchPoint(id: Int(t.pathIndex),
                                     x: Double(t.normalized.position.x),
                                     y: Double(t.normalized.position.y),
                                     pressure: Double(t.pressure),
                                     size: Double(t.zTotal)))
        }
    }
    let key = Int(bitPattern: device)
    DispatchQueue.main.async { TouchMonitor.deliver(device: key, points: points) }
    return 0
}
