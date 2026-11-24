import Foundation
import FreezeFirstCore
import SwiftUI

enum Route: Hashable {
  case review, plan, statement, ledger, sources
  #if DEBUG
    case eval
  #endif
}

struct Explanation: Equatable {
  var text: String?
  var engine: Engine = .none
  /// The on-device model was tried first and the cloud model answered.
  var fellBack = false
  var rejected: [String] = []
  var failed: String?
  var loading = false
}

struct StatementState: Equatable, Codable {
  var text = ""
  var engine: Engine = .none
  var warnings: [String] = []
  /// The record changed after this draft was written.
  var stale = false
  var loading = false
  var failed: String?

  private enum CodingKeys: String, CodingKey { case text, engine, warnings, stale }
}

/// What is saved on the device so the person can come back over the next days.
private struct Snapshot: Codable {
  var language: AppLanguage
  var account: String
  var record: IncidentRecord
  var hasRecord: Bool
  var readEngine: Engine
  var readAt: Date?
  var doneSteps: [String]
  var planMadeAt: Date?
  var freezeRequestedAt: Date?
  var ledger: [LedgerEntry]
  var statement: StatementState
  /// The text the record was read from. Optional so that older saves load.
  var readText: String?
}

@MainActor
final class AppModel: ObservableObject {
  let ai: AIService
  let banks: BankDirectory
  let rulebook: Rulebook
  let verifier: Verifier
  let planner: Planner
  let arguments: [String]

  @Published var path: [Route] = []
  @Published var language: AppLanguage = .en { didSet { save() } }
  @Published var account = "" { didSet { save() } }
  @Published var record = IncidentRecord() {
    didSet {
      // A draft written from the old facts must not pass as current.
      if record != oldValue, !statement.text.isEmpty, !restoring { statement.stale = true }
      save()
    }
  }
  @Published var hasRecord = false
  /// The text the record was read from. The review screen and the statement use
  /// this, not whatever is in the box now, so old values never sit on new text.
  @Published var readText = ""
  @Published var readEngine: Engine = .none
  /// When the account was read. Elapsed time in the script counts from here.
  @Published var readAt: Date?
  @Published var isReading = false
  /// True once a test request showed that the on-device model, though reported
  /// as available, does not answer here.
  @Published var deviceProbeFailed = false
  @Published var readNotice: String?
  @Published var pendingMask: MaskResult?
  @Published var doneSteps: Set<String> = [] { didSet { save() } }
  @Published var planMadeAt: Date?
  /// When the person marked the phone request as done. The written-application
  /// deadline counts from this, since that is what the decree counts from.
  @Published var freezeRequestedAt: Date?
  @Published var ledger: [LedgerEntry] = []
  @Published var explanations: [String: Explanation] = [:]
  @Published var statement = StatementState() { didSet { save() } }

  /// Bumped whenever the incident is replaced or erased, so an answer that
  /// arrives late from a model is dropped instead of overwriting newer state.
  private var generation = 0

  init(ai: AIService, arguments: [String] = []) {
    self.ai = ai
    self.arguments = arguments
    banks = Self.loadResource("banks", BankDirectory.load)
    rulebook = Self.loadResource("rulebook", Rulebook.load)
    verifier = Verifier(banks: banks)
    planner = Planner(rulebook: rulebook, banks: banks)
    if arguments.contains("-fresh") { try? FileManager.default.removeItem(at: Self.storeURL) }
    restore()
    if let i = arguments.firstIndex(of: "-lang"), arguments.indices.contains(i + 1),
       let l = AppLanguage(rawValue: arguments[i + 1]) {
      language = l
    }
  }

  private static func loadResource<T>(_ name: String, _ decode: (Data) throws -> T) -> T {
    guard let url = Bundle.main.url(forResource: name, withExtension: "json"),
          let data = try? Data(contentsOf: url), let value = try? decode(data) else {
      fatalError("Bundled \(name).json is missing or invalid")
    }
    return value
  }

  /// Picks the string for the current language.
  func s(_ en: String, _ ko: String) -> String { language == .ko ? ko : en }

  // MARK: Reading the account (private lane)

