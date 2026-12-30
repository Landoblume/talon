import CoreGraphics
import Foundation

/// A point of pen ink, in canvas points with the origin at the bottom left, like the trackpad.
public struct InkPoint: Equatable {
    public var x: Double
    public var y: Double
    /// How wide the line is here.
    public var width: Double

    public init(x: Double, y: Double, width: Double) {
        self.x = x
        self.y = y
        self.width = width
    }
}

/// How pressing on the pad turns into line width.
public enum InkPen {
    public static let minWidth = 1.5
    public static let maxWidth = 6.0
    /// Used when the trackpad does not report pressure.
    public static let unknownWidth = 3.0
    /// The pressures (roughly grams) that count as a light touch and as pressed hard.
    static let lightPressure = 30.0
    static let hardPressure = 250.0
    /// How far the width moves towards a new pressure at each sample. Lower is steadier.
    static let follow = 0.25

    public static func width(pressure: Double) -> Double {
        guard pressure > 0 else { return unknownWidth }
        let share = min(1, max(0, (pressure - lightPressure) / (hardPressure - lightPressure)))
        return minWidth + share * (maxWidth - minWidth)
    }

    /// Eases from the last width, because raw pressure jumps from one frame to the next.
    public static func smoothed(from previous: Double, pressure: Double) -> Double {
        previous + (width(pressure: pressure) - previous) * follow
    }
}

/// One finger contact, from touching down to lifting.
public struct InkStroke: Equatable {
    public private(set) var points: [InkPoint] = []
    /// Movements shorter than this are a resting finger shaking, not writing.
    static let minStep = 0.8

    public init() {}

    public mutating func add(x: Double, y: Double, pressure: Double) {
        guard let last = points.last else {
            points.append(InkPoint(x: x, y: y, width: InkPen.width(pressure: pressure)))
            return
        }
        guard hypot(x - last.x, y - last.y) >= Self.minStep else { return }
        points.append(InkPoint(x: x, y: y, width: InkPen.smoothed(from: last.width, pressure: pressure)))
    }

    /// The line to draw. Each recorded point bends a curve that runs between the midpoints of
    /// its neighbours, so corners come out round like pen ink instead of a chain of straight bits.
    public func path(samplesPerCurve: Int = 8) -> [InkPoint] {
        guard points.count > 2, let first = points.first, let last = points.last else { return points }
        func mid(_ a: InkPoint, _ b: InkPoint) -> InkPoint {
            InkPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2, width: (a.width + b.width) / 2)
        }
        let steps = max(1, samplesPerCurve)
        // Straight from the start to the first midpoint, so the line begins where the finger did.
        var out = [first, mid(first, points[1])]
        for i in 1..<(points.count - 1) {
            let a = mid(points[i - 1], points[i])
            let control = points[i]
            let b = mid(points[i], points[i + 1])
            for step in 1...steps {
                let t = Double(step) / Double(steps)
                let u = 1 - t
                out.append(InkPoint(x: u * u * a.x + 2 * u * t * control.x + t * t * b.x,
                                    y: u * u * a.y + 2 * u * t * control.y + t * t * b.y,
                                    width: u * u * a.width + 2 * u * t * control.width + t * t * b.width))
            }
        }
        out.append(last)
        return out
    }
}

/// The drawing made from touch frames. The whole trackpad maps onto the whole canvas.
public struct InkDrawing {
    public let width: Double
    public let height: Double
    public private(set) var strokes: [InkStroke] = []

    /// Which stroke each finger on the pad is drawing.
    private var live: [Int: Int] = [:]
    /// Fingers that must lift before they can draw.
    private var ignored: Set<Int> = []
    private var started = false

    /// This many fingers at once wipes the canvas.
    public static let clearFingers = 3

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }

    public var isEmpty: Bool { strokes.isEmpty }

    public mutating func frame(_ touches: [TouchPoint]) {
        let present = Set(touches.map(\.id))
        // A finger already resting on the pad when drawing begins is not writing.
        if !started {
            started = true
            ignored = present
        }
        ignored.formIntersection(present)
        live = live.filter { present.contains($0.key) }

        if touches.count >= Self.clearFingers {
            clear()
            // The fingers lift one at a time, and the last ones must not leave marks.
            ignored = present
            return
        }
        for touch in touches where !ignored.contains(touch.id) {
            let index: Int
            if let known = live[touch.id] {
                index = known
            } else {
                index = strokes.count
                strokes.append(InkStroke())
                live[touch.id] = index
            }
            strokes[index].add(x: touch.x * width, y: touch.y * height, pressure: touch.pressure)
        }
    }

    public mutating func clear() {
        strokes = []
        live = [:]
    }

    /// The smallest rectangle holding all the ink, line width included, grown by `margin`.
    /// Nil when nothing has been drawn.
    public func bounds(margin: Double = 0) -> CGRect? {
        var box: CGRect?
        for stroke in strokes {
            for p in stroke.path() {
                let r = p.width / 2
                let dot = CGRect(x: p.x - r, y: p.y - r, width: p.width, height: p.width)
                box = box?.union(dot) ?? dot
            }
        }
        return box?.insetBy(dx: -margin, dy: -margin)
    }
}
