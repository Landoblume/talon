import XCTest
@testable import TalonCore

final class InkTests: XCTestCase {
    private func finger(_ x: Double, _ y: Double, id: Int = 1, pressure: Double = 100) -> TouchPoint {
        TouchPoint(id: id, x: x, y: y, pressure: pressure)
    }

    private func drawing() -> InkDrawing {
        var d = InkDrawing(width: 640, height: 400)
        d.frame([])
        return d
    }

    func testPressureSetsTheWidth() {
        XCTAssertEqual(InkPen.width(pressure: 10), InkPen.minWidth)
        XCTAssertEqual(InkPen.width(pressure: 400), InkPen.maxWidth)
        XCTAssertEqual(InkPen.width(pressure: 0), InkPen.unknownWidth)
        XCTAssertLessThan(InkPen.width(pressure: 80), InkPen.width(pressure: 180))
    }

    func testWidthEasesTowardsNewPressure() {
        var stroke = InkStroke()
        stroke.add(x: 0, y: 0, pressure: 30)
        stroke.add(x: 10, y: 0, pressure: 250)
        XCTAssertGreaterThan(stroke.points[1].width, InkPen.minWidth)
        XCTAssertLessThan(stroke.points[1].width, InkPen.maxWidth / 2)
    }

    func testShakeIsDropped() {
        var stroke = InkStroke()
        stroke.add(x: 5, y: 5, pressure: 100)
        stroke.add(x: 5.2, y: 5.1, pressure: 100)
        XCTAssertEqual(stroke.points.count, 1)
    }

    func testPathKeepsTheEndsAndRoundsTheCorner() {
        var stroke = InkStroke()
        stroke.add(x: 0, y: 0, pressure: 100)
        stroke.add(x: 100, y: 0, pressure: 100)
        stroke.add(x: 100, y: 100, pressure: 100)
        let path = stroke.path()
        XCTAssertEqual(path.first, stroke.points.first)
        XCTAssertEqual(path.last, stroke.points.last)
        XCTAssertFalse(path.contains { $0.x == 100 && $0.y == 0 })
        XCTAssertGreaterThan(path.count, stroke.points.count)
    }

    func testEachContactIsOneStroke() {
        var d = drawing()
        d.frame([finger(0.1, 0.5)])
        d.frame([finger(0.2, 0.5)])
        d.frame([])
        d.frame([finger(0.5, 0.5)]) // the trackpad may reuse an id after a lift
        XCTAssertEqual(d.strokes.map(\.points.count), [2, 1])
        XCTAssertEqual(d.strokes[0].points[0].x, 64, accuracy: 0.001)
        XCTAssertEqual(d.strokes[0].points[0].y, 200, accuracy: 0.001)
    }

    func testRestingFingerDoesNotDraw() {
        var d = InkDrawing(width: 640, height: 400)
        d.frame([finger(0.1, 0.1)])
        d.frame([finger(0.3, 0.1)])
        XCTAssertTrue(d.isEmpty)
        d.frame([])
        d.frame([finger(0.3, 0.1)])
        XCTAssertFalse(d.isEmpty)
    }

    func testThreeFingersClearAndStayQuietUntilLifted() {
        var d = drawing()
        d.frame([finger(0.1, 0.5)])
        d.frame([])
        d.frame([finger(0.2, 0.5), finger(0.4, 0.5, id: 2), finger(0.6, 0.5, id: 3)])
        XCTAssertTrue(d.isEmpty)
        d.frame([finger(0.7, 0.5, id: 3)])
        XCTAssertTrue(d.isEmpty)
        d.frame([])
        d.frame([finger(0.7, 0.5, id: 3)])
        XCTAssertEqual(d.strokes.count, 1)
    }

    func testBoundsHugTheInk() throws {
        var d = drawing()
        XCTAssertNil(d.bounds(margin: 8))
        d.frame([finger(0.25, 0.5, pressure: 250)])
        d.frame([finger(0.75, 0.5, pressure: 250)])
        let box = try XCTUnwrap(d.bounds(margin: 8))
        let half = InkPen.maxWidth / 2
        XCTAssertEqual(box.minX, 160 - half - 8, accuracy: 0.001)
        XCTAssertEqual(box.maxX, 480 + half + 8, accuracy: 0.001)
        XCTAssertEqual(box.height, InkPen.maxWidth + 16, accuracy: 0.001)
    }
}