  var canRead: Bool {
    account.trimmingCharacters(in: .whitespacesAndNewlines).count >= 10 && !isReading
  }

  func read() async {
    guard canRead else { return }
    isReading = true
    readNotice = nil
    defer { isReading = false }
    generation += 1
    let mine = generation
    let text = account
    let status = onDeviceStatus
    if status == .available {
      // On-device attempts are listed too, and one that fails stays listed.
      let entry = log(.readAccount, engine: .onDevice, publicOnly: false, sent: 0)
      do {
        let draft = try await ai.readOnDevice(text)
        guard mine == generation else { return }
        readText = text
        record = verifier.verify(draft, against: text)
        readEngine = .onDevice
        finishRead()
        return
      } catch {
        markFailed(entry)
        guard mine == generation else { return }
      }
    }
    readText = text
    record = verifier.codeOnly(text)
    readEngine = .none
    finishRead()
  }

  private func finishRead() {
    hasRecord = true
    readAt = Date()
    explanations = [:]
    save()
    if path.last != .review { path.append(.review) }
  }

  /// Why no model read the text, in the current language. Shown on the review
  /// screen whenever the record came from pattern code alone.
  var noModelNotice: String {
    switch onDeviceStatus {
    case .notResponding:
      return s(
        "The on-device model is reported as available here but does not answer. Values below were found by pattern only.",
        "이 기기는 기기 안 모델이 있다고 나오지만 응답하지 않습니다. 아래 값은 패턴으로만 찾은 것입니다."
      )
    case .available:
      return s(
        "The on-device model could not read this text. Values below were found by pattern only.",
        "기기 안 모델이 이 글을 읽지 못했습니다. 아래 값은 패턴으로만 찾은 것입니다."
      )
    case .notEnabled:
      return s(
        "Apple Intelligence is off on this device, so no model read this. Values below were found by pattern only.",
        "이 기기는 Apple Intelligence가 꺼져 있어 모델이 읽지 않았습니다. 아래 값은 패턴으로만 찾은 것입니다."
      )
    case .notReady:
      return s(
        "The on-device model is still downloading. Values below were found by pattern only.",
        "기기 안 모델을 아직 내려받는 중입니다. 아래 값은 패턴으로만 찾은 것입니다."
      )
    case .notEligible:
      return s(
        "This device cannot run the on-device model. Values below were found by pattern only.",
        "이 기기는 기기 안 모델을 쓸 수 없습니다. 아래 값은 패턴으로만 찾은 것입니다."
      )
    case .notConfigured:
      return s(
        "This build has no Firebase configuration, so no model is available. Values below were found by pattern only.",
        "이 빌드에는 Firebase 설정이 없어 모델을 쓸 수 없습니다. 아래 값은 패턴으로만 찾은 것입니다."
      )
    }
  }

  /// What the system reports, corrected by what a test request showed.
  var onDeviceStatus: OnDeviceStatus {
    let reported = ai.onDeviceStatus
    return reported == .available && deviceProbeFailed ? .notResponding : reported
  }

  /// Run once at launch. The system can report the model as available when it
  /// cannot answer, and the first screen should not promise what will not happen.
  /// The prompt is fixed and holds nothing the person wrote.
  func probeDevice() async {
    guard ai.onDeviceStatus == .available else { return }
    let entry = log(.deviceCheck, engine: .onDevice, publicOnly: true, sent: 0)
    let ok = await ai.probeOnDevice()
    deviceProbeFailed = !ok
    if !ok { markFailed(entry) }
  }

  /// An error in words a person can use, in the current language.
  func describe(_ error: Error) -> String {
    let raw = String(describing: error)
    if case AIError.timedOut = error {
      return s("The model did not answer in time.", "모델이 제때 답하지 않았습니다.")
    }
    if case AIError.notMasked = error {
      return s("The text still held a long number, so it was not sent.",
               "글에 긴 숫자가 남아 있어 보내지 않았습니다.")
    }
    if case AIError.onDeviceUnavailable = error {
      return s("The on-device model is not available on this device.",
               "이 기기에서는 기기 안 모델을 쓸 수 없습니다.")
    }
    if raw.contains("429") || raw.contains("quota") {
      return s("The cloud model's free limit has been reached for now.",
               "클라우드 모델의 무료 한도에 걸렸습니다.")
    }
    if raw.contains("GenerationError") || raw.contains("FoundationModels") {
      return s("The on-device model could not produce an answer.",
               "기기 안 모델이 답을 만들지 못했습니다.")
    }
    if raw.contains("NSURLErrorDomain") || raw.contains("offline") {
      return s("The network request failed.", "네트워크 요청이 실패했습니다.")
    }
    return s("The model did not return an answer.", "모델이 답을 돌려주지 않았습니다.")
  }

