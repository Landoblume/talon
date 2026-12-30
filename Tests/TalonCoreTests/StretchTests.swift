import XCTest
@testable import TalonCore

final class StretchTests: XCTestCase {
    /// Two fingers at grid lines, so the expected rectangle is easy to read.
    private func pair(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> [TouchPoint] {
        [TouchPoint(id: 1, x: x1 / 12, y: y1 / 8), TouchPoint(id: 2, x: x2 / 12, y: y2 / 8)]
    }

    private let half = GridRect(column: 0, row: 0, width: 6, height: 8)

    private func running() -> StretchTracker {
        var t = StretchTracker()
        _ = t.frame(pair(0, 0, 6, 8), at: 0)
        return t
    }

    func testTwoFingersLandingTogetherStart() {
        var t = StretchTracker()
        XCTAssertEqual(t.frame([pair(0, 0, 6, 8)[0]], at: 0), .idle)
        XCTAssertFalse(t.isHolding)
        XCTAssertEqual(t.frame(pair(0, 0, 6, 8), at: 0.25), .preview(half))
        XCTAssertTrue(t.isHolding)
    }

    func testASecondFingerThatComesLateDoesNotStart() {
        var t = StretchTracker()
        _ = t.frame([pair(0, 0, 6, 8)[0]], at: 0)
        XCTAssertEqual(t.frame(pair(0, 0, 6, 8), at: 0.4), .idle)
        XCTAssertEqual(t.frame(pair(0, 0, 6, 8), at: 0.5), .idle)
        XCTAssertFalse(t.isHolding)
    }

    func testThreeFingersNeverStartUntilAllLift() {
        var t = StretchTracker()
        let three = pair(0, 0, 6, 8) + [TouchPoint(id: 3, x: 0.5, y: 0.5)]
        XCTAssertEqual(t.frame(three, at: 0), .idle)
        XCTAssertEqual(t.frame(pair(0, 0, 6, 8), at: 0.05), .idle)
        XCTAssertEqual(t.frame([], at: 0.1), .idle)
        XCTAssertEqual(t.frame(pair(0, 0, 6, 8), at: 0.2), .preview(half))
    }

    func testEdgesSnapToTheGridWhicheverFingerIsWhere() {
        var t = StretchTracker()
        XCTAssertEqual(t.frame(pair(11.8, 0.3, 3.2, 6.7), at: 0),
                       .preview(GridRect(column: 3, row: 0, width: 9, height: 7)))
    }

    func testAnEdgeHoldsUntilClearlyPastHalfway() {
        var t = running()
        XCTAssertEqual(t.frame(pair(0, 0, 6.6, 8), at: 0.1), .preview(half))
        XCTAssertEqual(t.frame(pair(0, 0, 6.7, 8), at: 0.2),
                       .preview(GridRect(column: 0, row: 0, width: 7, height: 8)))
    }

    func testLiftingCommitsWhatShowedShortlyBefore() {
        var t = running()
        _ = t.frame(pair(0, 0, 8, 8), at: 0.2)
        _ = t.frame(pair(0, 0, 8, 8), at: 0.5)
        // The drift of fingers on their way up.
        _ = t.frame(pair(0, 0, 10, 8), at: 0.55)
        XCTAssertEqual(t.frame([pair(0, 0, 10, 8)[0]], at: 0.6),
                       .commit(GridRect(column: 0, row: 0, width: 8, height: 8)))
    }

    func testAChangeOlderThanTheLookbackIsKept() {
        var t = running()
        _ = t.frame(pair(0, 0, 8, 8), at: 0.2)
        _ = t.frame(pair(0, 0, 10, 8), at: 0.3)
        XCTAssertEqual(t.frame([], at: 0.45), .commit(GridRect(column: 0, row: 0, width: 10, height: 8)))
    }

    func testTheOtherFingerIsHeldAfterTheCommit() {
        var t = running()
        let one = [pair(0, 0, 6, 8)[0]]
        XCTAssertEqual(t.frame(one, at: 0.5), .commit(half))
        XCTAssertTrue(t.isHolding)
        XCTAssertEqual(t.frame(pair(0, 0, 6, 8), at: 0.55), .idle)
        XCTAssertEqual(t.frame([], at: 0.6), .idle)
        XCTAssertFalse(t.isHolding)
    }

    func testAQuickTapDoesNothing() {
        var t = running()
        XCTAssertEqual(t.frame([], at: 0.08), .cancelled)
    }

    func testTooSmallIsACancel() {
        for fingers in [pair(0, 0, 1, 8), pair(0, 0, 6, 1)] {
            var t = StretchTracker()
            guard case .preview(let rect) = t.frame(fingers, at: 0) else { return XCTFail("no preview") }
            XCTAssertFalse(rect.isLargeEnough)
            XCTAssertEqual(t.frame([], at: 0.5), .cancelled)
        }
        XCTAssertTrue(GridRect(column: 0, row: 0, width: 2, height: 2).isLargeEnough)
    }

    func testLettingGoOfTheKeyCancels() {
        var t = running()
        XCTAssertEqual(t.cancel(), .cancelled)
        XCTAssertFalse(t.isHolding)
        XCTAssertEqual(t.frame([], at: 1), .idle)
        XCTAssertEqual(t.cancel(), .idle)
    }

    func testAThirdFingerCancels() {
        var t = running()
        let three = pair(0, 0, 6, 8) + [TouchPoint(id: 3, x: 0.5, y: 0.5)]
        XCTAssertEqual(t.frame(three, at: 0.5), .cancelled)
        XCTAssertTrue(t.isHolding)
        XCTAssertEqual(t.frame(pair(0, 0, 6, 8), at: 0.6), .idle)
    }

    func testFrameOnScreen() {
        let area = CGRect(x: 100, y: 50, width: 1200, height: 800)
        XCTAssertEqual(GridRect(column: 6, row: 4, width: 6, height: 4).frame(in: area),
                       CGRect(x: 700, y: 450, width: 600, height: 400))
    }

    func testSizeLabels() {
        XCTAssertEqual(half.sizeLabel, "½ × full")
        XCTAssertEqual(GridRect(column: 0, row: 0, width: 4, height: 4).sizeLabel, "⅓ × ½")
        XCTAssertEqual(GridRect(column: 0, row: 0, width: 7, height: 5).sizeLabel, "7 × 5")
    }
}
