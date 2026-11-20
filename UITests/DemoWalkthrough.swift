import XCTest

/// Walks through the app the way a person would, slowly enough to be recorded.
/// It doubles as an end-to-end check that the real flow works with whichever
/// models the device has: on-device when Apple Intelligence is on, and the
/// consented cloud read when it is not.
///
///   scripts/sim.sh demo <output.mp4> [en|ko]
final class DemoWalkthrough: XCTestCase {
  private var app: XCUIApplication!

  private func pause(_ seconds: TimeInterval) {
    Thread.sleep(forTimeInterval: seconds)
  }

  /// A timestamp in the test log, so captions can be laid over the recording
  /// at the moment each part starts (scripts/make_video.py).
  private func mark(_ key: String) {
    print("DEMOMARK \(Date().timeIntervalSince1970) \(key)")
  }

  private func slowScroll(_ times: Int = 1, hold: TimeInterval = 1.6) {
    for _ in 0..<times {
      let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72))
      let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.34))
      from.press(forDuration: 0.05, thenDragTo: to, withVelocity: 260, thenHoldForDuration: 0.1)
      pause(hold)
    }
  }

  private func reveal(_ element: XCUIElement, tries: Int = 8) {
    var left = tries
    while !(element.exists && element.isHittable) && left > 0 {
      slowScroll(1, hold: 0.6)
      left -= 1
    }
  }

  func testWalkthrough() throws {
    let language = ProcessInfo.processInfo.environment["DEMO_LANG"] ?? "en"
    continueAfterFailure = true
    app = XCUIApplication()
    app.launchArguments = ["-fresh", "-lang", language]
    app.launch()
    mark("home")
    pause(4)

    // 1. Write what happened (an example, so the recording types nothing private).
    app.buttons[language == "ko" ? "검사 사칭" : "Fake prosecutor"].tap()
    mark("write")
    pause(5)
    let read = app.buttons["readButton"]
    reveal(read)
    read.tap()

    // 2. What was read. With no on-device answer the app says so and offers the
    //    cloud, showing the exact masked text first.
    let showSteps = app.buttons["showStepsButton"]
    let cloudOffer = app.buttons["cloudReadButton"]
    XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 60))
    if cloudOffer.waitForExistence(timeout: 2) {
      mark("noDevice")
      pause(5)
      cloudOffer.tap()
      mark("consent")
      let send = app.buttons["consentSendButton"]
      XCTAssertTrue(send.waitForExistence(timeout: 10))
      pause(7)
      send.tap()
      // The badge changes when the cloud answer has been checked.
      let cloudBadge = app.staticTexts[language == "ko" ? "클라우드(Gemini)" : "Cloud (Gemini)"]
      _ = cloudBadge.waitForExistence(timeout: 200)
      mark("review")
      pause(6)
    } else {
      mark("reviewDevice")
      pause(7)
    }
    slowScroll(2, hold: 2.2)
    reveal(showSteps)
    pause(1)
    showSteps.tap()
    mark("plan")

    // 3. The steps: who to call, what to say, the deadline, and where each came from.
    pause(5)
    mark("script")
    slowScroll(1, hold: 4)
    // The public lane: official wording only, through Firebase AI Logic's hybrid model.
    let plainButtons = app.buttons.matching(NSPredicate(
      format: "label BEGINSWITH 'Put the official wording' OR label BEGINSWITH '공식 문장을 쉬운 말로'"
    ))
    // The second card is the call to the bank, whose source is the law itself.
    let plain = plainButtons.count > 1 ? plainButtons.element(boundBy: 1) : plainButtons.firstMatch
    if plain.exists {
      reveal(plain)
      mark("hybrid")
      pause(1)
      plain.tap()
      pause(9)
      slowScroll(1, hold: 4)
    }
    mark("deadline")
    slowScroll(2, hold: 2.4)

    // 4. The written statement. On the device when it answers; otherwise the
    //    person may switch on the cloud after seeing the masked text.
    let statement = app.buttons["statementButton"]
    reveal(statement, tries: 16)
    statement.tap()
    mark("statement")
    pause(2.5)
    let draft = app.buttons["draftButton"]
    if draft.waitForExistence(timeout: 5) {
      let needsCloud = app.staticTexts.matching(
        NSPredicate(format: "label CONTAINS 'needs the cloud option' OR label CONTAINS '클라우드 선택이 필요'")
      ).firstMatch.exists
      if needsCloud {
        app.switches["allowCloudToggle"].switches.firstMatch.tap()
        pause(5)
        reveal(draft)
      }
      draft.tap()
      pause(11)
      slowScroll(1, hold: 3)
    }

    // 5. What left this phone.
    app.navigationBars.buttons.firstMatch.tap()
    pause(1)
    app.navigationBars.buttons.firstMatch.tap()
    pause(1)
    app.navigationBars.buttons.firstMatch.tap()
    pause(1.5)
    let ledger = app.buttons[language == "ko" ? "폰 밖으로 나간 것" : "What left this phone"]
    reveal(ledger)
    ledger.tap()
    mark("ledger")
    pause(7)
    mark("end")
    pause(8)
    mark("stop")
  }
}
