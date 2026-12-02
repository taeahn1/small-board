import XCTest

/// 튜토리얼 영상용 장면 테스트. tutorial/script.json의 각 장면 "test"가 여기 메서드 이름이다.
/// 녹화는 호스트(scripts/tutorial-record.sh)가 하고, 이 테스트는
///  · start / end 시각 (장면 구간 자르기)
///  · 탭 · 스와이프 위치와 시각 (영상에 터치 표시 그리기)
/// 를 /tmp/tut/<test>.jsonl 에 기록한다. 사람이 보기 편하게 동작 사이에 여유를 둔다.
final class TutorialTests: XCTestCase {
    var app: XCUIApplication!
    var log: FileHandle?
    let dir = ProcessInfo.processInfo.environment["TUTORIAL_DIR"] ?? "/tmp/tut"

    override func setUp() {
        continueAfterFailure = true
        executionTimeAllowance = 300
        app = XCUIApplication()
        app.launchArguments = ["-demo", "-onboarded", "-simple"]
        // 알림 권한 팝업이 화면을 가리지 않게
        addUIInterruptionMonitor(withDescription: "alerts") { alert in
            for label in ["Allow", "허용", "Don’t Allow", "허용 안 함"] where alert.buttons[label].exists { alert.buttons[label].tap(); return true }
            return false
        }
        app.launch()
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let path = "\(dir)/\(name.components(separatedBy: " ").last!.trimmingCharacters(in: CharacterSet(charactersIn: "]"))).jsonl"
        FileManager.default.createFile(atPath: path, contents: nil)
        log = FileHandle(forWritingAtPath: path)
        _ = app.tabBars.firstMatch.waitForExistence(timeout: 10)
        pause(1.2)
    }
    override func tearDown() { log?.closeFile() }

    // MARK: - 기록

    func event(_ type: String, _ extra: [String: Any] = [:]) {
        var e = extra; e["type"] = type; e["t"] = Date().timeIntervalSince1970
        if let d = try? JSONSerialization.data(withJSONObject: e) { log?.write(d); log?.write("\n".data(using: .utf8)!) }
    }
    var testName: String { name.components(separatedBy: " ").last!.trimmingCharacters(in: CharacterSet(charactersIn: "]")) }

    /// 녹화기와 손발 맞추기: ready를 쓰고, 녹화가 시작됐다는 go 파일이 생기면 시작
    func start() {
        FileManager.default.createFile(atPath: "\(dir)/\(testName).ready", contents: nil)
        for _ in 0..<600 where !FileManager.default.fileExists(atPath: "\(dir)/\(testName).go") { pause(0.1) }
        pause(0.4)
        event("start")
    }
    func end(_ hold: Double = 1.0) {
        pause(hold); event("end")
        log?.synchronizeFile()
        FileManager.default.createFile(atPath: "\(dir)/\(testName).done", contents: nil)
        pause(1.0)
    }
    func pause(_ s: Double) { Thread.sleep(forTimeInterval: s) }

    func norm(_ e: XCUIElement) -> (Double, Double) {
        let f = e.frame, w = app.frame
        return (Double((f.midX - w.minX) / w.width), Double((f.midY - w.minY) / w.height))
    }
    func tap(_ e: XCUIElement, wait: Double = 1.0) {
        guard e.waitForExistence(timeout: 6) else { XCTFail("missing \(e)"); return }
        let (x, y) = norm(e)
        event("tap", ["x": x, "y": y])
        e.tap()
        pause(wait)
    }
    func longPress(_ e: XCUIElement, wait: Double = 1.2) {
        guard e.waitForExistence(timeout: 6) else { XCTFail("missing \(e)"); return }
        let (x, y) = norm(e)
        event("press", ["x": x, "y": y])
        e.press(forDuration: 0.8)
        pause(wait)
    }
    func swipe(_ e: XCUIElement, left: Bool, wait: Double = 1.2) {
        guard e.waitForExistence(timeout: 6) else { XCTFail("missing \(e)"); return }
        let (x, y) = norm(e)
        event("swipe", ["x": x, "y": y, "dx": left ? -0.35 : 0.35])
        if left { e.swipeLeft() } else { e.swipeRight() }
        pause(wait)
    }
    func scroll(up: Bool, wait: Double = 1.0) {
        event("swipe", ["x": 0.5, "y": up ? 0.7 : 0.35, "dx": 0, "dy": up ? -0.3 : 0.3])
        if up { app.swipeUp(velocity: .slow) } else { app.swipeDown(velocity: .slow) }
        pause(wait)
    }
    func type(_ field: XCUIElement, _ text: String, wait: Double = 0.8) {
        guard field.waitForExistence(timeout: 6) else { XCTFail("missing \(field)"); return }
        // 사람이 치는 것처럼 몇 글자씩
        var chunk = ""
        for ch in text {
            chunk.append(ch)
            if chunk.count >= 3 { field.typeText(chunk); chunk = ""; pause(0.08) }
        }
        if !chunk.isEmpty { field.typeText(chunk) }
        pause(wait)
    }
    /// 약속 행 왼쪽의 완료 원을 위치로 누른다 (행이 접근성 요소로 합쳐져 있어 버튼 id가 안 보임)
    func tapCircle(_ cell: XCUIElement, wait: Double = 1.0) {
        guard cell.waitForExistence(timeout: 6) else { XCTFail("missing \(cell)"); return }
        let f = cell.frame, w = app.frame
        let x = (f.minX + 34 - w.minX) / w.width, y = (f.midY - w.minY) / w.height
        event("tap", ["x": Double(x), "y": Double(y)])
        cell.coordinate(withNormalizedOffset: CGVector(dx: 34 / f.width, dy: 0.5)).tap()
        pause(wait)
    }
    func button(_ id: String) -> XCUIElement { app.buttons[id].firstMatch }
    func close() { app.swipeDown(velocity: .fast); pause(0.8) }

    // MARK: - 장면

    func testTutorialToday() {
        start()
        pause(3.5)
        scroll(up: true, wait: 2.5)
        scroll(up: true, wait: 2.0)
        scroll(up: false, wait: 0.6)
        scroll(up: false, wait: 1.5)
        end()
    }

    func testTutorialCheckIn() {
        start()
        pause(1.0)
        tap(button("checkInButton"), wait: 2.2)
        let f = app.textFields["checkInField"]
        tap(f, wait: 0.5)
        type(f, "가격 실험 결과 정리")
        f.typeText("\n"); pause(1.4)
        tap(button("confirmCheckIn"), wait: 3.5)
        end(2.0)
    }

    func testTutorialAdd() {
        start()
        pause(0.8)
        tap(button("plusButton"), wait: 1.2)
        type(app.textFields["pledgeField"], "금요일까지 학부모 인터뷰 정리", wait: 2.2)
        tap(button("addPledge"), wait: 1.4)
        type(app.textFields["pledgeField"], "내일 랜딩 카피 다듬기", wait: 1.6)
        tap(button("addPledge"), wait: 1.4)
        close()
        end(1.5)
    }

    func testTutorialComplete() {
        start()
        pause(0.8)
        tapCircle(app.cells.containing(.staticText, identifier: "대기자 폼 배포").firstMatch, wait: 1.6)
        let note = app.textFields["artifactNote"]
        tap(note, wait: 0.4)
        type(note, "forms.gle/crew-beta", wait: 1.0)
        tap(button("confirmComplete"), wait: 2.2)
        let row = app.cells.containing(.staticText, identifier: "학부모 인터뷰 2명").firstMatch
        swipe(row, left: true, wait: 1.6)
        tap(button("undoButton"), wait: 1.8)
        end()
    }

    func testTutorialMembers() {
        start()
        pause(0.8)
        tap(button("member-형"), wait: 3.0)
        scroll(up: true, wait: 1.5)
        close()
        longPress(button("member-지윤"), wait: 1.8)
        let cheer = app.buttons["응원하기 👏"].firstMatch
        tap(cheer, wait: 2.0)
        end()
    }

    func testTutorialTracks() {
        start()
        pause(1.2)
        tap(button("track-수학 과외 앱"), wait: 2.6)
        scroll(up: true, wait: 1.4)
        scroll(up: false, wait: 0.6)
        tap(app.buttons["목표"].firstMatch, wait: 2.6)
        tap(app.buttons["기록"].firstMatch, wait: 2.0)
        end()
    }

    func testTutorialNewTrack() {
        start()
        pause(0.8)
        tap(button("newTrackChip"), wait: 2.4)
        tap(button("template-exam"), wait: 1.4)
        let t = app.textFields["trackTitle"]
        tap(t, wait: 0.3)
        type(t, "본2 순환기 시험", wait: 1.2)
        tap(button("createTrack"), wait: 2.2)
        end()
    }

    func testTutorialReview() {
        tap(app.tabBars.buttons["라운지"], wait: 0.6)
        app.buttons["글"].firstMatch.tap(); pause(0.8)
        start()
        pause(0.8)
        tap(app.staticTexts["왜 수학 과외 앱인가"].firstMatch, wait: 2.0)
        tap(app.navigationBars.buttons["리뷰 요청"].firstMatch, wait: 1.6)
        tap(button("reviewer-형"), wait: 1.0)
        let q = app.textFields.element(boundBy: 0)
        if q.waitForExistence(timeout: 3) {
            tap(q, wait: 0.3)
            type(q, "첫 문장이 설득력 있는지", wait: 1.0)
        }
        tap(button("sendReview"), wait: 2.2)
        end()
    }

    func testTutorialAnswer() {
        tap(app.tabBars.buttons["이사회"], wait: 0.6)
        start()
        pause(1.8)
        tap(button("review-가격 페이지 카피"), wait: 2.4)
        tap(button("verdict-good"), wait: 1.0)
        let s = app.textFields["reviewSummary"]
        tap(s, wait: 0.3)
        type(s, "첫 문장이 바로 와닿아요", wait: 1.0)
        tap(button("sendAnswer"), wait: 2.0)
        end()
    }

    func testTutorialMeeting() {
        tap(app.tabBars.buttons["이사회"], wait: 0.6)
        start()
        pause(0.8)
        tap(button("nextMeeting"), wait: 2.6)
        scroll(up: true, wait: 1.6)
        tap(app.buttons["회의 모드"].firstMatch, wait: 2.4)
        let page = app.scrollViews.firstMatch
        swipe(page, left: true, wait: 2.0)
        end()
    }

    func testTutorialLounge() {
        tap(app.tabBars.buttons["라운지"], wait: 0.6)
        start()
        pause(2.4)
        tap(app.buttons["토론"].firstMatch, wait: 3.0)
        tap(app.buttons["글"].firstMatch, wait: 2.2)
        tap(app.buttons["소식"].firstMatch, wait: 1.2)
        tap(button("plusButton"), wait: 2.2)
        close()
        end()
    }

    func testTutorialCloseDay() {
        tap(button("checkInButton"), wait: 1.0)
        tap(button("confirmCheckIn"), wait: 1.0)
        app.buttons["세션 종료"].firstMatch.tap(); pause(1.2)
        // 저녁이면 세션 종료 시 마감 시트가 자동으로 열린다 → 닫고 카드에서 다시 여는 장면으로 통일
        if button("confirmClose").exists { close() }
        app.swipeUp(); pause(0.6)
        start()
        pause(0.6)
        tap(button("closeDayButton"), wait: 2.8)
        tap(button("confirmClose"), wait: 2.4)
        end(1.5)
    }

    func testTutorialSettings() {
        start()
        pause(0.6)
        tap(button("profileButton"), wait: 2.4)
        scroll(up: true, wait: 2.0)
        end()
    }

    // MARK: - 단순 모드 장면 (튜토리얼 v2)

    var input: XCUIElement { app.textFields["pledgeInput"] }

    func testSimpleAdd() {
        start()
        pause(1.0)
        tap(input, wait: 0.5)
        type(input, "금요일까지 #수학앱 가격 실험 정리", wait: 2.0)
        tap(button("addButton"), wait: 1.2)
        type(input, "학부모 설명회 자료", wait: 0.8)
        tap(button("datePickerButton"), wait: 2.2)
        tap(button("confirmDate"), wait: 1.0)
        tap(button("addButton"), wait: 1.2)
        app.swipeDown(velocity: .fast); pause(0.8)
        end(1.0)
    }

    func testSimpleDaily() {
        start()
        pause(0.8)
        tap(input, wait: 0.4)
        type(input, "매일 기출 30문제 일요일까지", wait: 2.0)
        tap(button("addButton"), wait: 2.0)
        app.swipeDown(velocity: .fast); pause(0.6)
        scroll(up: true, wait: 1.0)
        tap(button("bucket-내일"), wait: 1.6)
        tap(button("bucket-이번 주"), wait: 2.0)
        end()
    }

    func testSimpleComplete() {
        start()
        pause(1.0)
        tap(button("check-대기자 폼 배포"), wait: 2.0)
        tap(button("undoButton"), wait: 1.6)
        tap(button("check-대기자 폼 배포"), wait: 1.6)
        let row = app.cells.containing(.staticText, identifier: "학부모 인터뷰 2명").firstMatch
        swipe(row, left: true, wait: 2.0)
        end()
    }

    func testSimpleFocus() {
        start()
        pause(1.0)
        tap(button("start-온보딩 3단계 화면 완성"), wait: 4.0)
        tap(button("focusStop"), wait: 1.2)
        tap(app.buttons["완료"].firstMatch, wait: 2.0)
        end()
    }

    func testSimpleCrew() {
        start()
        pause(1.0)
        tap(button("member-형"), wait: 3.0)
        close()
        longPress(button("member-지윤"), wait: 1.6)
        tap(app.buttons["응원하기 👏"].firstMatch, wait: 2.0)
        end()
    }

    func testSimpleLook() {
        start()
        pause(0.8)
        let title = app.staticTexts["학부모 인터뷰 2명"].firstMatch
        longPress(title, wait: 1.6)
        tap(app.buttons["봐 줘"].firstMatch, wait: 1.2)
        tap(app.buttons["형"].firstMatch, wait: 2.0)
        scroll(up: true, wait: 1.0)
        tap(button("good-가격 페이지 카피"), wait: 2.0)
        end()
    }

    func testSimpleSettings() {
        start()
        pause(0.6)
        tap(button("profileButton"), wait: 2.2)
        scroll(up: true, wait: 2.4)
        end()
    }

    func testSimpleShare() {
        start()
        pause(0.6)
        tap(app.tabBars.buttons["공유"], wait: 2.4)
        scroll(up: true, wait: 1.4)
        scroll(up: false, wait: 0.6)
        tap(button("plusButton"), wait: 2.4)
        close()
        end()
    }
}