  /// Step one of a cloud read: show the person exactly what would be sent.
  func prepareCloudRead() {
    let text = readText.isEmpty ? account : readText
    let mask = Masker.mask(text)
    // Checked before the consent screen, not after: if a long number could not
    // be hidden, the text is not offered to the cloud at all and nothing is logged.
    guard Masker.isClean(mask.masked) else {
      readNotice = s(
        "This text holds a long number the app could not hide, so it cannot be sent to the cloud. Values below were found by pattern only.",
        "글에 앱이 가리지 못한 긴 숫자가 있어 클라우드로 보낼 수 없습니다. 아래 값은 패턴으로만 찾은 것입니다."
      )
      return
    }
    pendingSource = text
    pendingMask = mask
  }

  /// The text `pendingMask` was made from.
  private var pendingSource = ""

  private func restored(_ d: ExtractionDraft, _ table: [String: String]) -> ExtractionDraft {
    var draft = d
    // Quotes come back with placeholders; put the real numbers back before checking them.
    draft.amountQuote = Masker.restore(draft.amountQuote, using: table)
    draft.moreAmountQuotes = draft.moreAmountQuotes.map { Masker.restore($0, using: table) }
    draft.kindQuote = Masker.restore(draft.kindQuote, using: table)
    draft.paymentQuote = Masker.restore(draft.paymentQuote, using: table)
    draft.senderBankQuote = Masker.restore(draft.senderBankQuote, using: table)
    draft.receiverBankQuote = Masker.restore(draft.receiverBankQuote, using: table)
    draft.whenQuote = Masker.restore(draft.whenQuote, using: table)
    draft.maliciousAppQuote = Masker.restore(draft.maliciousAppQuote, using: table)
    draft.sharedIdentityQuote = Masker.restore(draft.sharedIdentityQuote, using: table)
    return draft
  }

  private func quotesFilled(_ d: ExtractionDraft) -> Int {
    ([d.kindQuote, d.amountQuote, d.paymentQuote, d.senderBankQuote, d.receiverBankQuote,
      d.whenQuote, d.maliciousAppQuote, d.sharedIdentityQuote] + d.moreAmountQuotes)
      .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count
  }

  /// Step two, only after the person agreed on the consent sheet.
  func readInCloud() async {
    guard let mask = pendingMask else { return }
    pendingMask = nil
    isReading = true
    defer { isReading = false }
    generation += 1
    let mine = generation
    // The text that was masked is the text the answer is checked against,
    // even if the person edits the box while waiting.
    let sourceText = pendingSource.isEmpty ? account : pendingSource
    let source = Masker.canonical(sourceText)
    // Written down before the request: once sent, it has left the phone
    // whether or not an answer comes back.
    let entry = log(.readAccount, engine: .cloud, publicOnly: false, sent: mask.masked.count,
                    masked: mask.counts)
    do {
      var draft = try await ai.readInCloud(mask.masked)
      // Now and then the model returns the shape with nothing in it. The same
      // text is then sent once more to the same place, and that second sending
      // gets its own line in the ledger. The fuller answer is kept.
      if quotesFilled(draft) == 0 {
        let again = log(.readAccount, engine: .cloud, publicOnly: false,
                        sent: mask.masked.count, masked: mask.counts)
        if let second = try? await ai.readInCloud(mask.masked) {
          if quotesFilled(second) > quotesFilled(draft) { draft = second }
        } else {
          markFailed(again)
        }
      }
      guard mine == generation else { return }
      draft = restored(draft, mask.table)
      readText = sourceText
      record = verifier.verify(draft, against: source)
      readEngine = .cloud
      readNotice = nil
      readAt = Date()
      save()
    } catch {
      markFailed(entry)
      guard mine == generation else { return }
      readNotice = s(
        "The text was sent but no usable answer came back: ",
        "글은 보냈지만 쓸 수 있는 답이 오지 않았습니다: "
      ) + describe(error)
    }
  }

