import XCTest

nonisolated final class WidgetGalleryTests: XCTestCase {
    @MainActor func testGalleryOffersAllPlayerAndLyricFaces() throws {
        continueAfterFailure = false
        let host = XCUIApplication()
        host.launchArguments = ["--ui-testing-demo"]
        host.launch()
        let gallery = XCUIApplication(bundleIdentifier: "com.apple.RealityWidgets")
        gallery.launch()
        let appName = gallery.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@ OR label == %@", "声屿", "SoundIsle")).firstMatch
        XCTAssertTrue(appName.waitForExistence(timeout: 12))
        appName.tap()
        let kinds = ["SoundIsleRecord", "SoundIsleListeningPosition", "SoundIsleCassette", "SoundIslePractice", "SoundIsleLyrics"]
        let expected = Set(kinds.flatMap { kind in ["systemSmall", "systemMedium"].map { "\(kind); \($0)" } })
        let carousel = gallery.scrollViews.matching(identifier: "LibraryAvailableAppWidgetsView").firstMatch
        XCTAssertTrue(carousel.waitForExistence(timeout: 12))
        var observed = Set<String>()
        func collectPreviews(in element: any XCUIElementSnapshot) {
            if expected.contains(element.identifier) { observed.insert(element.identifier) }
            for child in element.children { collectPreviews(in: child) }
        }
        for _ in 0..<12 {
            collectPreviews(in: try carousel.snapshot())
            if expected.isSubset(of: observed) { return }
            carousel.swipeLeft(velocity: .slow)
        }
        XCTFail("Missing widget previews \(expected.subtracting(observed).sorted())")
    }
}
