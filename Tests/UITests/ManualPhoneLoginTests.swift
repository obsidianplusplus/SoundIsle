import XCTest
import UIKit

/// Explicit, user-assisted validation of the native phone login.
/// This test is skipped unless SOUNDISLE_INTERACTIVE_LOGIN=1 is set in the
/// test runner environment. It never contains or prints a phone number or OTP.
///
/// A controller writes phone.txt and later code.txt into the runner Documents
/// directory. Each input file is deleted immediately after reading. Progress is
/// written to login-stage.txt; login-error.txt contains only fixed diagnostics.
///
/// Run only this test with SystemAttachmentLifetime=deleteAlways, so automatic
/// XCTest failure snapshots cannot retain a login form. The only intentional
/// screenshot is taken after the phone form has gone and real account state is
/// visible. Sensitive input uses the native Paste command instead of typeText,
/// whose activity log would include the supplied characters.
nonisolated final class ManualPhoneLoginTests: XCTestCase {
    /// Watches a user complete the whole flow directly in the native app.
    /// It never reads phone/code files, types into a field, or taps Send SMS.
    @MainActor func testObserveUserLogin() async throws {
        guard ProcessInfo.processInfo.environment["SOUNDISLE_OBSERVE_LOGIN"] == "1" else {
            throw XCTSkip("仅在用户明确启动原生登录观察时运行。")
        }
        guard let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            throw XCTSkip("测试控制目录不可用。")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        let profile = app.buttons["nav.profile"]
        guard profile.waitForExistence(timeout: 15) else { failStage("app-unavailable", in: documents); return }
        profile.tap()
        if accountIsVisible(in: app), !app.textFields["login.phone"].exists {
            finishLoggedIn(app, in: documents)
            return
        }
        let login = app.buttons["profile.login"]
        if login.waitForExistence(timeout: 5), login.isHittable { login.tap() }
        writeStage("ready-manual-login", in: documents)
        let deadline = Date().addingTimeInterval(600)
        while Date() < deadline {
            if !app.textFields["login.phone"].exists, accountIsVisible(in: app) {
                finishLoggedIn(app, in: documents)
                return
            }
            // Login messages disappear as the sheet closes. Do not query their
            // label/value after exists: that creates a snapshot race at success.
            try await Task.sleep(for: .seconds(1))
        }
        // The user app is deliberately left running and untouched at timeout.
        failStage("manual-login-observation-timeout", in: documents)
    }

    /// Verifies that a fresh app process restores an already-saved real account.
    /// It never opens the phone form or requests authentication.
    @MainActor func testRestoresRealAccount() async throws {
        guard ProcessInfo.processInfo.environment["SOUNDISLE_RESTORE_LOGIN"] == "1" else {
            throw XCTSkip("仅在用户明确启动真实账号恢复检查时运行。")
        }
        guard let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            throw XCTSkip("测试控制目录不可用。")
        }
        continueAfterFailure = false
        writeStage("checking-restore", in: documents)
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        let profile = app.buttons["nav.profile"]
        guard profile.waitForExistence(timeout: 15) else {
            failStage("app-unavailable", in: documents)
            XCTFail("原生应用未能打开。")
            return
        }
        profile.tap()
        let deadline = Date().addingTimeInterval(120)
        while Date() < deadline {
            if accountIsVisible(in: app), !app.textFields["login.phone"].exists,
               !app.staticTexts["体验模式"].exists {
                writeStage("restore-pass", in: documents)
                let attachment = XCTAttachment(screenshot: app.screenshot())
                attachment.name = "真实账号重启恢复后的我的页面"
                attachment.lifetime = .keepAlways
                add(attachment)
                return
            }
            try await Task.sleep(for: .seconds(1))
        }
        failStage("real-account-not-restored", in: documents)
        XCTFail("重启后未显示已登录的真实账号。")
    }

    @MainActor func testInteractivePhoneLogin() async throws {
        guard ProcessInfo.processInfo.environment["SOUNDISLE_INTERACTIVE_LOGIN"] == "1" else {
            throw XCTSkip("仅在用户明确启动真实手机号验证时运行。")
        }
        continueAfterFailure = false
        guard let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            throw XCTSkip("测试控制目录不可用。")
        }
        let phoneURL = documents.appendingPathComponent("phone.txt")
        let codeURL = documents.appendingPathComponent("code.txt")
        try? FileManager.default.removeItem(at: documents.appendingPathComponent("login-error.txt"))
        try? FileManager.default.removeItem(at: codeURL)
        writeStage("waiting-phone", in: documents)
        guard let phone = try await readSecretFile(phoneURL, timeout: 30), validDigits(phone, count: 6...15) else {
            failStage("phone-input-unavailable", in: documents)
            return
        }

        let app = XCUIApplication()
        // No --ui-testing-demo: all requests must use the production native client.
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        let profileNavigation = app.buttons["nav.profile"]
        guard profileNavigation.waitForExistence(timeout: 15) else {
            failStage("app-unavailable", in: documents)
            return
        }
        profileNavigation.tap()
        let login = app.buttons["profile.login"]
        if !login.waitForExistence(timeout: 5), accountIsVisible(in: app) {
            finishLoggedIn(app, in: documents)
            return
        }
        guard login.exists else { failStage("login-entry-unavailable", in: documents); return }
        login.tap()
        let phoneField = app.textFields["login.phone"]
        guard phoneField.waitForExistence(timeout: 5) else { failStage("login-form-unavailable", in: documents); return }
        guard await pasteWithoutLogging(phone, into: phoneField, in: app) else {
            failStage("phone-paste-unavailable", in: documents)
            return
        }
        let agreement = app.buttons["login.agreement"]
        guard agreement.exists else { failStage("consent-control-unavailable", in: documents); return }
        if agreement.value as? String != "已同意" { agreement.tap() }
        let sendSMS = app.buttons["login.sendSMS"]
        guard sendSMS.exists, sendSMS.isEnabled else { failStage("sms-control-disabled", in: documents); return }
        writeStage("requesting-sms", in: documents)
        // This is the single SMS action, reachable only through the explicit gate.
        sendSMS.tap()

        let message = app.descendants(matching: .any).matching(identifier: "login.message").firstMatch
        var sent = false
        var smsDeadline = Date().addingTimeInterval(45)
        var challengePresented = false
        while Date() < smsDeadline {
            if !challengePresented && (app.buttons["login.captcha"].exists || (message.exists && message.label.contains("安全验证"))) {
                writeStage("captcha", in: documents)
                if app.buttons["login.captcha"].exists { app.buttons["login.captcha"].tap() }
                // Keep the app alive while a human completes the official CAPTCHA.
                // No code solves the challenge or changes its result.
                let continueURL = documents.appendingPathComponent("continue.txt")
                guard let action = try await readSecretFile(continueURL, timeout: 600), action == "continue" else {
                    writeStage("captcha-paused", in: documents); return
                }
                if app.buttons["返回登录"].exists { app.buttons["返回登录"].tap() }
                challengePresented = true
                writeStage("requesting-sms-after-human-verification", in: documents)
                let buttonDeadline = Date().addingTimeInterval(10)
                while Date() < buttonDeadline && (!sendSMS.exists || !sendSMS.isEnabled) {
                    try await Task.sleep(for: .milliseconds(250))
                }
                guard sendSMS.exists, sendSMS.isEnabled else { failStage("sms-control-unavailable-after-verification", in: documents); return }
                sendSMS.tap()
                smsDeadline = Date().addingTimeInterval(45)
                continue
            }
            if message.exists, message.label.contains("验证码已发送") {
                sent = true
                break
            }
            if challengePresented, app.buttons["login.captcha"].exists {
                writeStage("captcha-still-required", in: documents); return
            }
            if message.exists, sendSMS.isEnabled, !message.label.isEmpty {
                failStage("sms-request-rejected", in: documents)
                return
            }
            try await Task.sleep(for: .milliseconds(500))
        }
        guard sent else { failStage("sms-request-timeout", in: documents); return }
        writeStage("sent", in: documents)

        guard let code = try await readSecretFile(codeURL, timeout: 180), validDigits(code, count: 4...8) else {
            failStage("code-input-unavailable", in: documents)
            return
        }
        let codeField = app.textFields["login.code"]
        guard codeField.exists, await pasteWithoutLogging(code, into: codeField, in: app) else {
            failStage("code-paste-unavailable", in: documents)
            return
        }
        let submit = app.buttons["login.submit"]
        guard submit.exists, submit.isEnabled else { failStage("login-control-disabled", in: documents); return }
        writeStage("submitting-code", in: documents)
        submit.tap()
        let loginDeadline = Date().addingTimeInterval(60)
        while Date() < loginDeadline {
            if !app.textFields["login.phone"].exists, accountIsVisible(in: app) {
                finishLoggedIn(app, in: documents)
                return
            }
            if message.exists, submit.exists, submit.isEnabled, !message.label.isEmpty {
                if app.buttons["login.retryAccount"].exists {
                    writeStage("account-pending", in: documents)
                } else {
                    failStage("login-request-rejected", in: documents)
                }
                return
            }
            try await Task.sleep(for: .milliseconds(500))
        }
        failStage("login-request-timeout", in: documents)
    }

    @MainActor private func pasteWithoutLogging(_ secret: String, into field: XCUIElement, in app: XCUIApplication) async -> Bool {
        let board = UIPasteboard.general
        board.setItems([["public.utf8-plain-text": secret]], options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(30)])
        defer { board.items = [] }
        field.tap()
        field.press(forDuration: 1.1)
        let deadline = Date().addingTimeInterval(8)
        while Date() < deadline {
            let choices = [app.menuItems["粘贴"], app.buttons["粘贴"], app.menuItems["Paste"], app.buttons["Paste"]]
            if let command = choices.first(where: { $0.exists && $0.isHittable }) {
                command.tap()
                let pasteDeadline = Date().addingTimeInterval(5)
                while Date() < pasteDeadline {
                    let permission = app.buttons["允许粘贴"]
                    if permission.exists, permission.isHittable { permission.tap() }
                    let englishPermission = app.buttons["Allow Paste"]
                    if englishPermission.exists, englishPermission.isHittable { englishPermission.tap() }
                    if field.value as? String == secret { return true }
                    try? await Task.sleep(for: .milliseconds(250))
                }
                return false
            }
            try? await Task.sleep(for: .milliseconds(250))
        }
        return false
    }

    @MainActor private func accountIsVisible(in app: XCUIApplication) -> Bool {
        app.staticTexts["QQ 音乐已登录"].firstMatch.exists && !app.buttons["profile.login"].exists
    }

    @MainActor private func finishLoggedIn(_ app: XCUIApplication, in documents: URL) {
        writeStage("logged-in", in: documents)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "真实账号登录后的我的页面"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func validDigits(_ value: String, count: ClosedRange<Int>) -> Bool {
        count.contains(value.count) && value.utf8.allSatisfy { (48...57).contains($0) }
    }

    private func readSecretFile(_ url: URL, timeout: TimeInterval) async throws -> String? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if FileManager.default.fileExists(atPath: url.path) {
                defer { try? FileManager.default.removeItem(at: url) }
                let data = try Data(contentsOf: url)
                return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            try await Task.sleep(for: .milliseconds(500))
        }
        return nil
    }

    private func writeStage(_ value: String, in documents: URL) {
        writeControl(value, name: "login-stage.txt", in: documents)
    }

    private func failStage(_ diagnostic: String, in documents: URL) {
        writeControl(diagnostic, name: "login-error.txt", in: documents)
        writeStage("failed", in: documents)
    }

    private func writeControl(_ value: String, name: String, in documents: URL) {
        let destination = documents.appendingPathComponent(name)
        try? Data(value.utf8).write(to: destination, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: destination.path)
    }
}
