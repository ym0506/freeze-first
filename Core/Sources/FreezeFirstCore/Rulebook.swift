import Foundation

/// Text in the two languages the app ships with.
public struct Bilingual: Codable, Equatable, Sendable {
  public let en: String
  public let ko: String

  public init(en: String, ko: String) {
    self.en = en
    self.ko = ko
  }

  public func text(_ lang: AppLanguage) -> String { lang == .ko ? ko : en }
}

public enum AppLanguage: String, Codable, CaseIterable, Sendable {
  case en, ko
}

/// An official page or article a step rests on.
public struct RuleSource: Codable, Equatable, Sendable, Identifiable {
  public let id: String
  public let title: String
  public let url: String
  /// The sentence relied on, copied as written.
  public let quote: String
  /// ISO date somebody last read the page.
  public let verifiedOn: String
  /// "official" (read on the issuer's own page), "mirror" or "secondary".
  public let status: String
}

public struct StepCondition: Codable, Equatable, Sendable {
  public var kinds: [ScamKind]?
  public var payments: [PaymentMethod]?
  public var maliciousApp: [TriState]?
  public var sharedIdentity: [TriState]?

  public init(
    kinds: [ScamKind]? = nil, payments: [PaymentMethod]? = nil,
    maliciousApp: [TriState]? = nil, sharedIdentity: [TriState]? = nil
  ) {
    self.kinds = kinds
    self.payments = payments
    self.maliciousApp = maliciousApp
    self.sharedIdentity = sharedIdentity
  }

  func matches(_ r: IncidentRecord) -> Bool {
    if let kinds, !kinds.contains(r.kind.value ?? .unknown) { return false }
    if let payments, !payments.contains(r.paymentMethod.value ?? .unknown) { return false }
    if let maliciousApp, !maliciousApp.contains(r.maliciousApp.value ?? .unknown) { return false }
    if let sharedIdentity, !sharedIdentity.contains(r.sharedIdentity.value ?? .unknown) {
      return false
    }
    return true
  }
}

public struct StepCall: Codable, Equatable, Sendable {
  public enum Target: String, Codable, Sendable {
    /// The bank the money went to.
    case receiverBank
    /// The person's own bank.
    case senderBank
    /// A fixed public number written in the rulebook.
    case fixed
  }

  public let target: Target
  public let number: String?
  public let label: Bilingual?
}

public struct StepDeadline: Codable, Equatable, Sendable {
  /// Business days counted from the moment of the phone request.
  public let businessDays: Int
  public let label: Bilingual
}

public struct StepLink: Codable, Equatable, Sendable {
  public let label: Bilingual
  public let url: String
}

public struct RuleStep: Codable, Equatable, Sendable, Identifiable {
  public let id: String
  public let order: Int
  public let when: StepCondition?
  public let title: Bilingual
  public let body: Bilingual
  public let calls: [StepCall]?
  /// Name of the call script to attach ("freezeRequest").
  public let script: String?
  public let deadline: StepDeadline?
  public let sourceIDs: [String]
  public let links: [StepLink]?
}

public struct Rulebook: Codable, Equatable, Sendable {
  public let version: String
  public let jurisdiction: String
  public let disclaimer: Bilingual
  /// ISO dates that are not business days, besides weekends.
  public let holidays: [String]
  public let holidaysSource: String?
  public let sources: [RuleSource]
  public let steps: [RuleStep]

  public static func load(from data: Data) throws -> Rulebook {
    try JSONDecoder().decode(Rulebook.self, from: data)
  }

  public func source(_ id: String) -> RuleSource? {
    sources.first { $0.id == id }
  }

  /// Problems that should stop a rulebook from shipping.
  public func lint() -> [String] {
    var problems: [String] = []
    let ids = Set(sources.map(\.id))
    if Set(steps.map(\.id)).count != steps.count { problems.append("duplicate step id") }
    for s in steps {
      if s.sourceIDs.isEmpty { problems.append("step \(s.id) has no source") }
      for id in s.sourceIDs where !ids.contains(id) {
        problems.append("step \(s.id) cites unknown source \(id)")
      }
      for c in s.calls ?? [] where c.target == .fixed && (c.number ?? "").isEmpty {
        problems.append("step \(s.id) has a fixed call with no number")
      }
    }
    for src in sources {
      if src.url.isEmpty || src.verifiedOn.isEmpty {
        problems.append("source \(src.id) lacks url or date")
      }
      if src.status == "official" && src.quote.isEmpty {
        problems.append("source \(src.id) is official but has no quote")
      }
    }
    return problems
  }
}

/// A phone number the app is about to show, and where it came from.
public struct PlannedCall: Equatable, Sendable {
  public let label: String
  public let number: String
  public let sourceNote: String
}

public struct PlannedStep: Equatable, Sendable, Identifiable {
  public let id: String
  public let title: String
  public let body: String
  public let calls: [PlannedCall]
  /// Calls the plan wanted to offer but could not, because the bank is unknown
  /// or its number has not been verified. Shown as a prompt, never as a guess.
  public let missingCalls: [String]
  public let script: CallScript?
  public let deadline: Date?
  public let deadlineLabel: String?
  public let sources: [RuleSource]
  public let links: [StepLink]
}

public struct Planner: Sendable {
  public let rulebook: Rulebook
  public let banks: BankDirectory
  public let calendar: BusinessCalendar

  public init(rulebook: Rulebook, banks: BankDirectory) {
    self.rulebook = rulebook
    self.banks = banks
    self.calendar = BusinessCalendar(holidays: rulebook.holidays)
  }

