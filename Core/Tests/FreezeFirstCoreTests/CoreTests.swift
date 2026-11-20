import XCTest
@testable import FreezeFirstCore

let testBanks = BankDirectory(version: "test", banks: [
  Bank(id: "kb", nameKo: "KB국민은행", nameEn: "KB Kookmin Bank",
       aliases: ["국민은행", "국민", "KB", "kookmin"],
       hotline: "1588-0000", hotlineSource: "https://example.test/kb", verifiedOn: "2026-11-20",
       open24h: true),
  Bank(id: "shinhan", nameKo: "신한은행", nameEn: "Shinhan Bank",
       aliases: ["신한은행", "신한", "shinhan"],
       hotline: "1577-0000", hotlineSource: "https://example.test/sh", verifiedOn: "2026-11-20"),
  Bank(id: "nh", nameKo: "NH농협은행", nameEn: "NH NongHyup Bank",
       aliases: ["농협은행", "농협", "NH", "nonghyup"]),
  Bank(id: "kakao", nameKo: "카카오뱅크", nameEn: "KakaoBank",
       aliases: ["카카오뱅크", "카뱅", "kakaobank", "kakao bank"]),
])

final class MoneyTests: XCTestCase {
  func amounts(_ s: String) -> [Int] { Parsers.money(in: s).map(\.amountKRW) }

  func testKoreanUnits() {
    XCTAssertEqual(amounts("320만 원을 보냈어요"), [3_200_000])
    XCTAssertEqual(amounts("320만원"), [3_200_000])
    XCTAssertEqual(amounts("1억 2천만 원"), [120_000_000])
    XCTAssertEqual(amounts("1억2000만원"), [120_000_000])
    XCTAssertEqual(amounts("5천만원"), [50_000_000])
    XCTAssertEqual(amounts("1.5억"), [150_000_000])
    XCTAssertEqual(amounts("50만"), [500_000])
    XCTAssertEqual(amounts("3천원"), [3_000])
  }

  func testDigitsWithWon() {
    XCTAssertEqual(amounts("3,200,000원 이체"), [3_200_000])
    XCTAssertEqual(amounts("4500000원"), [4_500_000])
  }

  func testEnglish() {
    XCTAssertEqual(amounts("I sent 3.2 million won"), [3_200_000])
    XCTAssertEqual(amounts("transferred 3,200,000 won"), [3_200_000])
    XCTAssertEqual(amounts("KRW 500,000 gone"), [500_000])
    XCTAssertEqual(amounts("₩1,250,000"), [1_250_000])
    XCTAssertEqual(amounts("about 800k won"), [800_000])
  }

  func testBareNumbersAreNotMoney() {
    XCTAssertEqual(amounts("10분 전에 전화가 왔어요"), [])
    XCTAssertEqual(amounts("계좌 110-234-567890"), [])
    XCTAssertEqual(amounts("called me 3 times"), [])
  }

  func testTwoAmounts() {
    XCTAssertEqual(amounts("처음에 100만 원, 다음에 250만 원"), [1_000_000, 2_500_000])
  }
}

final class TimeAndNumberTests: XCTestCase {
  func testMinutesAgo() {
    XCTAssertEqual(Parsers.minutesAgo(in: "10분 전에 보냈어요")?.minutes, 10)
    XCTAssertEqual(Parsers.minutesAgo(in: "2시간 전")?.minutes, 120)
    XCTAssertEqual(Parsers.minutesAgo(in: "about 20 minutes ago")?.minutes, 20)
    XCTAssertEqual(Parsers.minutesAgo(in: "an hour ago I sent it")?.minutes, 60)
    XCTAssertEqual(Parsers.minutesAgo(in: "방금 보냈는데")?.minutes, 0)
    XCTAssertNil(Parsers.minutesAgo(in: "어제 오후"))
  }

  func testAccountVersusPhone() {
    let t = "계좌 110-234-567890 로 보냈고 010-1234-5678 에서 전화가 왔어요"
    let found = Parsers.sensitiveNumbers(in: t)
    XCTAssertEqual(found.map(\.kind), [.account, .phone])
    XCTAssertEqual(Parsers.accountNumbers(in: t), ["110-234-567890"])
  }

  func testResidentAndCard() {
    let t = "주민번호 900101-1234567 카드 1234-5678-9012-3456"
    XCTAssertEqual(Parsers.sensitiveNumbers(in: t).map(\.kind), [.residentID, .card])
  }