  // MARK: Plan

  func makePlan() {
    if planMadeAt == nil { planMadeAt = Date() }
    save()
    if path.last != .plan { path.append(.plan) }
  }

  /// Deadlines count from the phone request when the person has marked it,
  /// otherwise from when the steps were first shown.
  var deadlineAnchor: Date { freezeRequestedAt ?? planMadeAt ?? Date() }

  func plannedSteps(now: Date = Date()) -> [PlannedStep] {
    let sinceRead = readAt.map { max(0, Int(now.timeIntervalSince($0) / 60)) } ?? 0
    return planner.plan(
      for: record, now: deadlineAnchor, language: language, minutesSinceRead: sinceRead
    )
  }

  func toggleDone(_ id: String) {
    if doneSteps.contains(id) {
      doneSteps.remove(id)
      if id.hasPrefix("freeze-call") { freezeRequestedAt = nil }
    } else {
      doneSteps.insert(id)
      if id.hasPrefix("freeze-call") { freezeRequestedAt = Date() }
    }
    save()
  }

  // MARK: Explaining official wording (public lane, hybrid)

  func explain(_ source: RuleSource) async {
    explanations[source.id] = Explanation(loading: true)
    // Written down before the request, like the private lane. Which model will
    // answer is Firebase AI Logic's choice, so the entry starts from the first
    // choice and is corrected when the answer says who gave it.
    let deviceFirst = onDeviceStatus == .available
    let entry = log(.explainStep, engine: deviceFirst ? .onDevice : .cloud, publicOnly: true,
                    sent: deviceFirst ? 0 : source.quote.count)
    do {
      let out = try await ai.explain(step: source.quote, language: language)
      let plain = Guards.withoutListNumbers(Masker.canonical(out.text))
      let invented = Guards.inventedNumbers(in: plain, source: source.quote)
        + Guards.inventedBodies(in: plain, source: source.quote)
      let fellBack = out.engine == .cloud && out.triedOnDeviceFirst
      amend(entry, engine: out.engine, sent: out.engine == .cloud ? source.quote.count : 0,
            note: fellBack ? "deviceFirst" : "")
      explanations[source.id] = invented.isEmpty
        ? Explanation(text: plain, engine: out.engine, fellBack: fellBack)
        : Explanation(engine: out.engine, fellBack: fellBack, rejected: invented)
    } catch {
      // The fallback may have reached the cloud before failing, so the entry
      // says the official text was sent.
      amend(entry, engine: .cloud, sent: source.quote.count)
      markFailed(entry)
      explanations[source.id] = Explanation(failed: describe(error))
    }
  }

  // MARK: Statement (private lane)

  /// The exact text that would go to the model for the statement.
  func statementInput() -> (input: String, mask: MaskResult) {
    let mask = Masker.mask(readText.isEmpty ? account : readText)
    let facts = record.factLines(banks: banks)
    return (Prompts.statementInput(facts: facts, maskedAccount: mask.masked), mask)
  }

