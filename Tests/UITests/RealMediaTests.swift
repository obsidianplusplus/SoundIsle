import XCTest

/// Optional read-only check with an already-authorized account. Never signs in or writes account data.
nonisolated final class RealMediaTests: XCTestCase {
    @MainActor func testRealLibraryAndAuthorizedStream() async throws {
        guard ProcessInfo.processInfo.environment["SOUNDISLE_REAL_MEDIA"] == "1" else {
            throw XCTSkip("仅在已完成真实账号登录后显式运行。")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        XCTAssertTrue(app.buttons["nav.library"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["QQ 音乐已登录"].firstMatch.waitForExistence(timeout: 35))
        app.buttons["nav.library"].tap()
        XCTAssertTrue(app.staticTexts["你的 QQ 音乐歌单，都在这里"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["体验模式"].exists)
        let libraryDeadline = Date().addingTimeInterval(20)
        let lists = app.buttons.matching(NSPredicate(format: "identifier MATCHES %@", #"playlist\.[0-9]+"#))
        while lists.count == 0 && Date() < libraryDeadline && !app.staticTexts["这里还没有歌单"].exists {
            try await Task.sleep(for: .milliseconds(500))
        }
        writeStage("library-loaded", count: lists.count)
        app.buttons["nav.search"].tap()
        let search = app.textFields["searchField"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap(); search.typeText("莫扎特")
        let freeSongs = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND value == %@", "track.play.", "标准曲目"))
        XCTAssertTrue(freeSongs.firstMatch.waitForExistence(timeout: 30), "真实搜索结果中没有返回可测试的标准曲目。")
        let candidates = Array(freeSongs.allElementsBoundByIndex.prefix(5))
        for (index, candidate) in candidates.enumerated() {
            if !candidate.isHittable { app.scrollViews.firstMatch.swipeUp() }
            if !candidate.isHittable { continue }
            candidate.tap()
            let expand = app.buttons["player.expand"]
            if expand.exists, expand.isHittable { expand.tap() }
            let deadline = Date().addingTimeInterval(15)
            while Date() < deadline {
                let pause = app.buttons.matching(identifier: "player.playPause").allElementsBoundByIndex.first(where: \.isHittable)
                if let pause, pause.isEnabled, pause.label == "暂停" {
                    try await Task.sleep(for: .seconds(1.5))
                    XCTAssertEqual(pause.label, "暂停")
                    pause.tap()
                    writeStage("real-stream-playing", count: index + 1)
                    return
                }
                if app.alerts.firstMatch.exists {
                    let dismiss = app.alerts.buttons["知道了"]
                    if dismiss.exists { dismiss.tap() }
                    break
                }
                try await Task.sleep(for: .milliseconds(500))
            }
            let close = app.buttons["player.nowPlaying.close"]
            if close.exists, close.isHittable { close.tap() }
        }
        writeStage("stream-unavailable", count: candidates.count)
        XCTFail("已登录账号未能播放测试结果中的标准曲目；需要检查真实音源返回。")
    }
    private func writeStage(_ stage: String, count: Int) {
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        try? Data("\(stage):\(count)".utf8).write(to: docs.appendingPathComponent("media-stage.txt"), options: .atomic)
    }
}