  func testShortNumbersIgnored() {
    XCTAssertEqual(Parsers.accountNumbers(in: "2026-11-20 오후 3시, 112에 신고"), [])
  }

  func testQuoteContainment() {
    let t = "검사라는 사람이 전화해서 국민은행으로 320만 원을 보냈어요"
    XCTAssertTrue(Parsers.contains(t, quote: "320만 원"))
    XCTAssertTrue(Parsers.contains(t, quote: "320만원"))
    XCTAssertFalse(Parsers.contains(t, quote: "330만 원"))
    XCTAssertFalse(Parsers.contains(t, quote: ""))
  }
}

final class BankTests: XCTestCase {
  func testAliasesAndLongestWins() {
    let m = testBanks.mentions(in: "신한에서 카카오뱅크로 보냈어요")
    XCTAssertEqual(m.map(\.bankID), ["shinhan", "kakao"])
  }

  func testLatinAliasNeedsWordBoundary() {
    XCTAssertEqual(testBanks.mentions(in: "when he called").map(\.bankID), [])
    XCTAssertEqual(testBanks.mentions(in: "my NH account").map(\.bankID), ["nh"])
  }

  func testOnlyBank() {
    XCTAssertEqual(testBanks.onlyBank(in: "국민은행 계좌"), "kb")
    XCTAssertNil(testBanks.onlyBank(in: "국민에서 신한으로"))
    XCTAssertNil(testBanks.onlyBank(in: "은행"))
  }

  func testHotlineNeedsSourceAndDate() {
    XCTAssertEqual(testBanks.bank(id: "kb")?.verifiedHotline, "1588-0000")
    XCTAssertNil(testBanks.bank(id: "nh")?.verifiedHotline)
    let noDate = Bank(id: "x", nameKo: "x", nameEn: "x", aliases: [], hotline: "1234",
                      hotlineSource: "https://example.test")
    XCTAssertNil(noDate.verifiedHotline)
  }
}

final class MaskerTests: XCTestCase {
  func testMaskAndRestore() {
    let t = "110-234-567890 계좌로 보냈고 010-1234-5678 번호였어요. 또 110-234-567890."
    let r = Masker.mask(t)
    XCTAssertFalse(r.masked.contains("567890"))
    XCTAssertFalse(r.masked.contains("1234-5678"))
    XCTAssertTrue(r.masked.contains("[ACCOUNT-1]"))
    XCTAssertTrue(r.masked.contains("[PHONE-1]"))
    XCTAssertFalse(r.masked.contains("[ACCOUNT-2]"), "the same number gets the same placeholder")
    XCTAssertEqual(r.counts[.account], 1)
    XCTAssertTrue(Masker.isClean(r.masked))
    XCTAssertEqual(Masker.restore(r.masked, using: r.table), t)
  }

  func testAwkwardFormatsAreStillHidden() {
    let samples = [
      "카드 1234567890123456 을 불러줬어요",
      "주민번호 9001011234567",
      "+82 10 1234 5678 로 전화",
      "계좌 110 234 567890",
      "계좌 110.234.567890",
      "국민110-234-567890으로",
    ]
    for t in samples {
      let r = Masker.mask(t)
      XCTAssertFalse(r.isEmpty, t)
      XCTAssertTrue(Masker.isClean(r.masked), r.masked)
      XCTAssertEqual(Masker.restore(r.masked, using: r.table), t)
      let longRun = r.masked.range(of: #"[0-9]{6,}"#, options: .regularExpression)
      XCTAssertNil(longRun, r.masked)
    }
  }

  func testAmountsSurviveMasking() {
    let r = Masker.mask("320만 원을 3,200,000원으로 보냄")
    XCTAssertTrue(r.isEmpty)
    XCTAssertEqual(r.masked, "320만 원을 3,200,000원으로 보냄")
  }
}

final class VerifierTests: XCTestCase {
  let v = Verifier(banks: testBanks)
  let text = """
  10분 전에 검사라는 사람 전화를 받고 신한은행 제 계좌에서 국민은행 110-234-567890 으로 \
  320만 원을 보냈어요. 보내준 링크로 앱도 깔았어요.
  """