  func draftStatement(allowCloud: Bool) async {
    statement.loading = true
    statement.failed = nil
    let mine = generation
    let (input, mask) = statementInput()
    let factsAtStart = record
    var text: String?
    var engine: Engine = .none
    var notes: [String] = []
    // Set when the text was sent to the cloud and no draft came back.
    var sentButNoDraft: String?

    if allowCloud {
      // Checked before anything is logged: text with a number the app could
      // not hide is not sent, and the ledger must not say it was.
      guard Masker.isClean(input) else {
        statement.loading = false
        statement.failed = s(
          "The text holds a long number the app could not hide, so it was not sent. Switch the cloud option off, or take that number out and read again.",
          "글에 앱이 가리지 못한 긴 숫자가 있어 보내지 않았습니다. 클라우드 선택을 끄거나, 그 숫자를 빼고 다시 읽어 주세요."
        )
        return
      }
      // Recorded before sending, and no silent fallback: see AIService.
      let entry = log(.draftStatement, engine: .cloud, publicOnly: false, sent: input.count,
                      masked: mask.counts)
      do {
        text = try await ai.draftStatementInCloud(maskedInput: input)
        engine = .cloud
      } catch {
        markFailed(entry)
        sentButNoDraft = s(
          "The text above was sent, but no draft came back: ",
          "위 글은 보냈지만 초안이 오지 않았습니다: "
        ) + describe(error)
      }
    }
    if text == nil, onDeviceStatus != .available {
      statement.loading = false
      guard mine == generation else { return }
      statement.failed = sentButNoDraft ?? s(
        "The on-device model is not answering on this device, so there is no draft. You can switch on the cloud option above.",
        "이 기기에서는 기기 안 모델이 응답하지 않아 초안이 없습니다. 위의 클라우드 선택을 켜면 만들 수 있습니다."
      )
      return
    }
    if text == nil {
      let entry = log(.draftStatement, engine: .onDevice, publicOnly: false, sent: 0)
      do {
        text = try await ai.draftStatementOnDevice(input: input)
        engine = .onDevice
        if let sent = sentButNoDraft {
          notes.append(sent + s(" This draft was written on the phone instead.",
                                " 이 초안은 폰에서 대신 썼습니다."))
        }
      } catch {
        markFailed(entry)
        statement.loading = false
        guard mine == generation else { return }
        statement.failed = (sentButNoDraft.map { $0 + " " } ?? "") + describe(error)
        return
      }
    }
    guard mine == generation, let text else {
      // The facts were read again while this was being written. The answer is
      // dropped, and the button must not stay locked.
      statement.loading = false
      return
    }

    let invented = Guards.inventedNumbers(in: text, source: input)
    if !invented.isEmpty {
      notes.append(s(
        "The draft contains numbers that are not in your account. Check them: ",
        "초안에 내 글에 없는 숫자가 있습니다. 확인하세요: "
      ) + invented.joined(separator: ", "))
    }
    let lost = Guards.missingPlaceholders(in: text, expected: Array(mask.table.keys))
    if !lost.isEmpty {
      notes.append(s(
        "Some hidden numbers were left out of the draft. Add them yourself: ",
        "가려 둔 번호 일부가 초안에서 빠졌습니다. 직접 넣어 주세요: "
      ) + lost.map { mask.table[$0] ?? $0 }.joined(separator: ", "))
    }
    var written = StatementState(
      text: Masker.restore(text, using: mask.table), engine: engine, warnings: notes
    )
    // The facts may have been corrected while the draft was on its way.
    written.stale = record != factsAtStart
    statement = written
  }

  #if DEBUG
    /// Development only: `-demo <ko|en> <0|1|2> <review|plan|statement|ledger|sources|consent|cloudReview|cloudPlan>`
    /// fills in an example, reads it and opens a screen, for screenshots and recordings.
    func runDemoIfAsked() async {
      guard let i = arguments.firstIndex(of: "-demo"), arguments.indices.contains(i + 3) else {
        return
      }
      language = AppLanguage(rawValue: arguments[i + 1]) ?? .en
      account = DemoText.examples(language)[min(Int(arguments[i + 2]) ?? 0, 2)]
      // `-demoText "<text>"` replaces the example with any text.
      if let t = arguments.firstIndex(of: "-demoText"), arguments.indices.contains(t + 1) {
        account = arguments[t + 1]
      }
      let target = arguments[i + 3]
      if target == "home" { return }
      await read()
      switch target {
      case "consent": prepareCloudRead()
      case "cloudReview":
        prepareCloudRead()
        await readInCloud()
      case "cloudPlan":
        prepareCloudRead()
        await readInCloud()
        makePlan()
      case "plan": makePlan()
      case "statement":
        makePlan()
        path.append(.statement)
        await draftStatement(allowCloud: arguments.contains("-demoCloud"))
      case "ledger":
        makePlan()
        path = [.ledger]
      case "sources": path = [.sources]
      default: break
      }
    }
  #endif

