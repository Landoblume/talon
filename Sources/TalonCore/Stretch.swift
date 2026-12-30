import CoreGraphics
import Foundation

/// A rectangle on the screen's 12 by 8 grid. Columns count from the left, rows from the bottom,
/// the same directions as the trackpad.
public struct GridRect: Equatable {
    public static let columns = 12
    public static let rows = 8

    public let column: Int
    public let row: Int
    public let width: Int
    public let height: Int

    public init(column: Int, row: Int, width: Int, height: Int) {
        self.column = column
        self.row = row
        self.width = width
        self.height = height
    }

    /// Anything narrower or shorter is too small to be a window, and counts as a cancel.
    public var isLargeEnough: Bool { width >= 2 && height >= 2 }

    /// This rectangle inside `area`, with the origin at the bottom left.
    public func frame(in area: CGRect) -> CGRect {
        let w = area.width / CGFloat(Self.columns)
        let h = area.height / CGFloat(Self.rows)
        return CGRect(x: area.minX + CGFloat(column) * w, y: area.minY + CGFloat(row) * h,
                      width: CGFloat(width) * w, height: CGFloat(height) * h)
    }

    /// The size as a share of the screen ("½ × full"), or in grid cells when that reads badly.
    public var sizeLabel: String {
        let across = [2: "⅙", 3: "¼", 4: "⅓", 6: "½", 8: "⅔", 9: "¾", 12: "full"]
        let up = [2: "¼", 4: "½", 6: "¾", 8: "full"]
        if let a = across[width], let u = up[height] { return "\(a) × \(u)" }
        return "\(width) × \(height)"
    }
}

/// Two fingers as opposite corners of a window. Takes touch frames with their times and holds
/// no system state.
public struct StretchTracker {
    public enum State: Equatable {
        case idle
        /// The rectangle under the fingers now. It may be too small to commit.
        case preview(GridRect)
        case commit(GridRect)
        case cancelled
    }

    /// The second finger must land this soon after the first, so a resting finger does not count.
    public static let landingWindow = 0.3
    /// Fingers never lift together and the last frames drift, so the result is read from this
    /// long before the first lift.
    public static let liftLookback = 0.1
    /// How far past the halfway point, in grid cells, a finger must go to move an edge. Without
    /// it a finger resting between two lines would flicker and keep clicking.
    private static let stickiness = 0.15

    private struct Edges: Equatable {
        var left, right, bottom, top: Int
        var rect: GridRect { GridRect(column: left, row: bottom, width: right - left, height: top - bottom) }
    }

    private struct Run {
        var ids: Set<Int>
        var started: TimeInterval
        var edges: Edges
        /// Each change of rectangle, oldest first, kept just far enough back for the lift.
        var history: [(time: TimeInterval, rect: GridRect)]
    }

    private var run: Run?
    private var landed: [Int: TimeInterval] = [:]
    /// Finished, but fingers are still down. They are held so they do not start something else.
    private var spent = false
    /// Three or more fingers have been down. Nothing starts until they have all lifted.
    private var crowded = false

    public init() {}

    /// True while the fingers belong to the stretch.
    public var isHolding: Bool { run != nil || spent }

    public mutating func frame(_ touches: [TouchPoint], at time: TimeInterval) -> State {
        if touches.isEmpty {
            spent = false
            crowded = false
        }
        var seen: [Int: TimeInterval] = [:]
        for touch in touches { seen[touch.id] = landed[touch.id] ?? time }
        landed = seen

        if let current = run { return advance(current, touches, time) }
        if touches.count > 2 { crowded = true }
        guard !spent, !crowded, touches.count == 2 else { return .idle }
        let times = Array(seen.values)
        guard abs(times[0] - times[1]) <= Self.landingWindow else { return .idle }

        let edges = snap(touches, from: nil)
        run = Run(ids: Set(touches.map(\.id)), started: time, edges: edges, history: [(time, edges.rect)])
        return .preview(edges.rect)
    }

    /// The trigger key came up, or the feature was switched off.
    public mutating func cancel() -> State {
        let wasRunning = run != nil
        run = nil
        landed = [:]
        spent = false
        crowded = false
        return wasRunning ? .cancelled : .idle
    }

    private mutating func advance(_ current: Run, _ touches: [TouchPoint], _ time: TimeInterval) -> State {
        var next = current
        let pair = touches.filter { next.ids.contains($0.id) }

        if pair.count < 2 {
            run = nil
            spent = !touches.isEmpty
            // Down and up again in an instant is a tap, not a stretch.
            guard time - next.started >= Self.liftLookback,
                  let rect = next.history.last(where: { $0.time <= time - Self.liftLookback })?.rect,
                  rect.isLargeEnough else { return .cancelled }
            return .commit(rect)
        }
        if touches.count > 2 {
            run = nil
            spent = true
            crowded = true
            return .cancelled
        }

        next.edges = snap(pair, from: next.edges)
        let rect = next.edges.rect
        if rect != next.history.last?.rect { next.history.append((time, rect)) }
        // Keep one entry from before the lookback: it is what was showing back then.
        while next.history.count > 1, next.history[1].time <= time - Self.liftLookback {
            next.history.removeFirst()
        }
        run = next
        return .preview(rect)
    }

    private func snap(_ pair: [TouchPoint], from old: Edges?) -> Edges {
        func line(_ value: Double, _ count: Int, _ previous: Int?) -> Int {
            let cells = min(1, max(0, value)) * Double(count)
            if let previous, abs(cells - Double(previous)) <= 0.5 + Self.stickiness { return previous }
            return Int(cells.rounded())
        }
        let xs = pair.map(\.x)
        let ys = pair.map(\.y)
        return Edges(left: line(xs.min() ?? 0, GridRect.columns, old?.left),
                     right: line(xs.max() ?? 0, GridRect.columns, old?.right),
                     bottom: line(ys.min() ?? 0, GridRect.rows, old?.bottom),
                     top: line(ys.max() ?? 0, GridRect.rows, old?.top))
    }
}