  func testAcceptsQuotedValues() {
    let d = ExtractionDraft(
      kind: "impersonation", kindQuote: "검사라는 사람", amountQuote: "320만 원",
      senderBankQuote: "신한은행 제 계좌", receiverBankQuote: "국민은행", whenQuote: "10분 전",
      paymentMethod: "bankTransfer", maliciousApp: "yes", maliciousAppQuote: "앱도 깔았어요",
      sharedIdentity: "unknown"
    )
    let r = v.verify(d, against: text)
    XCTAssertEqual(r.kind.value, .impersonation)
    XCTAssertEqual(r.amountKRW.value, 3_200_000)
    XCTAssertEqual(r.amountKRW.origin, .quoted)
    XCTAssertEqual(r.senderBankID.value, "shinhan")
    XCTAssertEqual(r.receiverBankID.value, "kb")
    XCTAssertEqual(r.receiverAccount.value, "110-234-567890")
    XCTAssertEqual(r.minutesSinceTransfer.value, 10)
    XCTAssertEqual(r.maliciousApp.value, .yes)
    XCTAssertEqual(r.sharedIdentity.value, .unknown)
  }

  func testRejectsQuotesThatAreNotInTheText() {
    let d = ExtractionDraft(
      kind: "loan", kindQuote: "대출 수수료", amountQuote: "500만 원",
      senderBankQuote: "카카오뱅크", receiverBankQuote: "농협",
      maliciousApp: "no", maliciousAppQuote: "앱은 안 깔았어요",
      sharedIdentity: "yes", sharedIdentityQuote: "신분증 사진을 보냈어요"
    )
    let r = v.verify(d, against: text)
    XCTAssertNil(r.kind.value, "a kind with an invented quote is dropped")
    XCTAssertEqual(r.amountKRW.value, 3_200_000, "code falls back to the one amount in the text")
    XCTAssertEqual(r.amountKRW.origin, .codeFound)
    XCTAssertNil(r.senderBankID.value)
    XCTAssertNil(r.receiverBankID.value)
    XCTAssertEqual(r.maliciousApp.value, .unknown)
    XCTAssertEqual(r.sharedIdentity.value, .unknown)
  }

  func testModelNeverSuppliesTheNumber() {
    // The quote exists but the model's own idea of the amount is ignored: code parses the quote.
    let d = ExtractionDraft(amountQuote: "320만 원을 보냈어요")
    XCTAssertEqual(v.verify(d, against: text).amountKRW.value, 3_200_000)
  }

  func testAmbiguousAmountIsLeftEmpty() {
    let two = "처음에 100만 원 보내고 다시 250만 원을 보냈어요"
    let r = v.verify(ExtractionDraft(), against: two)
    XCTAssertNil(r.amountKRW.value)
    XCTAssertEqual(r.amountKRW.origin, .missing)
  }

  func testSameWordsCannotBeBothBanks() {
    let t = "국민은행으로 50만 원 보냈어요"
    let d = ExtractionDraft(senderBankQuote: "국민은행", receiverBankQuote: "국민은행")
    let r = v.verify(d, against: t)
    XCTAssertNil(r.senderBankID.value)
    XCTAssertNil(r.receiverBankID.value)
  }

  func testCodeOnlyStillFindsNumbers() {
    let r = v.codeOnly(text)
    XCTAssertEqual(r.amountKRW.value, 3_200_000)
    XCTAssertEqual(r.receiverAccount.value, "110-234-567890")
    XCTAssertEqual(r.minutesSinceTransfer.value, 10)
    XCTAssertNil(r.kind.value)
    XCTAssertTrue(r.openQuestions.contains("kind"))
  }
}

final class PlannerTests: XCTestCase {
  func rulebook() -> Rulebook {
    let b = Bilingual(en: "x", ko: "x")
    let src = RuleSource(id: "s1", title: "Act", url: "https://example.test", quote: "q",
                         verifiedOn: "2026-11-20", status: "official")
    return Rulebook(
      version: "t", jurisdiction: "KR", disclaimer: b, holidays: ["2026-12-25"],
      holidaysSource: nil, sources: [src],
      steps: [
        RuleStep(id: "written", order: 30,
                 when: StepCondition(kinds: [.impersonation, .loan, .messenger, .unknown]),
                 title: b, body: b, calls: nil, script: nil,
                 deadline: StepDeadline(businessDays: 3, label: b), sourceIDs: ["s1"], links: nil),
        RuleStep(id: "freeze", order: 20,
                 when: StepCondition(kinds: [.impersonation, .loan, .messenger, .unknown]),
                 title: b, body: b,
                 calls: [StepCall(target: .receiverBank, number: nil, label: nil),
                         StepCall(target: .fixed, number: "112", label: nil)],
                 script: "freezeRequest", deadline: nil, sourceIDs: ["s1"], links: nil),
        RuleStep(id: "otherPhone", order: 10, when: StepCondition(maliciousApp: [.yes]),
                 title: b, body: b, calls: nil, script: nil, deadline: nil,
                 sourceIDs: ["s1"], links: nil),
        RuleStep(id: "goods", order: 20, when: StepCondition(kinds: [.goodsTrade]),
                 title: b, body: b, calls: nil, script: nil, deadline: nil,
                 sourceIDs: ["s1"], links: nil),
      ]
    )
  }

