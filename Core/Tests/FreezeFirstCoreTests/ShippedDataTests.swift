import XCTest
@testable import FreezeFirstCore

/// Checks the data files that ship in the app, so a rulebook with an
/// unsourced step or an unverified phone number cannot be released.
final class ShippedDataTests: XCTestCase {
  private func resource(_ name: String) throws -> Data {
    let root = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent()
    return try Data(contentsOf: root.appendingPathComponent("App/Resources/\(name)"))
  }

  func testRulebookIsSourced() throws {
    let book = try Rulebook.load(from: resource("rulebook.json"))
    XCTAssertEqual(book.lint(), [])
    XCTAssertFalse(book.version.contains("placeholder"), "the placeholder rulebook must not ship")
    XCTAssertFalse(book.steps.isEmpty)
    for source in book.sources {
      XCTAssertTrue(source.url.hasPrefix("https://"), "\(source.id) needs an https link")
      XCTAssertFalse(source.url.contains("example."), "\(source.id) has a placeholder link")
    }
    // Every step must rest on at least one source read on the issuer's own page.
    for step in book.steps {
      let statuses = step.sourceIDs.compactMap { book.source($0)?.status }
      XCTAssertTrue(statuses.contains("official"), "step \(step.id) has no official source")
    }
    // Fixed numbers in the rulebook are short public numbers only.
    for call in book.steps.flatMap({ $0.calls ?? [] }) where call.target == .fixed {
      XCTAssertLessThanOrEqual((call.number ?? "").filter(\.isNumber).count, 4)
    }
  }

  func testBankNumbersHaveSourceAndDate() throws {
    let dir = try BankDirectory.load(from: resource("banks.json"))
    XCTAssertEqual(Set(dir.banks.map(\.id)).count, dir.banks.count)
    for bank in dir.banks {
      if let hotline = bank.hotline, !hotline.isEmpty {
        XCTAssertNotNil(bank.verifiedHotline, "\(bank.id) has a number with no source or date")
        XCTAssertTrue(bank.hotlineSource?.hasPrefix("https://") ?? false, bank.id)
      }
      XCTAssertFalse(bank.aliases.isEmpty, bank.id)
    }
    // No alias may point at two banks.
    var owner: [String: String] = [:]
    for bank in dir.banks {
      for alias in bank.aliases.map({ $0.lowercased() }) {
        XCTAssertTrue(owner[alias] == nil || owner[alias] == bank.id, "alias \(alias) is shared")
        owner[alias] = bank.id
      }
    }
  }

  func testEvalCasesAreWellFormed() throws {
    let cases = try JSONDecoder().decode([EvalCase].self, from: resource("eval_cases.json"))
    let dir = try BankDirectory.load(from: resource("banks.json"))
    XCTAssertEqual(Set(cases.map(\.id)).count, cases.count)
    for c in cases {
      for id in [c.expected.senderBankID, c.expected.receiverBankID].compactMap({ $0 }) {
        XCTAssertNotNil(dir.bank(id: id), "\(c.id) uses unknown bank \(id)")
      }
      XCTAssertTrue(["dev", "held"].contains(c.split), c.id)
    }
  }
}

