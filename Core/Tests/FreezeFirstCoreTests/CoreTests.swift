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
  Bank(id: "kbank", nameKo: "케이뱅크", nameEn: "K bank", aliases: ["케이뱅크", "k bank", "kbank"]),
  Bank(id: "woori", nameKo: "우리은행", nameEn: "Woori Bank", aliases: ["우리은행", "woori"]),
  Bank(id: "suhyup", nameKo: "Sh수협은행", nameEn: "Suhyup Bank", aliases: ["수협은행", "수협", "suhyup"]),
  Bank(id: "cu", nameKo: "신협", nameEn: "Shinhyup", aliases: ["신협", "shinhyup"]),
  Bank(id: "hana", nameKo: "하나은행", nameEn: "Hana Bank", aliases: ["하나은행", "hana bank"]),
  Bank(id: "toss", nameKo: "토스뱅크", nameEn: "Toss Bank", aliases: ["토스뱅크", "toss bank"]),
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

  func testSectionsAndShorthand() {
    XCTAssertEqual(amounts("3천5백만원"), [35_000_000])
    XCTAssertEqual(amounts("3천500만원"), [35_000_000])
    XCTAssertEqual(amounts("1천500만원을 송금"), [15_000_000])
    XCTAssertEqual(amounts("2억5천"), [250_000_000])
    XCTAssertEqual(amounts("1억 2천"), [120_000_000])
    XCTAssertEqual(amounts("2억 5천만원"), [250_000_000])
    XCTAssertEqual(amounts("3천 만원"), [30_000_000])
    XCTAssertEqual(amounts("3백50만원"), [3_500_000])
    XCTAssertEqual(amounts("10만 5천원"), [105_000])
    XCTAssertEqual(amounts("5백만원"), [5_000_000])
    XCTAssertEqual(amounts("0.5억"), [50_000_000])
    XCTAssertEqual(amounts("1,000만원"), [10_000_000])
  }

  func testThingsThatLookLikeMoneyButAreNot() {
    for t in [
      "2천5백", "5만원권 400장을 건넸어요", "3~4천만원", "2,3백만원",
      "비밀번호 1234만 알려줬어요", "뒷자리 7890만 기억나요", "1588-1234 원격제어 앱",
      "010-1234-5678 원래 번호", "피해자가 3만 명이라고", "3.200.000 won", "1.000만원",
      "in 2026 won't matter", "110-234-567890 won", "500 wonderful",
    ] {
      XCTAssertEqual(amounts(t), [], t)
    }
  }

  func testHugeNumbersDoNotCrash() {
    for t in [
      "국민은행 110234567890 억울해요", "계좌 110234567890억 아니고",
      "카드번호 9410123456789012만 불러줬어요", "99999999999999999999원",
      "sent 99999999999999999999 won",
    ] {
      XCTAssertEqual(amounts(t), [], t)
    }
  }

  func testTwoAmounts() {
    XCTAssertEqual(amounts("처음에 100만 원, 다음에 250만 원"), [1_000_000, 2_500_000])
  }
}

final class TimeAndNumberTests: XCTestCase {
  func testMinutesAgo() {
    XCTAssertEqual(Parsers.onlyTime(in: "10분 전에 보냈어요")?.minutes, 10)
    XCTAssertEqual(Parsers.onlyTime(in: "2시간 전")?.minutes, 120)
    XCTAssertEqual(Parsers.onlyTime(in: "about 20 minutes ago")?.minutes, 20)
    XCTAssertEqual(Parsers.onlyTime(in: "an hour ago I sent it")?.minutes, 60)
    XCTAssertEqual(Parsers.onlyTime(in: "방금 보냈는데")?.minutes, 0)
    XCTAssertNil(Parsers.onlyTime(in: "어제 오후"))
    XCTAssertEqual(Parsers.onlyTime(in: "1시간 30분 전에 보냈어요")?.minutes, 90)
    XCTAssertEqual(Parsers.onlyTime(in: "2 hours and 15 minutes ago")?.minutes, 135)
    XCTAssertEqual(Parsers.onlyTime(in: "1 hour 30 minutes ago")?.minutes, 90)
    XCTAssertEqual(Parsers.onlyTime(in: "이틀 전")?.minutes, nil)
    // Two different times: code cannot tell which is the transfer.
    XCTAssertNil(Parsers.onlyTime(in: "10분 전에 전화가 왔고 방금 보냈어요"))
    // A deadline, not a time ago.
    XCTAssertNil(Parsers.onlyTime(in: "11월 20일 전까지 보내라고 해서"))
    // Huge numbers do not crash and are not times.
    XCTAssertNil(Parsers.onlyTime(in: "9999999999999999일 전"))
  }

