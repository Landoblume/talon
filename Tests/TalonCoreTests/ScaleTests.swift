import XCTest
@testable import TalonCore

final class ScaleTests: XCTestCase {
    /// Feeds `count` frames of one pressure, 0.1 s apart, starting at `start`. Returns the next time.
    @discardableResult
    private func hold(_ reading: inout ScaleReading, _ pressure: Double, frames: Int, from start: TimeInterval) -> TimeInterval {
        var t = start
        for _ in 0..<frames {
            reading.feed(pressure: pressure, at: t)
            t += 0.1
        }
        return t
    }

    func testNoFingerIsEmpty() {
        var reading = ScaleReading()
        reading.feed(pressure: nil, at: 0)
        XCTAssertEqual(reading.state, .empty)
        XCTAssertNil(reading.tare)
        XCTAssertEqual(reading.grams, 0)
    }

    func testFingerSettlesThenReadyAfterStillForSettleTime() {
        var reading = ScaleReading()
        reading.feed(pressure: 100, at: 0)
        XCTAssertEqual(reading.state, .settling)
        // Still for 0.5 s is not enough.
        for i in 1...5 {
            reading.feed(pressure: 100, at: Double(i) / 10)
        }
        XCTAssertEqual(reading.state, .settling)
        XCTAssertNil(reading.tare)
        // At 0.6 s it has been still long enough.
        reading.feed(pressure: 100, at: 0.6)
        XCTAssertEqual(reading.state, .ready)
        XCTAssertEqual(reading.tare ?? -1, 100, accuracy: 0.001)
        XCTAssertEqual(reading.grams, 0)
    }

    func testPressureThatKeepsMovingNeverSettles() {
        var reading = ScaleReading()
        for i in 0..<30 {
            reading.feed(pressure: Double(i) * 5, at: Double(i) / 10)
        }
        XCTAssertEqual(reading.state, .settling)
        XCTAssertNil(reading.tare)
    }

    func testWeightAddedAfterTareIsReported() {
        var reading = ScaleReading()
        let t = hold(&reading, 40, frames: 12, from: 0)
        XCTAssertEqual(reading.state, .ready)
        hold(&reading, 240, frames: 12, from: t)
        XCTAssertEqual(reading.state, .ready)
        XCTAssertEqual(reading.tare ?? -1, 40, accuracy: 0.001)
        XCTAssertEqual(reading.grams, 200)
    }

    func testRoundsToWholeGramsAndNeverGoesNegative() {
        var reading = ScaleReading()
        let t = hold(&reading, 40, frames: 12, from: 0)
        hold(&reading, 100.6, frames: 12, from: t)
        XCTAssertEqual(reading.grams, 61)

        var lighter = ScaleReading()
        let u = hold(&lighter, 100, frames: 12, from: 0)
        hold(&lighter, 80, frames: 12, from: u)
        XCTAssertEqual(lighter.grams, 0)
    }

    func testLiftingTheFingerResetsTheTare() {
        var reading = ScaleReading()
        let t = hold(&reading, 40, frames: 12, from: 0)
        XCTAssertEqual(reading.state, .ready)
        reading.feed(pressure: nil, at: t)
        XCTAssertEqual(reading.state, .empty)
        XCTAssertNil(reading.tare)
        XCTAssertEqual(reading.grams, 0)
        // A new finger starts a fresh settle, not an instant tare.
        reading.feed(pressure: 40, at: t + 0.1)
        XCTAssertEqual(reading.state, .settling)
    }
}