  // MARK: Ledger and storage

  @discardableResult
  private func log(
    _ purpose: LedgerEntry.Purpose, engine: Engine, publicOnly: Bool, sent: Int,
    masked: [Parsers.NumberKind: Int] = [:]
  ) -> UUID {
    var counts: [String: Int] = [:]
    for (k, v) in masked { counts[k.rawValue] = v }
    let entry = LedgerEntry(
      date: Date(), purpose: purpose, engine: engine, publicTextOnly: publicOnly,
      charactersSent: sent, masked: counts
    )
    ledger.insert(entry, at: 0)
    save()
    return entry.id
  }

  private func amend(_ id: UUID, engine: Engine, sent: Int, note: String = "") {
    if let i = ledger.firstIndex(where: { $0.id == id }) {
      ledger[i].engine = engine
      ledger[i].charactersSent = sent
      ledger[i].note = note
      save()
    }
  }

  private func markFailed(_ id: UUID) {
    if let i = ledger.firstIndex(where: { $0.id == id }) {
      ledger[i].failed = true
      save()
    }
  }

  func eraseEverything() {
    generation += 1
    restoring = true
    account = ""
    record = IncidentRecord()
    hasRecord = false
    readEngine = .none
    readAt = nil
    readNotice = nil
    pendingMask = nil
    readText = ""
    doneSteps = []
    planMadeAt = nil
    freezeRequestedAt = nil
    ledger = []
    explanations = [:]
    statement = StatementState()
    path = []
    restoring = false
    try? FileManager.default.removeItem(at: Self.storeURL)
  }

  private static var storeURL: URL {
    let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir.appendingPathComponent("incident.json")
  }

  private var restoring = false

  private func save() {
    guard !restoring else { return }
    let snap = Snapshot(
      language: language, account: account, record: record, hasRecord: hasRecord,
      readEngine: readEngine, readAt: readAt, doneSteps: Array(doneSteps),
      planMadeAt: planMadeAt, freezeRequestedAt: freezeRequestedAt, ledger: ledger,
      statement: statement, readText: readText
    )
    guard let data = try? JSONEncoder().encode(snap) else { return }
    var url = Self.storeURL
    // Encrypted at rest, readable only while the phone is unlocked, and kept
    // out of iCloud and computer backups.
    try? data.write(to: url, options: [.atomic, .completeFileProtection])
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try? url.setResourceValues(values)
  }

  private func restore() {
    guard let data = try? Data(contentsOf: Self.storeURL),
          let snap = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
    restoring = true
    language = snap.language
    account = snap.account
    record = snap.record
    hasRecord = snap.hasRecord
    readEngine = snap.readEngine
    readAt = snap.readAt
    doneSteps = Set(snap.doneSteps)
    planMadeAt = snap.planMadeAt
    freezeRequestedAt = snap.freezeRequestedAt
    ledger = snap.ledger
    statement = snap.statement
    readText = snap.readText ?? snap.account
    restoring = false
  }
}

/// The example accounts offered on the first screen.
enum DemoText {
  static func examples(_ language: AppLanguage) -> [String] {
    language == .ko
      ? [
        "10분 전에 검사라는 사람 전화를 받고 신한은행 제 계좌에서 국민은행 110-234-567890 으로 320만 원을 보냈어요. 보내준 링크로 앱도 깔았어요.",
        "1시간 전에 딸이라면서 폰이 고장 났다는 카톡이 와서 카카오뱅크 계좌로 85만 원을 보내고 신분증 사진도 보냈어요.",
        "어제 중고 노트북 값으로 45만 원을 보냈는데 물건이 안 오고 판매자가 연락을 끊었어요.",
      ]
      : [
        "About 10 minutes ago a man who said he was a prosecutor called and told me my account was used in a crime. I sent 3,200,000 won from my Shinhan account to Kookmin 110-234-567890. I also installed the app he sent me.",
        "An hour ago I got a KakaoTalk message from my daughter saying her phone broke. I sent 850,000 won to a KakaoBank account and a photo of my ID card.",
        "Yesterday I paid 450,000 won for a secondhand laptop and it never arrived. The seller stopped answering.",
      ]
  }
}