  /// The ordered steps for this record. Pure: same input, same plan.
  /// - Parameters:
  ///   - anchor: the moment deadlines are counted from (the phone request if
  ///     known, otherwise when the plan was first shown).
  ///   - minutesSinceRead: time passed since the account was read.
  public func plan(
    for record: IncidentRecord, now anchor: Date, language: AppLanguage,
    minutesSinceRead: Int = 0
  ) -> [PlannedStep] {
    let now = anchor
    return rulebook.steps
      .filter { $0.when?.matches(record) ?? true }
      .sorted { $0.order < $1.order }
      .map { step in
        var calls: [PlannedCall] = []
        var missing: [String] = []
        var afterBanks = 0
        for call in step.calls ?? [] {
          switch call.target {
          case .fixed:
            if let number = call.number, !number.isEmpty {
              calls.append(PlannedCall(
                label: call.label?.text(language) ?? number, number: number,
                sourceNote: step.sourceIDs.first.flatMap { rulebook.source($0)?.title } ?? ""
              ))
            }
          case .receiverBank, .senderBank:
            let id = call.target == .receiverBank
              ? record.receiverBankID.value : record.senderBankID.value
            let role = call.target == .receiverBank
              ? (language == .ko ? "돈을 받은 은행" : "the bank that received the money")
              : (language == .ko ? "내 은행" : "your own bank")
            if let bank = banks.bank(id: id), let number = bank.verifiedHotline {
              let name = language == .ko ? bank.nameKo : bank.nameEn
              // Only some banks state on their own site that the line is staffed at all hours.
              let hours = bank.open24h == true
                ? (language == .ko ? "24시간" : "open 24 hours")
                : (language == .ko ? "안 받으면 바로 112" : "if no answer, call 112")
              if let same = calls.firstIndex(where: { $0.number == number }) {
                // Same bank on both sides: one button, not two with the same number.
                let both = language == .ko ? "보낸 곳과 받은 곳이 같은 은행" : "both sides of the transfer"
                calls[same] = PlannedCall(
                  label: "\(name) (\(both)) · \(hours)", number: number,
                  sourceNote: calls[same].sourceNote
                )
              } else {
                calls.append(PlannedCall(
                  label: "\(name) (\(role)) · \(hours)", number: number,
                  sourceNote: "\(bank.hotlineSource ?? "") · \(bank.verifiedOn ?? "")"
                ))
                afterBanks = calls.count
              }
            } else {
              missing.append(role)
            }
          }
        }
        // Banks the text names without saying which side they were on. The
        // request may go to either bank, so their numbers are offered as they
        // are, labelled as named and not as sender or receiver.
        let wantsBank = (step.calls ?? []).contains { $0.target != .fixed }
        var offeredNamed = false
        if wantsBank {
          for id in record.unplacedBankIDs ?? [] {
            guard let bank = banks.bank(id: id), let number = bank.verifiedHotline,
                  !calls.contains(where: { $0.number == number }) else { continue }
            let name = language == .ko ? bank.nameKo : bank.nameEn
            let hours = bank.open24h == true
              ? (language == .ko ? "24시간" : "open 24 hours")
              : (language == .ko ? "안 받으면 바로 112" : "if no answer, call 112")
            let tag = language == .ko ? "글에 나온 은행" : "named in your text"
            // After the police number: the app has not confirmed this bank's part.
            calls.append(PlannedCall(
              label: "\(name) (\(tag)) · \(hours)", number: number,
              sourceNote: "\(bank.hotlineSource ?? "") · \(bank.verifiedOn ?? "")"
            ))
            offeredNamed = true
          }
        }
        _ = (afterBanks, offeredNamed)
        let script: CallScript? = step.script == "freezeRequest"
          ? CallScript.freezeRequest(
            record: record, banks: banks, minutesSinceRead: minutesSinceRead
          ) : nil
        let deadline = step.deadline.map {
          calendar.date(byAddingBusinessDays: $0.businessDays, to: now)
        }
        return PlannedStep(
          id: step.id, title: step.title.text(language), body: step.body.text(language),
          calls: calls, missingCalls: missing, script: script, deadline: deadline,
          deadlineLabel: step.deadline?.label.text(language),
          sources: step.sourceIDs.compactMap { rulebook.source($0) },
          links: step.links ?? []
        )
      }
  }
}

/// Counts business days in Korea Standard Time: Monday to Friday, minus listed holidays.
public struct BusinessCalendar: Sendable {
  public let holidays: Set<String>
  private let calendar: Calendar
  private let formatter: DateFormatter

  public init(holidays: [String]) {
    self.holidays = Set(holidays)
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "Asia/Seoul")!
    calendar = cal
    let f = DateFormatter()
    f.calendar = cal
    f.timeZone = cal.timeZone
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyy-MM-dd"
    formatter = f
  }

  public func isBusinessDay(_ date: Date) -> Bool {
    let weekday = calendar.component(.weekday, from: date)
    if weekday == 1 || weekday == 7 { return false }
    return !holidays.contains(formatter.string(from: date))
  }

  /// The end of the n-th business day after `start` (the start day itself is not counted).
  public func date(byAddingBusinessDays n: Int, to start: Date) -> Date {
    var day = calendar.startOfDay(for: start)
    var left = n
    while left > 0 {
      day = calendar.date(byAdding: .day, value: 1, to: day)!
      if isBusinessDay(day) { left -= 1 }
    }
    return calendar.date(bySettingHour: 23, minute: 59, second: 59, of: day)!
  }

  public func isoDay(_ date: Date) -> String { formatter.string(from: date) }
}
