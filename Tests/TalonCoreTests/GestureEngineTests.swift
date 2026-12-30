import XCTest
@testable import TalonCore

final class GestureEngineTests: XCTestCase {
    private func armed() -> GestureEngine {
        var e = GestureEngine()
        _ = e.setArmed(true)
        return e
    }

    private func touch(_ x: Double, _ y: Double, id: Int = 1) -> [TouchPoint] {
        [TouchPoint(id: id, x: x, y: y)]
    }

    func testZones() {
        let l = ZoneLayout()
        XCTAssertEqual(l.zone(x: 0.5, y: 0.95), .top)
        XCTAssertEqual(l.zone(x: 0.02, y: 0.95), .top) // top owns its corners
        XCTAssertEqual(l.zone(x: 0.02, y: 0.5), .left)
        XCTAssertEqual(l.zone(x: 0.98, y: 0.05), .right) // sliders own the bottom corners
        XCTAssertEqual(l.zone(x: 0.5, y: 0.05), .bottom)
        XCTAssertNil(l.zone(x: 0.5, y: 0.5))
    }

    func testNothingStartsWithoutTheTrigger() {
        var e = GestureEngine()
        XCTAssertEqual(e.frame(touch(0.98, 0.5)), [])
        XCTAssertFalse(e.isTracking)
    }

    func testRightEdgeSlides() {
        var e = armed()
        XCTAssertEqual(e.frame(touch(0.98, 0.5)), [.began(.right)])
        XCTAssertEqual(e.frame(touch(0.98, 0.75)), [.slider(.right, delta: 0.3125)])
        // The finger may wander off the edge once the gesture has started.
        XCTAssertEqual(e.frame(touch(0.7, 0.5)), [.slider(.right, delta: -0.3125)])
        XCTAssertEqual(e.frame([]), [.ended])
    }

    func testFingerAlreadyDownDoesNotStart() {
        var e = GestureEngine()
        _ = e.frame(touch(0.98, 0.5))
        _ = e.setArmed(true)
        XCTAssertEqual(e.frame(touch(0.98, 0.6)), [])
    }

    func testTwoFingersDoNotStart() {
        var e = armed()
        let two = [TouchPoint(id: 1, x: 0.98, y: 0.5), TouchPoint(id: 2, x: 0.9, y: 0.5)]
        XCTAssertEqual(e.frame(two), [])
    }

    func testTopStripFiresOnLift() {
        var e = armed()
        XCTAssertEqual(e.frame(touch(0.1, 0.95)), [.began(.top), .highlight(0)])
        XCTAssertEqual(e.frame(touch(0.3, 0.95)), [.highlight(1)])
        XCTAssertEqual(e.frame(touch(0.35, 0.95)), [])
        XCTAssertEqual(e.frame([]), [.fire(1), .ended])
    }

    func testTopStripCancelsWhenFingerSlidesDown() {
        var e = armed()
        _ = e.frame(touch(0.5, 0.95))
        XCTAssertEqual(e.frame(touch(0.5, 0.3)), [.highlight(nil)])
        XCTAssertEqual(e.frame([]), [.cancelled])
    }

    func testReleasingTriggerCancelsTopButKeepsSlider() {
        var e = armed()
        _ = e.frame(touch(0.5, 0.95))
        XCTAssertEqual(e.setArmed(false), [.cancelled])

        var s = armed()
        _ = s.frame(touch(0.02, 0.5))
        XCTAssertEqual(s.setArmed(false), [.ended])
    }

    func testBottomStrip() {
        var tap = armed()
        _ = tap.frame(touch(0.5, 0.05))
        XCTAssertEqual(tap.frame([]), [.media(.playPause), .ended])

        var left = armed()
        _ = left.frame(touch(0.2, 0.05))
        XCTAssertEqual(left.frame([]), [.media(.previous), .ended])

        var swipe = armed()
        _ = swipe.frame(touch(0.4, 0.05))
        _ = swipe.frame(touch(0.6, 0.05))
        XCTAssertEqual(swipe.frame([]), [.media(.next), .ended])
    }

    func testCenterFlicksOnlyWhenTurnedOn() {
        var off = armed()
        XCTAssertEqual(off.frame(touch(0.5, 0.5)), [])

        var e = armed()
        e.flicksEnabled = true
        XCTAssertEqual(e.frame(touch(0.5, 0.5)), [.began(.center)])
        _ = e.frame(touch(0.2, 0.55))
        XCTAssertEqual(e.frame([]), [.flick(.left), .ended])

        _ = e.frame(touch(0.5, 0.4, id: 2))
        _ = e.frame(touch(0.55, 0.8, id: 2))
        XCTAssertEqual(e.frame([]), [.flick(.up), .ended])

        _ = e.frame(touch(0.5, 0.5, id: 3))
        XCTAssertEqual(e.frame([]), [.cancelled]) // a tap is not a flick
    }

    func testAbandonFiresNothingAndObserveRemembersFingers() {
        var e = armed()
        _ = e.frame(touch(0.5, 0.95))
        XCTAssertEqual(e.abandon(), [.cancelled])
        XCTAssertFalse(e.isTracking)

        // A finger the engine only observed (a feature had it) is not a fresh touch later.
        e.observe(touch(0.98, 0.5, id: 7))
        XCTAssertEqual(e.frame(touch(0.98, 0.6, id: 7)), [])
    }

    func testTriggerFlags() {
        let k = TriggerKey.rightCommand
        XCTAssertTrue(k.isHeld(flags: 0x10_0010))
        XCTAssertFalse(k.isHeld(flags: 0x10_0008)) // left command only
        XCTAssertFalse(k.othersHeld(flags: 0x10_0010))
        XCTAssertTrue(k.othersHeld(flags: 0x10_0010 | 0x02)) // plus shift
    }
}
