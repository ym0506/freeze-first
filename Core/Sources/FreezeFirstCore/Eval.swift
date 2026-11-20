import Foundation

/// One written account with the answers a careful reader would give.
public struct EvalCase: Codable, Equatable, Sendable, Identifiable {
  public struct Expected: Codable, Equatable, Sendable {
    public var kind: ScamKind
    public var amountKRW: Int?
    public var senderBankID: String?
    public var receiverBankID: String?
    public var receiverAccountDigits: String?
    public var minutesSinceTransfer: Int?
    public var maliciousApp: TriState
    public var sharedIdentity: TriState
  }

  public let id: String
  public let language: String
  /// "dev" cases may be used while writing prompts; "held" cases may not.
  public let split: String
  public let text: String
  public let expected: Expected
  public let note: String?
}

public enum FieldOutcome: String, Codable, Sendable {
  /// The value matches, or both are empty.
  case correct
  /// The record is empty where an answer was expected. Costs time, not safety.
  case missed
  /// The record holds a value that is not the expected one. This is the failure that matters.
  case wrong
}

public struct CaseScore: Codable, Equatable, Sendable {
  public let caseID: String
  public let engine: Engine
  public let outcomes: [String: FieldOutcome]
  public let seconds: Double
  public let error: String?

  public init(
    caseID: String, engine: Engine, outcomes: [String: FieldOutcome],
    seconds: Double, error: String? = nil
  ) {
    self.caseID = caseID
    self.engine = engine
    self.outcomes = outcomes
    self.seconds = seconds
    self.error = error
  }
}

public enum Scoring {
  public static let fields = [
    "kind", "amount", "senderBank", "receiverBank", "account", "minutes",
    "maliciousApp", "sharedIdentity",
  ]

  private static func compare<T: Equatable>(_ got: T?, _ want: T?) -> FieldOutcome {
    switch (got, want) {
    case (nil, nil): return .correct
    case (nil, _?): return .missed
    case let (g?, w?): return g == w ? .correct : .wrong
    case (_?, nil): return .wrong
    }
  }

  public static func score(_ record: IncidentRecord, against e: EvalCase.Expected)
    -> [String: FieldOutcome] {
    func tri(_ got: TriState?, _ want: TriState) -> FieldOutcome {
      let g = got ?? .unknown
      if g == want { return .correct }
      return g == .unknown ? .missed : .wrong
    }
    let gotKind = record.kind.value.flatMap { $0 == .unknown ? nil : $0 }
    let wantKind: ScamKind? = e.kind == .unknown ? nil : e.kind
    return [
      "kind": compare(gotKind, wantKind),
      "amount": compare(record.amountKRW.value, e.amountKRW),
      "senderBank": compare(record.senderBankID.value, e.senderBankID),
      "receiverBank": compare(record.receiverBankID.value, e.receiverBankID),
      "account": compare(
        record.receiverAccount.value.map { $0.filter(\.isNumber) }, e.receiverAccountDigits
      ),
      "minutes": compare(record.minutesSinceTransfer.value, e.minutesSinceTransfer),
      "maliciousApp": tri(record.maliciousApp.value, e.maliciousApp),
      "sharedIdentity": tri(record.sharedIdentity.value, e.sharedIdentity),
    ]
  }

  public struct Summary: Codable, Equatable, Sendable {
    public var cases = 0
    public var correct = 0
    public var missed = 0
    public var wrong = 0
    public var errors = 0
    public var medianSeconds = 0.0
    public var total: Int { correct + missed + wrong }
  }

  public static func summarize(_ scores: [CaseScore]) -> Summary {
    var s = Summary()
    s.cases = scores.count
    for score in scores {
      if score.error != nil { s.errors += 1 }
      for o in score.outcomes.values {
        switch o {
        case .correct: s.correct += 1
        case .missed: s.missed += 1
        case .wrong: s.wrong += 1
        }
      }
    }
    let times = scores.map(\.seconds).sorted()
    if !times.isEmpty { s.medianSeconds = times[times.count / 2] }
    return s
  }
}
