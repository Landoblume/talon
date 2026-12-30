import XCTest
@testable import TalonCore

final class ShortcutsTests: XCTestCase {
    private func touch(_ x: Double, id: Int = 1) -> [TouchPoint] { [TouchPoint(id: id, x: x, y: 0.5)] }

    func testSheetOpensOnThePageForTheFrontApp() {
        func title(_ id: String?) -> String { ShortcutSheet.pages[ShortcutSheet.startPage(forBundleID: id)].id }
        XCTAssertEqual(title("com.apple.Terminal"), "claude")
        XCTAssertEqual(title("com.microsoft.VSCode"), "claude")
        XCTAssertEqual(title("com.apple.finder"), "finder")
        XCTAssertEqual(title("com.google.Chrome"), "browser")
        XCTAssertEqual(title("com.microsoft.Outlook"), "general")
        XCTAssertEqual(title(nil), "general")
    }

    func testEveryPageHasRowsAndAUniqueID() {
        XCTAssertEqual(Set(ShortcutSheet.pages.map(\.id)).count, ShortcutSheet.pages.count)
        for page in ShortcutSheet.pages {
            XCTAssertFalse(page.rows.isEmpty, page.id)
            XCTAssertLessThanOrEqual(page.rows.count, 14, "\(page.id) would not fit on the panel")
        }
    }

    func testSlidingFlipsPagesAndStopsAtTheEnds() {
        var slide = PageSlide(count: 3, page: 1)
        XCTAssertFalse(slide.frame(touch(0.5)))
        XCTAssertFalse(slide.frame(touch(0.4))) // not a full step yet
        XCTAssertTrue(slide.frame(touch(0.33))) // sliding left goes to the next page
        XCTAssertEqual(slide.page, 2)
        XCTAssertFalse(slide.frame(touch(0.05))) // already on the last page
        XCTAssertTrue(slide.frame(touch(0.9)))
        XCTAssertEqual(slide.page, 0)
    }

    func testANewTouchCountsFromThePageShowing() {
        var slide = PageSlide(count: 5, page: 0)
        _ = slide.frame(touch(0.4))
        _ = slide.frame(touch(0.2))
        XCTAssertEqual(slide.page, 1)
        _ = slide.frame([])
        _ = slide.frame(touch(0.4, id: 2))
        XCTAssertEqual(slide.page, 1)
        _ = slide.frame(touch(0.2, id: 2))
        XCTAssertEqual(slide.page, 2)
    }
}
