/// One finger on the trackpad. x runs 0...1 left to right, y runs 0...1 bottom to top.
public struct TouchPoint: Equatable {
    public let id: Int
    public let x: Double
    public let y: Double
    /// How hard the finger presses, in the trackpad's own units (roughly grams). 0 if unknown.
    public let pressure: Double
    /// How much of the finger touches the glass. A fingertip is about 0.5 to 1.5; a palm is far more.
    public let size: Double

    public init(id: Int, x: Double, y: Double, pressure: Double = 0, size: Double = 0) {
        self.id = id
        self.x = x
        self.y = y
        self.pressure = pressure
        self.size = size
    }
}

public enum Zone: String, Equatable {
    case top, left, right, bottom
    /// The middle of the pad. Only used when window flicks are turned on.
    case center
}

public enum Flick: Equatable {
    case left, right, up, down
}

public enum MediaCommand: Equatable {
    case previous, playPause, next
}

public enum Effect: Equatable {
    case began(Zone)
    /// Change to apply to the slider's 0...1 value.
    case slider(Zone, delta: Double)
    /// The top strip item under the finger, or nil when the finger slid out of the strip.
    case highlight(Int?)
    case fire(Int)
    case media(MediaCommand)
    case flick(Flick)
    case ended
    case cancelled
}

public struct ZoneLayout: Equatable {
    /// Width of the left and right sliders, as a share of the trackpad's width.
    public var side: Double
    /// Height of the top and bottom strips, as a share of the trackpad's height.
    public var strip: Double

    public init(scale: Double = 1) {
        side = 0.12 * scale
        strip = 0.16 * scale
    }

    /// The top strip owns both top corners; the sliders own the bottom corners.
    public func zone(x: Double, y: Double) -> Zone? {
        if y >= 1 - strip { return .top }
        if x <= side { return .left }
        if x >= 1 - side { return .right }
        if y <= strip { return .bottom }
        return nil
    }
}

/// Turns "trigger key held" plus touch frames into effects. It holds no system state.
///
/// A gesture starts only when a single finger lands in a zone while the trigger is held.
/// A finger already resting on the pad, or a second finger, never starts one.
public struct GestureEngine {
    public var layout = ZoneLayout()
    public var actionCount = 5
    /// 1.25 means sliding 80% of the trackpad's height covers the full range.
    public var sliderGain = 1.25
    /// When on, a finger landing in the middle starts a flick gesture.
    public var flicksEnabled = false
    public private(set) var armed = false

    private struct Track {
        var id: Int
        var zone: Zone
        var startX: Double
        var startY: Double
        var lastX: Double
        var lastY: Double
        var highlight: Int?
    }

    private var track: Track?
    private var known: Set<Int> = []

    public init() {}

    public var isTracking: Bool { track != nil }

    public mutating func setArmed(_ on: Bool) -> [Effect] {
        armed = on
        guard !on, let t = track else { return [] }
        track = nil
        // Letting go of the key keeps a slider where it is, and fires nothing.
        return [t.zone == .left || t.zone == .right ? .ended : .cancelled]
    }

    /// Drops the gesture in progress without firing anything. Used when a second finger lands
    /// right after the first: that is a two-finger gesture, not an edge slide.
    public mutating func abandon() -> [Effect] {
        guard track != nil else { return [] }
        track = nil
        return [.cancelled]
    }

    /// Call for frames the engine is not given, so fingers already on the pad are not later
    /// mistaken for a fresh touch.
    public mutating func observe(_ touches: [TouchPoint]) {
        known = Set(touches.map(\.id))
    }

    public mutating func frame(_ touches: [TouchPoint]) -> [Effect] {
        defer { known = Set(touches.map(\.id)) }

        if var t = track {
            guard let p = touches.first(where: { $0.id == t.id }) else {
                track = nil
                return finish(t)
            }
            var out: [Effect] = []
            switch t.zone {
            case .left, .right:
                let delta = (p.y - t.lastY) * sliderGain
                if delta != 0 { out.append(.slider(t.zone, delta: delta)) }
            case .top:
                let h = index(x: p.x, y: p.y)
                if h != t.highlight {
                    t.highlight = h
                    out.append(.highlight(h))
                }
            case .bottom, .center:
                break
            }
            t.lastX = p.x
            t.lastY = p.y
            track = t
            return out
        }

        guard armed, touches.count == 1, let p = touches.first, !known.contains(p.id),
              let zone = layout.zone(x: p.x, y: p.y) ?? (flicksEnabled ? .center : nil) else { return [] }
        var t = Track(id: p.id, zone: zone, startX: p.x, startY: p.y, lastX: p.x, lastY: p.y, highlight: nil)
        var out: [Effect] = [.began(zone)]
        if zone == .top {
            t.highlight = index(x: p.x, y: p.y)
            out.append(.highlight(t.highlight))
        }
        track = t
        return out
    }

    /// Sliding well below the strip clears the highlight, so lifting there cancels.
    private func index(x: Double, y: Double) -> Int? {
        guard actionCount > 0, y >= 1 - layout.strip * 2.5 else { return nil }
        return min(actionCount - 1, max(0, Int(x * Double(actionCount))))
    }

    private func finish(_ t: Track) -> [Effect] {
        switch t.zone {
        case .left, .right:
            return [.ended]
        case .top:
            if let h = t.highlight { return [.fire(h), .ended] }
            return [.cancelled]
        case .bottom:
            let dx = t.lastX - t.startX
            let command: MediaCommand
            if dx > 0.12 {
                command = .next
            } else if dx < -0.12 {
                command = .previous
            } else if t.lastX < 1.0 / 3 {
                command = .previous
            } else if t.lastX > 2.0 / 3 {
                command = .next
            } else {
                command = .playPause
            }
            return [.media(command), .ended]
        case .center:
            let dx = t.lastX - t.startX
            let dy = t.lastY - t.startY
            if abs(dx) > abs(dy), abs(dx) > 0.2 { return [.flick(dx > 0 ? .right : .left), .ended] }
            if abs(dy) > 0.2 { return [.flick(dy > 0 ? .up : .down), .ended] }
            return [.cancelled]
        }
    }
}