  func testAccountVersusPhone() {
    let t = "계좌 110-234-567890 로 보냈고 010-1234-5678 에서 전화가 왔어요"
    let found = Parsers.sensitiveNumbers(in: t)
    XCTAssertEqual(found.map(\.kind), [.account, .phone])
    XCTAssertEqual(Parsers.receivingAccount(in: t, bankAliases: []), "110-234-567890")
  }

  func testResidentAndCard() {
    let t = "주민번호 900101-1234567 카드 1234-5678-9012-3456"
    XCTAssertEqual(Parsers.sensitiveNumbers(in: t).map(\.kind), [.residentID, .card])
  }

  func testOnlyAReceivingAccountIsAccepted() {
    let aliases = testBanks.allAliases
    func account(_ t: String) -> String? { Parsers.receivingAccount(in: t, bankAliases: aliases) }
    XCTAssertEqual(account("국민은행 110-234-567890 으로 보냈어요"), "110-234-567890")
    XCTAssertNil(account("070-4123-5678 번호로 전화가 와서 300만원 보냈어요"))
    XCTAssertNil(account("0507-1234-5678 로 연락이 왔어요"))
    XCTAssertNil(account("+82 10-1234-5678 에서 전화"))
    XCTAssertNil(account("사업자등록번호 123-45-67890"))
    XCTAssertNil(account("송장번호 123456789012"))
    XCTAssertNil(account("제 신한 계좌 110-123-456789에서 300만원 보냈어요"))
    XCTAssertNil(account("2026-11-20 오후 3시, 112에 신고"))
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

  func testOrdinaryWordsAreNotBanks() {
    for t in [
      "계좌 하나 만들어서", "하나도 모르겠어요", "자신한테 보내라고", "확신한다고",
      "신한카드로 결제", "국민건강보험공단 직원", "국민연금", "KB증권", "NH투자증권 계좌로",
      "my friend Hana told me", "국민 여러분",
    ] {
      XCTAssertEqual(testBanks.mentions(in: t).map(\.bankID), [], t)
    }
    XCTAssertEqual(testBanks.mentions(in: "국민으로 보냈어요").map(\.bankID), ["kb"])
    XCTAssertEqual(testBanks.mentions(in: "신한에서 보냈고").map(\.bankID), ["shinhan"])
    XCTAssertEqual(testBanks.mentions(in: "KB 계좌로").map(\.bankID), ["kb"])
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
      "카드 1234567890123456 을 불러줬어요", "주민번호 9001011234567", "+82 10 1234 5678 로 전화",
      "계좌 110 234 567890", "계좌 110.234.567890", "국민110-234-567890으로",
      "010 - 1234 - 5678", "010\u{2013}1234\u{2013}5678", "010,1234,5678", "(02) 123-4567",
      "계좌 110/234/567890", "110_234_567890", "\u{FF11}\u{FF11}\u{FF10}-234-567890",
      "인증번호 482913", "비밀번호 1234 알려줌", "여권 M12345678", "OTP 123456",
    ]
    for t in samples {
      let r = Masker.mask(t)
      XCTAssertFalse(r.isEmpty, t)
      XCTAssertTrue(Masker.isClean(r.masked), r.masked)
      XCTAssertEqual(Masker.restore(r.masked, using: r.table), Masker.canonical(t))
      XCTAssertNil(r.masked.range(of: #"[0-9]{4,}"#, options: .regularExpression), r.masked)
    }
  }

  func testIsCleanIsAnIndependentCheck() {
    XCTAssertFalse(Masker.isClean("계좌 110 - 234 - 567890 으로"))
    XCTAssertFalse(Masker.isClean("1 1 0 2 3 4 5 6"))
    XCTAssertTrue(Masker.isClean("320만 원을 3,200,000원으로 [ACCOUNT-1] 에 보냄"))
  }

  func testAmountsSurviveMasking() {
    let r = Masker.mask("320만 원을 3,200,000원으로 보냄")
    XCTAssertTrue(r.isEmpty)
    XCTAssertEqual(r.masked, "320만 원을 3,200,000원으로 보냄")
  }
}

final class ReviewFindingTests: XCTestCase {
  func testDigitsFollowedByOnlyAreNotMoney() {
    XCTAssertEqual(Parsers.money(in: "생년월일 950101만 알려줬어요").count, 0)
    XCTAssertEqual(Parsers.money(in: "0212345678만 불러줬어요").count, 0)
    XCTAssertEqual(Parsers.money(in: "320만 보냈어요").map(\.amountKRW), [3_200_000])
    XCTAssertEqual(Parsers.money(in: "1500만 원 보냈어요").map(\.amountKRW), [15_000_000])
  }

  func testALongNumberNextToAnAmountIsStillHidden() {
    for t in [
      "국민은행 110 234 567890 320만원 보냈어요",
      "주문번호 20241105 45만원 결제했는데 물건이 안 와요",
      "생년월일 950101 50만원 보냈어요",
    ] {
      let m = Masker.mask(t)
      XCTAssertFalse(m.table.isEmpty, t)
      XCTAssertTrue(Masker.isClean(m.masked), t)
      XCTAssertEqual(Parsers.money(in: m.masked).count, 1, t)
    }
  }
}

final class ListNumberTests: XCTestCase {
  func testListMarkersAreNotCountedAsAddedNumbers() {
    let source = "피해금을 송금한 금융회사 또는 입금받은 금융회사 콜센터에 즉시 전화하여 지급정지 신청 (경찰청 112)"
    let rewrite = "1. 돈을 보낸 은행이나 받은 은행에 바로 전화하세요.\n2) 지급정지를 신청하세요.\n경찰 112에도 전화할 수 있습니다."
    let plain = Guards.withoutListNumbers(rewrite)
    XCTAssertTrue(plain.hasPrefix("- 돈을 보낸"))
    XCTAssertEqual(Guards.inventedNumbers(in: plain, source: source), [])
    // A number inside a sentence is still caught.
    let bad = Guards.withoutListNumbers("1. 30분 안에 전화하세요.")
    XCTAssertEqual(Guards.inventedNumbers(in: bad, source: source), ["30"])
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

  func testABankIsPlacedOnlyWhenTheWordsSayWhichSide() {
    // Named, but nothing says whose bank it is: neither side, and the person is asked.
    let t = "대출해준다 해서 수수료 45만원 보냈는데 잠수탔어요.. 케이뱅크인데 돌려받을수 있나요"
    let r = v.verify(ExtractionDraft(senderBankQuote: "케이뱅크"), against: t)
    XCTAssertNil(r.senderBankID.value)
    XCTAssertEqual(r.unplacedBankIDs, ["kbank"])
    let en = "Paid 1.2 million won on Monday. It was Woori Bank."
    let r2 = v.verify(ExtractionDraft(receiverBankQuote: "Woori Bank"), against: en)
    XCTAssertNil(r2.receiverBankID.value)
    XCTAssertEqual(r2.unplacedBankIDs, ["woori"])
    let uses = "링크를 눌렀는데 돈은 아직 안 나갔어요 신한은행 쓰는데 뭘 해야하나요"
    XCTAssertNil(v.verify(ExtractionDraft(senderBankQuote: "신한은행"), against: uses).senderBankID.value)
  }

  func testWordsThatShowTheSide() {
    let cases: [(String, String, String, String?, String?)] = [
      ("제 국민은행 계좌에서 신한은행 110-234-567890으로 320만 원 보냈어요", "국민은행", "신한은행", "kb", "shinhan"),
      ("알려준 계좌로 700만원 입금했습니다. 수협 계좌였고 번호는 1010-2345-6789 에요", "", "수협", nil, "suhyup"),
      ("신협 계좌 131-012-345678로 150만원 보내고", "", "신협", nil, "cu"),
      ("전부 제 하나은행 계좌에서 보냈고 받는 계좌는 매번 달랐어요", "하나은행", "", "hana", nil),
      ("토스뱅크 1000-1234-5678 로 보냈고 조금 전이에요", "", "토스뱅크", nil, "toss"),
      ("I sent 3.2 million won from my Kookmin account to NH account 301-0123-4567-81.", "Kookmin", "NH", "kb", "nh"),
      ("I sent 900,000 won 10 minutes ago to Shinhan 110-345-678901", "", "Shinhan", nil, "shinhan"),
    ]
    for (t, s, r, wantS, wantR) in cases {
      let rec = v.verify(ExtractionDraft(senderBankQuote: s, receiverBankQuote: r), against: t)
      XCTAssertEqual(rec.senderBankID.value, wantS, t)
      XCTAssertEqual(rec.receiverBankID.value, wantR, t)
      XCTAssertNil(rec.unplacedBankIDs, t)
    }
  }

  func testBanksNamedWithoutAModelAreListedNotPlaced() {
    // No model: code does not decide the side, even with clear words. It lists the banks.
    let t = "제 신한은행 계좌에서 국민은행 110-234-567890으로 320만 원 보냈어요"
    let r = v.codeOnly(t)
    XCTAssertNil(r.senderBankID.value)
    XCTAssertNil(r.receiverBankID.value)
    XCTAssertEqual(r.unplacedBankIDs, ["shinhan", "kb"])
  }

  func testWordsThatDoNotShowTheSide() {
    // Each of these names a bank; none says the money went to it or left it.
    let receiverClaims: [(String, String)] = [
      ("농협으로 50만원 보냈어요", "농협"),                 // to it, or by way of it
      ("토스뱅크로 300만원 이체했는데", "토스뱅크"),
      ("국민은행 직원이라는 사람이 알려준 110-234-567890 계좌로 320만원 보냈어요", "국민은행"),
      ("I lost 500,000 won and then went to Shinhan Bank to report it", "Shinhan"),
      ("I reported it to Kookmin Bank already", "Kookmin"),
      ("I logged into Shinhan and sent 300,000 won", "Shinhan"),
      ("신한은행 제 통장 번호는 110-234-567890 이고 300만원 보냈어요", "신한은행"),
    ]
    for (t, q) in receiverClaims {
      XCTAssertNil(v.verify(ExtractionDraft(receiverBankQuote: q), against: t).receiverBankID.value, t)
    }
    // "어제", "이제", "실제", "아내" end in what looks like "제 " or "내 ".
    for t in ["어제 국민은행 110-234-567890으로 320만 원 보냈어요", "아내 카카오뱅크 계좌로 50만원 보냈어요"] {
      let q = t.contains("국민") ? "국민은행" : "카카오뱅크"
      XCTAssertNil(v.verify(ExtractionDraft(senderBankQuote: q), against: t).senderBankID.value, t)
      XCTAssertNotNil(v.verify(ExtractionDraft(receiverBankQuote: q), against: t).receiverBankID.value, t)
    }
    // "to a Kookmin account from my Shinhan account": Kookmin received.
    let en = "I sent 1,000,000 won to a Kookmin account from my Shinhan account"
    let r = v.verify(ExtractionDraft(senderBankQuote: "Shinhan", receiverBankQuote: "Kookmin"), against: en)
    XCTAssertEqual(r.senderBankID.value, "shinhan")
    XCTAssertEqual(r.receiverBankID.value, "kb")
  }

  func testMyOwnAccountNumberIsNotTheReceivingAccount() {
    let own = [
      "신한은행 통장 110-234-567890 에서 국민은행으로 320만원 보냈어요",
      "신한은행 110-234-567890 계좌에서 국민은행으로 320만원 보냈어요",
      "I sent 2,000,000 won from Shinhan account 110-234-567890 to a Kookmin account",
    ]
    for t in own { XCTAssertNil(v.codeOnly(t).receiverAccount.value, t) }
    // The other way round still works.
    XCTAssertEqual(
      v.codeOnly("I sent 900,000 won from my Shinhan account to Kookmin 110-345-678901").receiverAccount.value,
      "110-345-678901"
    )
    XCTAssertEqual(
      v.codeOnly("제 신한은행 계좌에서 국민은행 110-234-567890으로 320만 원 보냈어요").receiverAccount.value,
      "110-234-567890"
    )
  }

  func testWordsThatOnlyLookLikeBanksAreNotListed() {
    for t in [
      "문자 링크 하나로 500만원을 잃었어요",
      "우체국에서 온 문자 링크를 눌렀더니 300만원이 빠져나갔어요",
      "국민은행 직원이라는 사람 전화를 받고 500만원을 보냈어요",
      "국민으로서 너무 화가 납니다",
    ] {
      XCTAssertNil(v.codeOnly(t).unplacedBankIDs, t)
    }
    XCTAssertEqual(v.codeOnly("국민은행 계좌로 50만원 보냈어요").unplacedBankIDs, ["kb"])
  }

  func testTheSameAmountTwiceIsOneTransferUnlessTheWordsSayAgain() {
    let once = "320만 원을 보냈어요. 그 320만 원 돌려받을 수 있나요?"
    let d = ExtractionDraft(amountQuote: "320만 원", moreAmountQuotes: ["320만 원"])
    XCTAssertEqual(v.verify(d, against: once).amountKRW.value, 3_200_000)
    let again = "100만원 보냈고 100만원 더 보냈어요"
    let d2 = ExtractionDraft(amountQuote: "100만원", moreAmountQuotes: ["100만원"])
    XCTAssertEqual(v.verify(d2, against: again).amountKRW.value, 2_000_000)
  }

  func testAModelCannotSwapTheSides() {
    // The words say Kookmin is the person's own bank; calling it the receiver gets nothing.
    let t = "제 국민은행 계좌에서 320만 원 보냈어요"
    let r = v.verify(ExtractionDraft(receiverBankQuote: "국민은행"), against: t)
    XCTAssertNil(r.receiverBankID.value)
    XCTAssertEqual(r.unplacedBankIDs, ["kb"])
    // "로그인" is not "로".
    let login = "국민은행 로그인이 안돼서 상담원이라는 사람한테 50만원 보냈어요"
    XCTAssertNil(v.verify(ExtractionDraft(receiverBankQuote: "국민은행"), against: login).receiverBankID.value)
  }

  func testAPartOfANumberIsNotAccepted() {
    // "20만 원" is inside "320만 원" but is not an amount the text states.
    let d = ExtractionDraft(amountQuote: "20만 원", whenQuote: "0분 전")
    let r = v.verify(d, against: text)
    XCTAssertNil(r.amountKRW.value)
    XCTAssertNil(r.minutesSinceTransfer.value)
    let digits = "3,200,000원을 15분 전에 보냈어요"
    let r2 = v.verify(ExtractionDraft(amountQuote: "200,000원", whenQuote: "5분 전"), against: digits)
    XCTAssertNil(r2.amountKRW.value)
    XCTAssertNil(r2.minutesSinceTransfer.value)
  }

  func testAQuoteWithTwoAmountsIsNotAccepted() {
    let t = "3천만원 대출해준다고 해서 수수료 50만원 보냈어요"
    let r = v.verify(ExtractionDraft(amountQuote: t), against: t)
    XCTAssertNil(r.amountKRW.value)
    let r2 = v.verify(ExtractionDraft(amountQuote: "수수료 50만원"), against: t)
    XCTAssertEqual(r2.amountKRW.value, 500_000)
  }

  func testAmountsSentMoreThanOnceAreAddedByCode() {
    let t = "신협 계좌로 150만원 보내고, 조금 있다가 또 95만원 보내달라 해서 그것도 보냈어요"
    let d = ExtractionDraft(amountQuote: "150만원", moreAmountQuotes: ["95만원"])
    let r = v.verify(d, against: t)
    XCTAssertEqual(r.amountKRW.value, 2_450_000)
    XCTAssertEqual(r.amountKRW.quote, "150만원 + 95만원")
    let en = "Paid 1.2 million won on Monday and another 800,000 won on Wednesday."
    let r2 = v.verify(
      ExtractionDraft(amountQuote: "1.2 million won", moreAmountQuotes: ["800,000 won"]), against: en
    )
    XCTAssertEqual(r2.amountKRW.value, 2_000_000)
  }

  func testAnAmountCountsOnlyAsOftenAsTheTextStatesIt() {
    let t = "150만원 보내고 또 95만원 보냈어요"
    // The same amount twice, when the text states it once: no total.
    let twice = ExtractionDraft(amountQuote: "150만원", moreAmountQuotes: ["150만원"])
    XCTAssertNil(v.verify(twice, against: t).amountKRW.value)
    // Stated twice, counted twice.
    let t2 = "100만원 보내고 다음 날 또 100만원 보냈어요"
    let both = ExtractionDraft(amountQuote: "100만원", moreAmountQuotes: ["100만원"])
    XCTAssertEqual(v.verify(both, against: t2).amountKRW.value, 2_000_000)
  }

  func testOneUnreadableFurtherAmountDropsTheWholeTotal() {
    let t = "150만원 보내고 또 95만원 보냈어요"
    // A partial sum would be a wrong total, so nothing is kept.
    let invented = ExtractionDraft(amountQuote: "150만원", moreAmountQuotes: ["50만원"])
    XCTAssertNil(v.verify(invented, against: t).amountKRW.value)
    let part = ExtractionDraft(amountQuote: "150만원", moreAmountQuotes: ["5만원"])
    XCTAssertNil(v.verify(part, against: t).amountKRW.value)
  }

  func testNoFallbackWhenTheModelPointedAtUnreadableWords() {
    let t = "어제 오후에 오백만원을 보냈고 10분 전에 은행에 전화했어요"
    let d = ExtractionDraft(amountQuote: "오백만원", whenQuote: "어제 오후에")
    let r = v.verify(d, against: t)
    XCTAssertNil(r.amountKRW.value)
    XCTAssertNil(r.minutesSinceTransfer.value, "the call time must not stand in for the transfer")
  }

  func testPaymentMethodNeedsAQuote() {
    let d = ExtractionDraft(paymentMethod: "giftCard")
    XCTAssertNil(v.verify(d, against: text).paymentMethod.value)
    let cash = "검사라는 사람이 보낸 직원에게 현금 500만원을 직접 건넸어요"
    let d2 = ExtractionDraft(paymentMethod: "cashHandover", paymentQuote: "현금 500만원을 직접 건넸어요")
    XCTAssertEqual(v.verify(d2, against: cash).paymentMethod.value, .cashHandover)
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

  func testABankNamedWithoutASideIsOfferedAsNamed() {
    let p = Planner(rulebook: rulebook(), banks: testBanks)
    var r = IncidentRecord()
    r.kind = Checked(value: .loan, origin: .quoted)
    r.unplacedBankIDs = ["kb", "nh"]   // "nh" has no verified number in the test table
    let freeze = p.plan(for: r, now: Date(), language: .en).first { $0.id == "freeze" }!
    // After the police number, and the prompt to choose the bank stays.
    XCTAssertEqual(freeze.calls.map(\.number), ["112", "1588-0000"])
    XCTAssertTrue(freeze.calls[1].label.contains("named in your text"))
    XCTAssertFalse(freeze.calls[1].label.contains("received"))
    XCTAssertEqual(freeze.missingCalls.count, 1)
    // A step that calls no bank does not gain one.
    r.kind = Checked(value: .goodsTrade, origin: .quoted)
    XCTAssertEqual(p.plan(for: r, now: Date(), language: .en).first?.calls, [])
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
    let allowed = "3,200,000 320 110-234-567890 10"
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
    // A different amount is caught even when its digits sit inside the real one.
    XCTAssertEqual(Guards.inventedNumbers(in: "200,000원", source: "3,200,000원"), ["200000"])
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

/// Label quotes from a small model. Only the kind of fraud tolerates a
/// changed ending; yes-or-no answers need the exact words and no hidden "not";
/// and the kind is never switched, only left empty when the words disagree.
final class LabelQuoteTests: XCTestCase {
  let text = "검사라는 사람 전화받고 320만 원 보냈어요. 수사에 필요하다고 앱 깔라고 해서 깔았고 주민번호도 불러줬습니다."

  func testExactQuoteIsKeptAsTheTextsOwnWords() {
    XCTAssertEqual(LabelQuote.exact("주민번호도 불러줬습니다.", in: text), "주민번호도 불러줬습니다")
    XCTAssertEqual(LabelQuote.exact("\"검사라는 사람\"", in: text), "검사라는 사람")
    // Spacing still does not matter.
    XCTAssertNotNil(LabelQuote.exact("앱깔라고 해서", in: text))
  }

  func testKindToleratesAChangedEnding() {
    let k = LabelQuote.forKind("검사라는 사람 전화받았어요.", in: text)
    XCTAssertEqual(k?.words, "검사라는 사람 전화받고")
    XCTAssertEqual(k?.leftOver, "았어요")
    XCTAssertNil(LabelQuote.forKind("검사가 계좌가 범죄에 쓰였다고 했어요", in: text))
  }

  func testAnswersNeedTheExactWords() {
    XCTAssertNil(LabelQuote.forAnswer("수사에 필요하다고 앱 깔라고 해서 깔았어요", yes: true, in: text))
    // The model's own ending saying "not" against a text that says it was installed.
    XCTAssertNil(LabelQuote.forAnswer("보내준 링크로 원격 앱을 설치 안 했어요", yes: false,
                                      in: "보내준 링크로 원격 앱을 설치했어요"))
    // Words that cannot be found in place (spacing differs) are not kept.
    XCTAssertNil(LabelQuote.forAnswer("앱깔라고 해서", yes: true, in: text))
  }

  func testAnswersNextToAHiddenNotDoNotCount() {
    XCTAssertNil(LabelQuote.forAnswer("깔았어요", yes: true, in: "앱 깔라고 해서 안 깔았어요"))
    XCTAssertNil(LabelQuote.forAnswer("깔았어요", yes: true, in: "앱 깔라고 해서 안깔았어요"))
    XCTAssertNil(LabelQuote.forAnswer("앱 설치", yes: true, in: "앱 설치 안 했어요"))
    XCTAssertNil(LabelQuote.forAnswer("but I did", yes: true, in: "He told me to install it but I didn't."))
    XCTAssertNil(LabelQuote.forAnswer("설치하", yes: true, in: "앱은 설치하지 않았어요"))
  }

  func testAnAnswerMustAgreeWithItsWords() {
    let t = "링크는 안 눌렀고 앱도 설치한 거 없습니다. 주민번호는 불러줬어요."
    XCTAssertEqual(LabelQuote.forAnswer("앱도 설치한 거 없습니다", yes: false, in: t), "앱도 설치한 거 없습니다")
    XCTAssertNil(LabelQuote.forAnswer("앱도 설치한 거 없습니다", yes: true, in: t))
    XCTAssertEqual(LabelQuote.forAnswer("주민번호는 불러줬어요", yes: true, in: t), "주민번호는 불러줬어요")
    XCTAssertNil(LabelQuote.forAnswer("주민번호는 불러줬어요", yes: false, in: t))
    XCTAssertNil(LabelQuote.forAnswer("I did not install it", yes: true, in: "I did not install it."))
  }

  func testKindWordsDoNotFireInsideOtherWords() {
    XCTAssertEqual(KindCues.kinds(in: "딸기 한 박스 산다고"), [])
    XCTAssertEqual(KindCues.kinds(in: "정품 검사 후 발송"), [])
    XCTAssertEqual(KindCues.kinds(in: "보안 점검사항"), [])
    XCTAssertEqual(KindCues.kinds(in: "쇼핑몰 주식회사에서"), [])
    XCTAssertEqual(KindCues.kinds(in: "코인노래방 앞에서"), [])
    XCTAssertEqual(KindCues.kinds(in: "Mr. Son called about my family's savings"), [])
    XCTAssertEqual(KindCues.kinds(in: "a courteous investigator"), [.impersonation])
    XCTAssertEqual(KindCues.kinds(in: "my capital would double"), [])
    XCTAssertEqual(KindCues.kinds(in: "a person from the police"), [.impersonation])
  }

  func testAKindIsKeptOnlyWhenTheWordsAgree() {
    XCTAssertFalse(KindCues.agree(.loan, words: "검찰이라고 해서 돈 보냈는데"))
    XCTAssertFalse(KindCues.agree(.loan, words: "seller asked for bank transfer before shipping"))
    XCTAssertTrue(KindCues.agree(.loan, words: "저금리 대환대출 된다는 문자"))
    XCTAssertTrue(KindCues.agree(.messenger, words: "모르는 번호로 문자가 왔어요"))
    // A changed ending that names a kind is the model's words, not the person's.
    XCTAssertFalse(KindCues.agree(.investment, words: "시키는 대로 이체했", leftOver: "코인 샀어요"))
  }

  func testVerifierLeavesADisagreeingKindEmpty() {
    let v = Verifier(banks: testBanks)
    let t = "검찰이라고 해서 돈 보냈는데 사기인거 같아요. 보내준 앱도 깔았어요"
    let r = v.verify(ExtractionDraft(
      kind: "loan", kindQuote: "검찰이라고 해서 돈 보냈는데",
      maliciousApp: "yes", maliciousAppQuote: "보내준 앱도 깔았어요."
    ), against: t)
    XCTAssertNil(r.kind.value)
    XCTAssertEqual(r.maliciousApp.value, .yes)
    XCTAssertEqual(r.maliciousApp.quote, "보내준 앱도 깔았어요")
    let ok = v.verify(ExtractionDraft(kind: "impersonation", kindQuote: "검찰이라고 해서 돈 보냈어요"), against: t)
    XCTAssertEqual(ok.kind.value, .impersonation)
    XCTAssertEqual(ok.kind.quote, "검찰이라고 해서 돈 보냈는데")
  }
}

/// A rewrite must not send a person to a public body the official text does not name.
final class PublicBodyTests: XCTestCase {
  let source = "금융감독원 보이스피싱지킴이: 피해 시 대처 방법. 경찰청(112) 또는 금융감독원(1332)에 신고"

  func testTheRightBodiesPass() {
    XCTAssertEqual(Guards.inventedBodies(in: "Call the police at 112 or the Financial Supervisory Service at 1332.", source: source), [])
    XCTAssertEqual(Guards.inventedBodies(in: "경찰청(112)이나 금융감독원(1332)에 신고하세요.", source: source), [])
  }

  func testAConfusedBodyIsCaught() {
    XCTAssertEqual(Guards.inventedBodies(in: "or the Financial Services Commission at 1332", source: source),
                   ["Financial Services Commission"])
    XCTAssertEqual(Guards.inventedBodies(in: "the Financial Supervisory Commission (1332)", source: source),
                   ["Financial Supervisory Commission"])
    XCTAssertEqual(Guards.inventedBodies(in: "금융위원회에 신고", source: source), ["금융위원회"])
  }

  func testShortNamesNeedWordEdges() {
    XCTAssertEqual(Guards.inventedBodies(in: "the FSC said", source: source), ["FSC"])
    XCTAssertEqual(Guards.inventedBodies(in: "fiscal year", source: source), [])
  }
}
