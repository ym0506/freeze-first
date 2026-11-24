import XCTest

/// Walks through the app the way a person would, slowly enough to be recorded.
/// It doubles as an end-to-end check that the real flow works with whichever
/// models the device has: on-device when Apple Intelligence is on, and the
/// consented cloud read when it is not.
///
///   scripts/sim.sh demo <output.mp4> [en|ko]
final class DemoWalkthrough: XCTestCase {
  private var app: XCUIApplication!
  private var language = "en"

  private func pause(_ seconds: TimeInterval) {
    Thread.sleep(forTimeInterval: seconds)
  }

  /// A timestamp in the test log, so captions can be laid over the recording
  /// at the moment each part starts (scripts/make_video.py). A key that starts
  /// with "cut:" marks a stretch of waiting that the video leaves out; it ends
  /// at the next mark.
  private func mark(_ key: String) {
    print("DEMOMARK \(Date().timeIntervalSince1970) \(key)")
  }

  private func t(_ en: String, _ ko: String) -> String { language == "ko" ? ko : en }

  private func slowScroll(_ times: Int = 1, hold: TimeInterval = 1.6, by fraction: CGFloat = 0.38) {
    for _ in 0..<times {
      let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72))
      let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72 - fraction))
      from.press(forDuration: 0.05, thenDragTo: to, withVelocity: 260, thenHoldForDuration: 0.1)
      pause(hold)
    }
  }

  private func reveal(_ element: XCUIElement, tries: Int = 10) {
    var left = tries
    while !(element.exists && element.isHittable) && left > 0 {
      slowScroll(1, hold: 0.5)
      left -= 1
    }
  }

  /// Reads the text on the first screen and, when the on-device model gives no
  /// answer, goes through the consent sheet to the cloud. Returns true when the
  /// cloud was used.
  @discardableResult
  private func readAndConfirm(showConsentFor seconds: TimeInterval) -> Bool {
    let read = app.buttons["readButton"]
    reveal(read)
    read.tap()
    mark("cut:reading")
    XCTAssertTrue(app.buttons["showStepsButton"].waitForExistence(timeout: 90))
    let cloudOffer = app.buttons["cloudReadButton"]
    guard cloudOffer.waitForExistence(timeout: 2) else { return false }
    if seconds > 0 { mark("noDevice") }
    pause(seconds > 0 ? 8 : 1)
    cloudOffer.tap()
    let send = app.buttons["consentSendButton"]
    XCTAssertTrue(send.waitForExistence(timeout: 10))
    if seconds > 0 { mark("consent") }
    pause(max(1, seconds))
    send.tap()
    pause(1.2)
    mark("cut:cloudRead")
    // The badge changes when the cloud answer has been checked.
    XCTAssertTrue(
      app.staticTexts[t("Cloud (Gemini)", "클라우드(Gemini)")].waitForExistence(timeout: 120),
      "the cloud read did not come back"
    )
    pause(0.8)
    return true
  }

  func testWalkthrough() throws {
    language = ProcessInfo.processInfo.environment["DEMO_LANG"] ?? "en"
    continueAfterFailure = true
    app = XCUIApplication()
    app.launchArguments = ["-fresh", "-lang", language]
    app.launch()
    // The app asks the on-device model one word at launch; give it time to
    // settle so the status card shows the truth before recording starts.
    pause(6)

    // 1. Write what happened (an example, so the recording types nothing private).
    mark("home")
    pause(2.5)
    app.buttons[t("Fake prosecutor", "검사 사칭")].tap()
    mark("write")
    pause(5.5)

    // 2. What was read. With no on-device answer the app says so and offers the
    //    cloud, showing the exact masked text first.
    let usedCloud = readAndConfirm(showConsentFor: 8)
    mark(usedCloud ? "review" : "reviewDevice")
    pause(6)
    slowScroll(2, hold: 2.2)
    let showSteps = app.buttons["showStepsButton"]
    reveal(showSteps)
    pause(0.8)
    showSteps.tap()

    // 3. The steps: who to call, what to say, the deadline, and where each came from.
    mark("plan")
    pause(8)
    // The plain-words rewrite of the law behind the call (hybrid model) sits
    // under the call buttons. In English it starts by itself; in Korean it is
    // asked for. Wait for it off camera, then bring it into view.
    mark("cut:hybridWait")
    let answered = app.staticTexts.matching(NSPredicate(format:
      "label BEGINSWITH 'This iPhone was tried first' OR label BEGINSWITH 'Answered on this iPhone' OR label BEGINSWITH 'The cloud model answered' OR label BEGINSWITH '이 아이폰이 먼저' OR label BEGINSWITH '이 아이폰에서 답' OR label BEGINSWITH '클라우드 모델이 답'"
    )).firstMatch
    if language == "ko" {
      let ask = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '공식 문장을 쉬운 말로'"))
      let button = ask.count > 1 ? ask.element(boundBy: 1) : ask.firstMatch
      reveal(button)
      button.tap()
    }
    XCTAssertTrue(answered.waitForExistence(timeout: 60), "the hybrid rewrite did not come back")
    reveal(answered)
    slowScroll(1, hold: 0.5, by: 0.12)
    mark("hybrid")
    pause(11)
    slowScroll(1, hold: 0.5, by: 0.30)
    mark("script")
    pause(7)
    mark("cut:toDeadline")
    let dueLabel = app.staticTexts.matching(
      NSPredicate(format: "label CONTAINS 'Due by' OR label CONTAINS '기한'")
    ).firstMatch
    reveal(dueLabel, tries: 12)
    mark("deadline")
    pause(6)

    // 4. The written statement. On the device when it answers; otherwise the
    //    person may switch on the cloud after seeing the masked text.
    mark("cut:toStatement")
    let statement = app.buttons["statementButton"]
    reveal(statement, tries: 16)
    statement.tap()
    pause(0.8)
    mark("statement")
    pause(2.5)
    let draft = app.buttons["draftButton"]
    if draft.waitForExistence(timeout: 5) {
      let needsCloud = app.staticTexts.matching(
        NSPredicate(format: "label CONTAINS 'needs the cloud option' OR label CONTAINS '클라우드 선택이 필요'")
      ).firstMatch.exists
      if needsCloud {
        app.switches["allowCloudToggle"].switches.firstMatch.tap()
        pause(6)
        reveal(draft)
      }
      draft.tap()
      pause(1.2)
      mark("cut:drafting")
      let editor = app.textViews["statementEditor"]
      XCTAssertTrue(editor.waitForExistence(timeout: 90), "no draft came back")
      pause(0.6)
      slowScroll(1, hold: 0.3, by: 0.42)
      mark("draft")
      pause(8)
    }

    // 5. What left this phone.
    mark("cut:toLedger")
    for _ in 0..<3 {
      app.navigationBars.buttons.firstMatch.tap()
      pause(0.7)
    }
    let ledger = app.buttons[t("What left this phone", "폰 밖으로 나간 것")]
    reveal(ledger)
    ledger.tap()
    pause(0.8)
    mark("ledger")
    XCTAssertTrue(app.staticTexts[t("Read your account", "내 글 읽기")].exists, "the ledger is empty")
    pause(8)

    // 6. A different fraud gets a different path: goods that never arrived are
    //    not covered by the freeze law.
    mark("cut:toGoods")
    app.navigationBars.buttons.firstMatch.tap()
    pause(0.8)
    let chip = app.buttons[t("Second-hand sale", "중고거래")]
    if chip.waitForExistence(timeout: 3) {
      chip.tap()
      pause(0.8)
      mark("goodsWrite")
      pause(4)
      readAndConfirm(showConsentFor: 0)
      mark("cut:goodsReview")
      let again = app.buttons["showStepsButton"]
      reveal(again)
      again.tap()
      pause(0.8)
      mark("goods")
      pause(8)
    }

    mark("end")
    pause(1)
    mark("stop")
  }
}
