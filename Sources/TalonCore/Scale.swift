import Foundation

/// Turns the first finger's pressure into a weight. The trackpad only reports force while a
/// finger is on it, so the method is: rest one finger lightly, wait for the reading to go
/// still (that is the tare, the finger's own push), then set the object on the pad.
/// The weight is whatever the pressure climbs above the tare.
///
/// It is a party trick. The trackpad's units are rough and the finger's own weight drifts,
/// so the answer is roughly right and not to be trusted for anything that matters.
public struct ScaleReading: Equatable {
    public enum State: Equatable {
        /// No finger on the pad.
        case empty
        /// A finger is down but the reading has not held still long enough yet.
        case settling
        /// The tare is taken; `grams` is live.
        case ready
    }

    /// How many recent frames are averaged. Smooths out jitter without lagging much.
    public static let window = 10
    /// The average must stay within this many units of where the still period began.
    public static let steadyBand = 3.0
    /// How long the average must stay in that band before it counts as the tare.
    public static let settleTime: TimeInterval = 0.6

    public private(set) var state: State = .empty
    /// The resting pressure with the finger on the pad and nothing else. Nil until taken.
    public private(set) var tare: Double?
    /// Whole grams above the tare. Never negative, and 0 until the tare is taken.
    public private(set) var grams = 0

    private var recent: [Double] = []
    /// Where the current still period started, so a drifting reading never settles.
    private var stillAt: Double?
    private var stillSince: TimeInterval = 0

    public init() {}

    /// One frame. `pressure` is the first finger's pressure, or nil when no finger is down.
    /// `time` is in seconds and only needs to increase from frame to frame.
    public mutating func feed(pressure: Double?, at time: TimeInterval) {
        guard let pressure else {
            // Lifting the finger throws the tare away: the pad's resting load changed.
            reset()
            return
        }
        recent.append(pressure)
        if recent.count > Self.window { recent.removeFirst(recent.count - Self.window) }
        let average = recent.reduce(0, +) / Double(recent.count)

        if let tare {
            grams = max(0, Int((average - tare).rounded()))
            state = .ready
            return
        }
        if let anchor = stillAt, abs(average - anchor) <= Self.steadyBand {
            if time - stillSince >= Self.settleTime {
                tare = average
                grams = 0
                state = .ready
            } else {
                state = .settling
            }
        } else {
            // The reading moved, so the still period starts again from here.
            stillAt = average
            stillSince = time
            state = .settling
        }
    }

    private mutating func reset() {
        state = .empty
        tare = nil
        grams = 0
        recent.removeAll()
        stillAt = nil
    }
}