/// Scores the labelled cases with no model at all: only the pattern code.
/// This is the floor every model run is compared against, and it runs anywhere.
final class CodeOnlyBaselineTests: XCTestCase {
  func testCodeOnlyBaseline() throws {
    let root = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent()
    let load = { (n: String) in try Data(contentsOf: root.appendingPathComponent("App/Resources/\(n)")) }
    let cases = try JSONDecoder().decode([EvalCase].self, from: load("eval_cases.json"))
    let verifier = Verifier(banks: try BankDirectory.load(from: load("banks.json")))
    for split in ["dev", "held"] {
      var perField: [String: [FieldOutcome: Int]] = [:]
      var scores: [CaseScore] = []
      for c in cases where c.split == split {
        let o = Scoring.score(verifier.codeOnly(c.text), against: c.expected)
        scores.append(CaseScore(caseID: c.id, engine: .none, outcomes: o, seconds: 0))
        for (f, v) in o { perField[f, default: [:]][v, default: 0] += 1 }
        let wrong = o.filter { $0.value == .wrong }.keys.sorted()
        // Per-case detail is printed for the dev cases only, so that running the
        // tests does not show which held cases go wrong.
        if !wrong.isEmpty, split == "dev" { print("BASELINE wrong \(split) \(c.id): \(wrong)") }
      }
      let s = Scoring.summarize(scores)
      print("BASELINE \(split): cases \(s.cases) correct \(s.correct)/\(s.total) missed \(s.missed) wrong \(s.wrong)")
      for f in Scoring.fields {
        let m = perField[f] ?? [:]
        print("BASELINE \(split) \(f): correct \(m[.correct] ?? 0) missed \(m[.missed] ?? 0) wrong \(m[.wrong] ?? 0)")
      }
    }
  }
}

/// Checks the shipped rulebook as a whole: every kind of fraud and every way of
/// paying leads to exactly one urgent step, and no step states a number that
/// its own sources do not.
final class ShippedPlanTests: XCTestCase {
  private func load() throws -> (Rulebook, BankDirectory) {
    let root = URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent()
      .deletingLastPathComponent().deletingLastPathComponent()
    let read = { (n: String) in try Data(contentsOf: root.appendingPathComponent("App/Resources/\(n)")) }
    return (try Rulebook.load(from: read("rulebook.json")),
            try BankDirectory.load(from: read("banks.json")))
  }

  func testEveryCombinationHasOneUrgentStep() throws {
    let (book, banks) = try load()
    let planner = Planner(rulebook: book, banks: banks)
    let urgent: Set<String> = [
      "freeze-call", "freeze-call-investment", "cash-112", "other-payment-112", "goods-112",
    ]
    for kind in ScamKind.allCases {
      for payment in PaymentMethod.allCases {
        var r = IncidentRecord()
        r.kind = Checked(value: kind, origin: .typed)
        r.paymentMethod = Checked(value: payment, origin: .typed)
        let ids = planner.plan(for: r, now: Date(), language: .en).map(\.id)
        XCTAssertEqual(ids.filter(urgent.contains).count, 1, "\(kind) \(payment): \(ids)")
        XCTAssertTrue(ids.contains("consult-1394"))
      }
    }
  }

  func testStepNumbersComeFromTheirSources() throws {
    let (book, _) = try load()
    for step in book.steps {
      let cited = step.sourceIDs.compactMap { book.source($0) }
      let allowed = cited.map { $0.quote + " " + $0.title }.joined(separator: " ")
        + " " + (step.calls ?? []).compactMap(\.number).joined(separator: " ")
      for body in [step.title.en, step.title.ko, step.body.en, step.body.ko] {
        XCTAssertEqual(Guards.inventedNumbers(in: body, source: allowed), [], "\(step.id): \(body)")
      }
    }
  }

  func testSameBankOnBothSidesGivesOneButton() throws {
    let (book, banks) = try load()
    var r = IncidentRecord()
    r.kind = Checked(value: .impersonation, origin: .typed)
    r.senderBankID = Checked(value: "kb", origin: .typed)
    r.receiverBankID = Checked(value: "kb", origin: .typed)
    let freeze = Planner(rulebook: book, banks: banks)
      .plan(for: r, now: Date(), language: .en).first { $0.id == "freeze-call" }!
    XCTAssertEqual(Set(freeze.calls.map(\.number)).count, freeze.calls.count)
  }

  func testScriptAgesWithTheClock() throws {
    let (_, banks) = try load()
    var r = IncidentRecord()
    r.minutesSinceTransfer = Checked(value: 10, origin: .quoted)
    XCTAssertTrue(CallScript.freezeRequest(record: r, banks: banks).korean.contains("약 10분 전에"))
    XCTAssertTrue(
      CallScript.freezeRequest(record: r, banks: banks, minutesSinceRead: 120).korean
        .contains("약 2시간 전에")
    )
  }
}
