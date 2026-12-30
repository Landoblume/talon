import XCTest
@testable import TalonCore

final class ClipHistoryTests: XCTestCase {
    private func touch(_ y: Double, id: Int = 1) -> [TouchPoint] {
        [TouchPoint(id: id, x: 0.5, y: y)]
    }

    /// A list of `count` entries with a finger already placed at `y`.
    private func sliding(count: Int, from y: Double) -> ClipSlide {
        var s = ClipSlide(count: count)
        _ = s.frame([])
        _ = s.frame(touch(y))
        return s
    }

    func testNewestFirstAndDistinct() {
        var h = ClipHistory()
        ["a", "b", "a"].forEach { h.add($0) }
        XCTAssertEqual(h.items, ["a", "b"])
        h.clear()
        XCTAssertEqual(h.items, [])
    }

    func testKeepsOnlyTheLastTwelve() {
        var h = ClipHistory()
        (1...20).forEach { h.add("\($0)") }
        XCTAssertEqual(h.items.count, 12)
        XCTAssertEqual(h.items.first, "20")
        XCTAssertEqual(h.items.last, "9")
    }

    func testSkipsEmptyAndHugeText() {
        var h = ClipHistory()
        h.add("")
        h.add(" \n\t")
        h.add(String(repeating: "x", count: 20_001))
        XCTAssertEqual(h.items, [])
        h.add(String(repeating: "x", count: 20_000))
        XCTAssertEqual(h.items.count, 1)
    }

    func testPreviewIsOneShortLine() {
        XCTAssertEqual(ClipHistory.preview("  one\n\n two\tthree "), "one two three")
        let long = ClipHistory.preview("start" + String(repeating: "x", count: 500) + "end")
        XCTAssertEqual(long.count, 241)
        XCTAssertTrue(long.hasPrefix("start"))
        XCTAssertTrue(long.hasSuffix("end"))
    }

    func testSlidingDownPicksOlderAndUpGoesBack() {
        var s = sliding(count: 5, from: 0.8)
        XCTAssertNil(s.frame(touch(0.75)))
        XCTAssertEqual(s.frame(touch(0.72)), .moved)
        XCTAssertEqual(s.selected, 1)
        XCTAssertEqual(s.frame(touch(0.58)), .moved)
        XCTAssertEqual(s.selected, 3)
        XCTAssertEqual(s.frame(touch(0.67)), .moved)
        XCTAssertEqual(s.selected, 2)
        XCTAssertEqual(s.frame([]), .commit(2))
    }

    func testEndsClampAndTurningBackRespondsAtOnce() {
        var s = sliding(count: 3, from: 0.9)
        XCTAssertEqual(s.frame(touch(0.2)), .moved)
        XCTAssertEqual(s.selected, 2)
        XCTAssertEqual(s.frame(touch(0.275)), .moved)
        XCTAssertEqual(s.selected, 1)
        _ = s.frame(touch(0.99))
        XCTAssertEqual(s.selected, 0)
        XCTAssertEqual(s.frame(touch(0.915)), .moved)
        XCTAssertEqual(s.selected, 1)
    }

    func testRestingFingerDoesNotChoose() {
        var s = ClipSlide(count: 3)
        XCTAssertNil(s.frame(touch(0.5, id: 7)))
        XCTAssertNil(s.frame(touch(0.2, id: 7)))
        XCTAssertEqual(s.selected, 0)
        XCTAssertNil(s.frame([]))
        // The same id again is a new finger.
        XCTAssertNil(s.frame(touch(0.5, id: 7)))
        XCTAssertEqual(s.frame([]), .commit(0))
    }

    func testEmptyListNeverCommits() {
        var s = sliding(count: 0, from: 0.5)
        XCTAssertNil(s.frame([]))
    }

    func testListScrollsToKeepTheSelectionVisible() {
        var s = sliding(count: 12, from: 1)
        XCTAssertEqual(s.visible, 0..<8)
        _ = s.frame(touch(0))
        XCTAssertEqual(s.selected, 11)
        XCTAssertEqual(s.visible, 4..<12)
        XCTAssertEqual(ClipSlide(count: 3).visible, 0..<3)
    }
}
