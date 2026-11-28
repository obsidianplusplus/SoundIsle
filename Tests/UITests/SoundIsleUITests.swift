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

    @MainActor func testThemeQualityPreferencesAndLyricFollowing() {
        let app = launchDemo()
        app.buttons["播放与账号设置"].firstMatch.tap()
        let qualityPreference = app.buttons["settings.audioQuality"].firstMatch
        XCTAssertTrue(qualityPreference.waitForExistence(timeout: 5))
        XCTAssertFalse(app.sliders["播放音量"].exists)
        XCTAssertFalse(app.switches["随机播放"].exists)
        let violet = app.buttons["settings.theme.violet"]
        XCTAssertTrue(violet.waitForExistence(timeout: 8))
        let settingsScroll = app.collectionViews.firstMatch
        XCTAssertTrue(settingsScroll.waitForExistence(timeout: 5), app.debugDescription)
        for _ in 0..<4 where !violet.isHittable { settingsScroll.swipeUp(velocity: .slow) }
        XCTAssertTrue(violet.isHittable)
        violet.tap()
        XCTAssertEqual(violet.value as? String, "已选中")
        let pendingColor = app.descendants(matching: .any)["settings.lyrics.pendingColor"].firstMatch
        for _ in 0..<4 where !pendingColor.isHittable { settingsScroll.swipeUp(velocity: .slow) }
        XCTAssertTrue(pendingColor.exists)
        XCTAssertTrue(app.descendants(matching: .any)["settings.lyrics.inactiveColor"].firstMatch.exists)
        XCTAssertTrue(app.descendants(matching: .any)["settings.lyrics.playingColor"].firstMatch.exists)
        capture(app, "08-主题颜色")
        app.buttons["完成"].firstMatch.tap()

        // A fresh process must restore the preference, without touching an account.
        app.terminate(); app.launch()
        XCTAssertTrue(app.buttons["nav.discover"].waitForExistence(timeout: 15))
        app.buttons["播放与账号设置"].firstMatch.tap()
        XCTAssertTrue(app.buttons["settings.theme.violet"].waitForExistence(timeout: 8))
        XCTAssertEqual(app.buttons["settings.theme.violet"].value as? String, "已选中")
        let quality = app.buttons["settings.audioQuality"].firstMatch
        for _ in 0..<4 where !quality.isHittable { app.collectionViews.firstMatch.swipeDown(velocity: .slow) }
        XCTAssertTrue(quality.waitForExistence(timeout: 5))
        quality.tap()
        XCTAssertTrue(app.buttons["臻品母带"].waitForExistence(timeout: 5))
        app.buttons["臻品母带"].tap()
        app.buttons["完成"].firstMatch.tap()

        app.buttons["discover.play"].tap()
        XCTAssertTrue(app.buttons["player.quality.compact"].waitForExistence(timeout: 5))
        app.buttons["player.expand"].tap()
        let active = app.buttons["lyrics.line.0.0"]
        XCTAssertTrue(active.waitForExistence(timeout: 8))
        expectation(for: NSPredicate(format: "value == %@", "当前歌词"), evaluatedWith: active)
        waitForExpectations(timeout: 5)
        capture(app, "09-动态歌词")

        let lyrics = app.scrollViews["lyrics.scroll"]
        lyrics.swipeUp()
        let follow = app.buttons["lyrics.follow"]
        XCTAssertTrue(follow.waitForExistence(timeout: 5))
        follow.tap()
        XCTAssertFalse(follow.exists)

        // Seeking through the actual AVPlayer changes the selected lyric row.
        lyrics.swipeUp()
        let later = app.buttons["lyrics.line.16.0"]
        XCTAssertTrue(later.waitForExistence(timeout: 5))
        if !later.isHittable { lyrics.swipeUp() }
        later.tap()
        expectation(for: NSPredicate(format: "value == %@", "当前歌词"), evaluatedWith: later)
        waitForExpectations(timeout: 5)
        capture(app, "10-当前歌词切换")
    }

    @MainActor func testLastSongPositionAndQueueSurviveRelaunch() {
        let app = launchDemo()
        app.buttons["discover.play"].tap()
        app.buttons["player.expand"].tap()
        let pause = hittableButton("player.playPause", in: app)
        expectation(for: NSPredicate(format: "label == %@", "暂停"), evaluatedWith: pause)
        waitForExpectations(timeout: 8)
        pause.tap()

        let lyrics = app.scrollViews["lyrics.scroll"]
        let target = app.buttons["lyrics.line.16.0"]
        for _ in 0..<3 where !target.isHittable { lyrics.swipeUp() }
        target.tap()
        let elapsed = app.staticTexts["player.elapsed"]
        expectation(for: NSPredicate(format: "label == %@", "0:16"), evaluatedWith: elapsed)
        waitForExpectations(timeout: 5)

        app.terminate()
        app.launch()
        let barTitle = app.staticTexts["player.bar.title"]
        XCTAssertTrue(barTitle.waitForExistence(timeout: 10))
        XCTAssertEqual(barTitle.label, "潮汐来信")
        app.buttons["player.expand"].tap()
        XCTAssertTrue(elapsed.waitForExistence(timeout: 5))
        XCTAssertEqual(elapsed.label, "0:16")
        let play = hittableButton("player.playPause", in: app)
        XCTAssertEqual(play.label, "播放")
        play.tap()
        expectation(for: NSPredicate(format: "label IN %@", ["0:17", "0:18", "0:19", "0:20"]), evaluatedWith: elapsed)
        waitForExpectations(timeout: 8)
        hittableButton("player.next", in: app).tap()
        expectation(for: NSPredicate(format: "label == %@", "环城夜航"), evaluatedWith: app.staticTexts["player.nowPlaying.title"])
        waitForExpectations(timeout: 5)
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
