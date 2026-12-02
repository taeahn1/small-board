import XCTest

/// 주요 화면을 돌며 $SCREENSHOT_DIR(기본 /tmp/shots)에 PNG 저장
final class ScreenshotTests: XCTestCase {
    let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] ?? "/tmp/shots"

    override func setUp() { continueAfterFailure = true; executionTimeAllowance = 240 }

    func shot(_ app: XCUIApplication, _ name: String, wait: Double = 0.9) {
        Thread.sleep(forTimeInterval: wait)
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
    }
    @discardableResult
    func tap(_ e: XCUIElement) -> Bool {
        guard e.waitForExistence(timeout: 6) else { XCTFail("missing \(e)"); return false }
        e.tap(); return true
    }
    func launch(_ args: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = args
        // 알림 권한 팝업이 화면을 가리지 않게
        addUIInterruptionMonitor(withDescription: "alerts") { alert in
            for label in ["Allow", "허용", "Don’t Allow", "허용 안 함"] where alert.buttons[label].exists { alert.buttons[label].tap(); return true }
            return false
        }
        app.launch()
        return app
    }

    func testSimpleHome() {
        let app = launch(["-demo", "-onboarded", "-simple"])
        shot(app, "60_home", wait: 2)
        let input = app.textFields["pledgeInput"]
        if input.waitForExistence(timeout: 4) { input.tap(); input.typeText("금요일까지 #수학앱 가격 실험 정리") }
        shot(app, "61_input_chips")
        tap(app.buttons["addButton"])
        input.typeText("매일 기출 30문제 일요일까지")
        shot(app, "62_input_daily")
        tap(app.buttons["addButton"])
        app.swipeDown(velocity: .fast); Thread.sleep(forTimeInterval: 0.6)
        app.swipeUp(); shot(app, "63_buckets")
        app.swipeDown()
        tap(app.buttons["start-대기자 폼 배포"].firstMatch)
        shot(app, "64_focus", wait: 1.5)
        tap(app.buttons["check-대기자 폼 배포"].firstMatch)
        shot(app, "65_done", wait: 1.2)
        tap(app.buttons["profileButton"])
        app.swipeUp(); shot(app, "66_settings")
    }

    func testOnboarding() {
        let app = launch(["-demo", "-reset", "-fresh"])
        shot(app, "01_welcome", wait: 1.5)
        tap(app.buttons["onboardingNext"].firstMatch)
        let name = app.textFields["nameField"]
        if name.waitForExistence(timeout: 4) { name.tap(); name.typeText("태") }
        shot(app, "02_profile")
        tap(app.buttons["onboardingNext"].firstMatch)
        shot(app, "03_track")
    }

    func testToday() {
        let app = launch(["-demo", "-onboarded"])
        shot(app, "10_today", wait: 2)
        app.swipeUp(); shot(app, "11_today_scrolled"); app.swipeDown()
        tap(app.buttons["checkInButton"])
        shot(app, "12_checkin")
        tap(app.buttons["confirmCheckIn"])
        shot(app, "13_focus", wait: 1.5)
        tap(app.buttons["plusButton"])
        let f = app.textFields["pledgeField"]
        if f.waitForExistence(timeout: 4) { f.typeText("금요일까지 가격 실험 정리") }
        shot(app, "14_quick_add")
        tap(app.buttons["addPledge"])
        app.swipeDown(velocity: .fast)
        Thread.sleep(forTimeInterval: 0.8)
        let row = app.buttons["check-대기자 폼 배포"]
        if row.waitForExistence(timeout: 4) { row.tap() }
        shot(app, "15_complete_sheet")
        let note = app.textFields["artifactNote"]
        if note.waitForExistence(timeout: 3) { note.tap(); note.typeText("forms.gle/abc") }
        tap(app.buttons["confirmComplete"])
        shot(app, "16_completed", wait: 1)
        app.swipeUp()
        if app.buttons["closeDayButton"].waitForExistence(timeout: 3) {
            app.buttons["closeDayButton"].tap()
            shot(app, "17_close_day")
        }
    }

    func testTracks() {
        let app = launch(["-demo", "-onboarded"])
        tap(app.tabBars.buttons["트랙"])
        shot(app, "20_tracks", wait: 1.2)
        tap(app.buttons["track-수학 과외 앱"])
        shot(app, "21_track_board", wait: 1.2)
        app.buttons["목표"].firstMatch.tap(); shot(app, "22_track_goals")
        app.buttons["타임라인"].firstMatch.tap(); shot(app, "23_track_timeline")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tap(app.buttons["plusButton"])
        shot(app, "24_new_track")
    }

    func testBoardAndLounge() {
        let app = launch(["-demo", "-onboarded"])
        tap(app.tabBars.buttons["이사회"])
        shot(app, "30_board", wait: 1.2)
        tap(app.buttons["review-가격 페이지 카피"])
        shot(app, "31_answer_review")
        app.swipeDown(velocity: .fast)
        Thread.sleep(forTimeInterval: 0.8)
        tap(app.buttons["nextMeeting"])
        shot(app, "32_meeting", wait: 1.2)
        app.buttons["회의 모드"].firstMatch.tap()
        shot(app, "33_meeting_live")
        app.buttons["닫기"].firstMatch.tap()
        tap(app.tabBars.buttons["라운지"])
        shot(app, "40_lounge", wait: 1.2)
        app.buttons["토론"].firstMatch.tap(); shot(app, "41_discussion")
        app.buttons["글"].firstMatch.tap(); shot(app, "42_writing")
    }

    func testDarkMemberSheet() {
        let app = launch(["-demo", "-onboarded", "-UIUserInterfaceStyle", "dark"])
        shot(app, "50_today_dark", wait: 2)
        tap(app.buttons["member-형"])
        shot(app, "51_member_sheet")
    }
}
