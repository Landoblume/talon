/// The last few things copied, newest first. It only ever lives in memory.
public struct ClipHistory {
    public static let limit = 12
    /// Longer copies are not kept: they are rarely pasted twice and cost memory.
    public static let maxLength = 20_000

    public private(set) var items: [String] = []

    public init() {}

    /// Copying something already in the list moves it to the front, so the list stays distinct.
    public mutating func add(_ text: String) {
        guard text.count <= Self.maxLength, text.contains(where: { !$0.isWhitespace }) else { return }
        items.removeAll { $0 == text }
        items.insert(text, at: 0)
        if items.count > Self.limit { items.removeLast(items.count - Self.limit) }
    }

    public mutating func clear() { items = [] }

    /// One line for the list. Very long text keeps its two ends, so the row can still be cut
    /// in the middle without laying out thousands of characters on every step.
    public static func preview(_ text: String) -> String {
        let line = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard line.count > 240 else { return line }
        return "\(line.prefix(120))…\(line.suffix(120))"
    }
}

/// Picks an entry by sliding one finger: down for older, up for newer, lift to choose.
public struct ClipSlide {
    /// Share of the trackpad's height for one entry.
    public static let step = 0.07
    /// Entries on screen at once.
    public static let rows = 8

    public enum Event: Equatable {
        case moved
        case commit(Int)
    }

    public let count: Int
    /// 0 is the newest.
    public private(set) var selected = 0
    private var finger: Int?
    /// Where the finger was at the last step.
    private var anchor = 0.0
    /// Fingers already down when the list opened. Nil until the first frame.
    private var resting: Set<Int>?

    public init(count: Int) {
        self.count = count
    }

    /// The entries on screen, scrolled so the selected one is among them.
    public var visible: Range<Int> {
        let first = max(0, selected - Self.rows + 1)
        return first..<min(count, first + Self.rows)
    }

    public mutating func frame(_ touches: [TouchPoint]) -> Event? {
        let down = Set(touches.map(\.id))
        // A resting finger has to lift before it can choose. The pad reuses ids after a lift.
        resting = resting?.intersection(down) ?? down
        guard count > 0 else { return nil }

        guard let id = finger else {
            if let new = touches.first(where: { resting?.contains($0.id) == false }) {
                finger = new.id
                anchor = new.y
            }
            return nil
        }
        guard let p = touches.first(where: { $0.id == id }) else {
            finger = nil
            return .commit(selected)
        }

        let before = selected
        // At either end the anchor follows the finger, so turning back responds at once.
        while anchor - p.y >= Self.step {
            if selected == count - 1 { anchor = p.y; break }
            selected += 1
            anchor -= Self.step
        }
        while p.y - anchor >= Self.step {
            if selected == 0 { anchor = p.y; break }
            selected -= 1
            anchor += Self.step
        }
        return selected == before ? nil : .moved
    }
}