  func date(_ iso: String) -> Date {
    ISO8601DateFormatter().date(from: iso)!
  }

  func testBranchesByKindAndFlags() {
    let p = Planner(rulebook: rulebook(), banks: testBanks)
    var r = IncidentRecord()
    r.kind = Checked(value: .impersonation, origin: .quoted)
    r.maliciousApp = Checked(value: .yes, origin: .quoted)
    r.receiverBankID = Checked(value: "kb", origin: .quoted)
    let steps = p.plan(for: r, now: date("2026-11-20T03:00:00Z"), language: .en)
    XCTAssertEqual(steps.map(\.id), ["otherPhone", "freeze", "written"])
    XCTAssertEqual(steps[1].calls.map(\.number), ["1588-0000", "112"])
    XCTAssertNotNil(steps[1].script)

    r.kind = Checked(value: .goodsTrade, origin: .quoted)
    r.maliciousApp = Checked(value: .no, origin: .quoted)
    XCTAssertEqual(
      p.plan(for: r, now: date("2026-11-20T03:00:00Z"), language: .en).map(\.id), ["goods"]
    )
  }

  func testUnverifiedBankNumberIsNeverShown() {
    let p = Planner(rulebook: rulebook(), banks: testBanks)
    var r = IncidentRecord()
    r.kind = Checked(value: .loan, origin: .quoted)
    r.receiverBankID = Checked(value: "nh", origin: .quoted)
    let freeze = p.plan(for: r, now: Date(), language: .en).first { $0.id == "freeze" }!
    XCTAssertEqual(freeze.calls.map(\.number), ["112"])
    XCTAssertEqual(freeze.missingCalls.count, 1)
  }

  func testUnknownKindStillGetsTheFreezePath() {
    let p = Planner(rulebook: rulebook(), banks: testBanks)
    let steps = p.plan(for: IncidentRecord(), now: Date(), language: .ko)
    XCTAssertTrue(steps.map(\.id).contains("freeze"))
  }

  func testThreeBusinessDaysSkipsWeekendAndHoliday() {
    let cal = BusinessCalendar(holidays: ["2026-12-25"])
    // Friday 20 Nov 2026, noon in Seoul → Mon, Tue, Wed → 25 Nov.
    let fri = date("2026-11-20T03:00:00Z")
    XCTAssertEqual(cal.isoDay(cal.date(byAddingBusinessDays: 3, to: fri)), "2026-11-25")
    // Wednesday 23 Dec 2026 → Thu 24, (Fri 25 holiday), Mon 28, Tue 29.
    let wed = date("2026-12-23T03:00:00Z")
    XCTAssertEqual(cal.isoDay(cal.date(byAddingBusinessDays: 3, to: wed)), "2026-12-29")
  }

  func testDayIsCountedInSeoulTime() {
    let cal = BusinessCalendar(holidays: [])
    // 16:30 UTC on Thursday is already Friday 01:30 in Seoul.
    let lateThu = date("2026-11-19T16:30:00Z")
    XCTAssertEqual(cal.isoDay(cal.date(byAddingBusinessDays: 1, to: lateThu)), "2026-11-23")
  }

