import XCTest

nonisolated final class WidgetGalleryTests: XCTestCase {
    @MainActor func testGalleryOffersAllPlayerAndLyricFaces() throws {
        continueAfterFailure = false
        let host = XCUIApplication()
        host.launchArguments = ["--ui-testing-demo"]
        host.launch()
        host.terminate()
        let gallery = XCUIApplication(bundleIdentifier: "com.apple.RealityWidgets")
        gallery.launch()
        let detail = "LibraryAvailableAppWidgetsView"
        let pages = gallery.pageIndicators[detail]
        let sidebar = gallery.collectionViews["LibraryAppsListView"]
        let row = sidebar.cells.containing(.other, identifier: "com.soundisle.music").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        for _ in 0..<3 where !pages.exists {
            gallery.activate()
            row.tap()
            if pages.waitForExistence(timeout: 5) { break }
        }
        XCTAssertTrue(pages.exists)
        // The gallery virtualizes its carousel. Its native page control counts every
        // family even when most preview views are outside the accessibility tree.
        let pageValue = try XCTUnwrap(pages.value as? String)
        let pageNumbers = pageValue.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap(Int.init)
        XCTAssertEqual(pageNumbers.last, 5 * 3 + 5 * 5, pageValue)
        let previews = gallery.scrollViews.matching(identifier: detail).firstMatch
        let soundIsle = previews.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "SoundIsle"))
        XCTAssertTrue(soundIsle.firstMatch.exists)
    }
}
