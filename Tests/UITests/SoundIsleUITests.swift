import XCTest

/// Exercises the real SwiftUI app, bundled audio, AVPlayer, local collections and login form.
/// The explicit launch flag keeps these checks in local demo mode. No test requests a SMS code.
nonisolated final class SoundIsleUITests: XCTestCase {
    @MainActor func testDiscoverShowsFeaturedPlaylists() {
        let app = launchDemo()
        XCTAssertTrue(app.staticTexts["音乐，与你同在。"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["discover.play"].isEnabled)
        XCTAssertTrue(app.buttons["playlist.demo-sea"].exists)
        XCTAssertTrue(app.buttons["playlist.demo-night"].exists)
        capture(app, "01-发现")
    }

    @MainActor func testSearchFindsLocalTrack() {
        let app = launchDemo()
        search("潮汐", in: app)
        XCTAssertTrue(app.buttons["track.play.demo-tide"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["track.play.demo-orbit"].exists)
        capture(app, "02-搜索")
    }

    @MainActor func testPlaybackPauseNextAndQueue() {
        let app = launchDemo()
        app.buttons["discover.play"].tap()
        let expand = app.buttons["player.expand"]
        XCTAssertTrue(expand.waitForExistence(timeout: 5))
        expand.tap()
        let title = app.staticTexts["player.nowPlaying.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "潮汐来信")
        let pause = hittableButton("player.playPause", in: app)
        XCTAssertTrue(pause.waitForExistence(timeout: 5))
        expectation(for: NSPredicate(format: "enabled == true AND label == %@", "暂停"), evaluatedWith: pause)
        waitForExpectations(timeout: 10)
        pause.tap()
        XCTAssertEqual(hittableButton("player.playPause", in: app).label, "播放")
        capture(app, "03-正在播放")

        hittableButton("player.next", in: app).tap()
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        expectation(for: NSPredicate(format: "label == %@", "环城夜航"), evaluatedWith: title)
        waitForExpectations(timeout: 5)
        app.buttons["player.nowPlaying.queue"].tap()
        XCTAssertTrue(app.navigationBars["接下来播放"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["queue.track.demo-orbit"].exists)
        capture(app, "04-播放队列")
        app.buttons["queue.done"].tap()
    }

    @MainActor func testLikeAndUnlikeLocalTrack() {
        let app = launchDemo()
        search("潮汐", in: app)
        let like = app.buttons["track.like.demo-tide"]
        XCTAssertTrue(like.waitForExistence(timeout: 5))
        if like.label.hasPrefix("取消喜欢") { like.tap() }
        XCTAssertTrue(like.label.hasPrefix("喜欢"))
        like.tap()
        XCTAssertTrue(like.label.hasPrefix("取消喜欢"))
        capture(app, "05-喜欢的音乐")
        like.tap()
        XCTAssertTrue(like.label.hasPrefix("喜欢"))
    }

    @MainActor func testCreatePlaylistAddAndRemoveSong() {
        let app = launchDemo()
        let name = "UI 验证 \(UUID().uuidString.prefix(6))"
        navigate(.library, in: app)
        app.buttons["library.createPlaylist"].tap()
        let titleField = app.alerts.textFields.firstMatch
        XCTAssertTrue(titleField.waitForExistence(timeout: 5))
        titleField.tap()
        titleField.typeText(name)
        app.alerts.buttons["创建"].tap()
        let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "歌单，\(name)，")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5))

        search("潮汐", in: app)
        app.buttons["track.more.demo-tide"].tap()
        app.buttons["添加到歌单"].tap()
        let destination = app.buttons[name]
        XCTAssertTrue(destination.waitForExistence(timeout: 5))
        destination.tap()
        navigate(.library, in: app)
        card.tap()
        XCTAssertTrue(app.buttons["track.play.demo-tide"].waitForExistence(timeout: 5))
        capture(app, "06-我的歌单")
        app.buttons["track.more.demo-tide"].tap()
        app.buttons["从歌单移除"].tap()
        XCTAssertTrue(app.staticTexts["这张歌单还没有歌曲"].waitForExistence(timeout: 5))

        navigate(.library, in: app)
        card.press(forDuration: 1.2)
        app.buttons["删除歌单"].tap()
        let confirm = app.buttons.matching(identifier: "删除歌单").firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: card)
        waitForExpectations(timeout: 5)
    }

    @MainActor func testPhoneLoginRequiresConsentWithoutSendingSMS() {
        let app = launchDemo()
        navigate(.profile, in: app)
        app.buttons["profile.login"].tap()
        let phone = app.textFields["login.phone"]
        let code = app.textFields["login.code"]
        XCTAssertTrue(phone.waitForExistence(timeout: 5))
        XCTAssertTrue(code.exists)
        XCTAssertFalse(app.buttons["login.sendSMS"].isEnabled)
        XCTAssertFalse(app.buttons["login.submit"].isEnabled)

        phone.tap()
        phone.typeText("19900000000")
        code.tap()
        code.typeText("123456")
        XCTAssertEqual(app.buttons["login.agreement"].value as? String, "未同意")
        XCTAssertFalse(app.buttons["login.sendSMS"].isEnabled, "Entering a valid phone must not enable SMS until consent is given.")
        XCTAssertFalse(app.buttons["login.submit"].isEnabled)
        capture(app, "07-手机号登录")
        // Deliberately never tap login.sendSMS or login.submit.
        app.buttons["login.close"].tap()
    }

    private enum Section: String { case discover, search, library, profile }

    @MainActor private func launchDemo() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing-demo", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        XCTAssertTrue(app.buttons["nav.discover"].waitForExistence(timeout: 15))
        return app
    }

    @MainActor private func navigate(_ section: Section, in app: XCUIApplication) {
        let item = app.buttons["nav.\(section.rawValue)"]
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        item.tap()
    }

    @MainActor private func search(_ keyword: String, in app: XCUIApplication) {
        navigate(.search, in: app)
        let field = app.textFields["searchField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(keyword)
    }

    @MainActor private func hittableButton(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        let matches = app.buttons.matching(identifier: identifier).allElementsBoundByIndex
        return matches.first(where: \.isHittable) ?? app.buttons[identifier].firstMatch
    }

    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        // visionOS does not support XCUIScreen manual screenshots. This app image is
        // useful as a test attachment, but visionOS 27 may clip its projected bounds.
        // Capture final presentation images externally with `simctl io screenshot`.
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