  func testLintCatchesMissingSources() {
    let b = Bilingual(en: "x", ko: "x")
    let bad = Rulebook(
      version: "t", jurisdiction: "KR", disclaimer: b, holidays: [], holidaysSource: nil,
      sources: [RuleSource(id: "s1", title: "t", url: "", quote: "", verifiedOn: "",
                           status: "official")],
      steps: [RuleStep(id: "a", order: 1, when: nil, title: b, body: b,
                       calls: [StepCall(target: .fixed, number: nil, label: nil)], script: nil,
                       deadline: nil, sourceIDs: ["nope"], links: nil)]
    )
    XCTAssertEqual(bad.lint().count, 4)
    XCTAssertEqual(rulebook().lint(), [])
  }
}

final class ScriptAndGuardTests: XCTestCase {
  func testWonFormatting() {
    XCTAssertEqual(Format.wonKorean(3_200_000), "320만 원")
    XCTAssertEqual(Format.wonKorean(120_000_000), "1억 2,000만 원")
    XCTAssertEqual(Format.wonKorean(3_205_000), "320만 5,000 원")
    XCTAssertEqual(Format.wonKorean(3_500), "3,500원")
    XCTAssertEqual(Format.wonDigits(3_200_000), "3,200,000")
  }

  func testScriptUsesOnlyRecordFacts() {
    var r = IncidentRecord()
    r.amountKRW = Checked(value: 3_200_000, origin: .quoted)
    r.senderBankID = Checked(value: "shinhan", origin: .quoted)
    r.receiverBankID = Checked(value: "kb", origin: .quoted)
    r.receiverAccount = Checked(value: "110-234-567890", origin: .codeFound)
    r.minutesSinceTransfer = Checked(value: 10, origin: .quoted)
    let s = CallScript.freezeRequest(record: r, banks: testBanks)
    XCTAssertTrue(s.korean.contains("320만 원"))
    XCTAssertTrue(s.korean.contains("KB국민은행 110-234-567890 계좌로"))
    XCTAssertTrue(s.korean.contains("지급정지를 요청합니다"))
    XCTAssertTrue(s.english.contains("3,200,000 won"))
    XCTAssertEqual(s.gaps, [])
    let allowed = "3200000 320 110-234-567890 10"
    XCTAssertEqual(Guards.inventedNumbers(in: s.korean + s.english, source: allowed), [])
  }

  func testScriptMarksGaps() {
    let s = CallScript.freezeRequest(record: IncidentRecord(), banks: testBanks)
    XCTAssertEqual(Set(s.gaps), ["amount", "senderBank", "receiverBank", "receiverAccount"])
    XCTAssertTrue(s.korean.contains("(금액)"))
  }

  func testInventedNumbers() {
    let source = "3영업일 이내에 서면으로 신청합니다. 112"
    XCTAssertEqual(Guards.inventedNumbers(in: "3영업일 안에 서류를 냅니다. 112", source: source), [])
    XCTAssertEqual(
      Guards.inventedNumbers(in: "5영업일 안에 1588-9999로 전화", source: source), ["15889999", "5"]
    )
  }

  func testPlaceholdersMustSurvive() {
    XCTAssertEqual(
      Guards.missingPlaceholders(in: "저는 [ACCOUNT-1] 계좌로 보냈습니다",
                                 expected: ["[ACCOUNT-1]", "[PHONE-1]"]),
      ["[PHONE-1]"]
    )
  }

  func testInstructionsFitOnDevice() {
    // On-device requests are limited to 4,096 tokens; leave room for the account and the answer.
    XCTAssertLessThan(Guards.roughTokens(Prompts.readAccount), 1_200)
  }
}

final class ScoringTests: XCTestCase {
  func testWrongIsSeparateFromMissed() {
    var r = IncidentRecord()
    r.kind = Checked(value: .loan, origin: .quoted)
    r.amountKRW = Checked(value: 1_000_000, origin: .quoted)
    let e = EvalCase.Expected(
      kind: .impersonation, amountKRW: 1_000_000, senderBankID: "kb", receiverBankID: nil,
      receiverAccountDigits: nil, minutesSinceTransfer: nil, maliciousApp: .yes,
      sharedIdentity: .unknown
    )
    let o = Scoring.score(r, against: e)
    XCTAssertEqual(o["kind"], .wrong)
    XCTAssertEqual(o["amount"], .correct)
    XCTAssertEqual(o["senderBank"], .missed)
    XCTAssertEqual(o["receiverBank"], .correct)
    XCTAssertEqual(o["maliciousApp"], .missed)
    XCTAssertEqual(o["sharedIdentity"], .correct)
    let s = Scoring.summarize([CaseScore(caseID: "a", engine: .none, outcomes: o, seconds: 1)])
    XCTAssertEqual(s.wrong, 1)
    XCTAssertEqual(s.missed, 2)
    XCTAssertEqual(s.total, 8)
  }
}
