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
        let interactive = ["SoundIsleRecord", "SoundIsleListeningPosition", "SoundIsleCassette", "SoundIslePractice", "SoundIsleLyrics"]
        let displayOnly = ["SoundIsleLyricSpotlight", "SoundIsleLyricPage", "SoundIsleCover", "SoundIsleSongPoster", "SoundIsleSongTitle"]
        let controls = ["systemSmall", "systemMedium", "systemLarge"]
        let posters = controls + ["systemExtraLarge", "systemExtraLargePortrait"]
        let expected = Set(interactive.flatMap { kind in controls.map { "\(kind); \($0)" } } +
                           displayOnly.flatMap { kind in posters.map { "\(kind); \($0)" } })
        let carousel = gallery.scrollViews.matching(identifier: "LibraryAvailableAppWidgetsView").firstMatch
        let sidebar = gallery.collectionViews["LibraryAppsListView"]
        let row = sidebar.cells.containing(.other, identifier: "com.soundisle.music").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        for _ in 0..<3 where !carousel.exists {
            gallery.activate()
            row.tap()
            if carousel.waitForExistence(timeout: 4) { break }
        }
        XCTAssertTrue(carousel.exists)
        var observed = Set<String>()
        func collectPreviews(in element: any XCUIElementSnapshot) {
            if expected.contains(element.identifier) { observed.insert(element.identifier) }
            for child in element.children { collectPreviews(in: child) }
        }
        var unchangedSwipes = 0
        for _ in 0..<(expected.count + 5) {
            let previousCount = observed.count
            collectPreviews(in: try carousel.snapshot())
            if expected.isSubset(of: observed) {
                let catalog = XCTAttachment(string: observed.sorted().joined(separator: "\n"))
                catalog.name = "System widget gallery"
                catalog.lifetime = .keepAlways
                add(catalog)
                return
            }
            unchangedSwipes = observed.count == previousCount ? unchangedSwipes + 1 : 0
            if unchangedSwipes >= 4 { break }
            carousel.swipeLeft(velocity: .slow)
        }
        XCTFail("Missing widget previews \(expected.subtracting(observed).sorted())")
    }
}
