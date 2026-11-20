import Foundation

/// What kind of fraud the person describes. The kind decides which steps apply:
/// Korea's payment-freeze law covers phone and messenger fraud but, in principle,
/// not fraud dressed up as a sale of goods or services.
public enum ScamKind: String, Codable, CaseIterable, Sendable {
  /// Someone posed as a prosecutor, the police, a regulator or a bank.
  case impersonation
  /// A fake loan offer that asked for fees or "repayment first".
  case loan
  /// A message from a "family member" or friend asking for money.
  case messenger
  /// A fake investment or "leading room" scheme.
  case investment
  /// A purchase or sale that never arrived (second-hand trade, online shop).
  case goodsTrade
  /// The text does not say enough to tell.
  case unknown
}

/// How the money left the person.
public enum PaymentMethod: String, Codable, CaseIterable, Sendable {
  case bankTransfer
  case cashHandover
  case giftCard
  case crypto
  case card
  case unknown
}

public enum TriState: String, Codable, CaseIterable, Sendable {
  case yes, no, unknown
}

/// Which model produced an answer. Shown on screen next to every result.
public enum Engine: String, Codable, Sendable {
  /// Apple's on-device model, reached through Firebase AI Logic.
  case onDevice
  /// A Gemini model in the cloud, reached through Firebase AI Logic.
  case cloud
  /// No model was used (code only, or the person typed the value).
  case none
}

/// What the model hands back. Every value that matters comes with the words
/// it was read from, so the app can check those words are really in the text.
public struct ExtractionDraft: Codable, Equatable, Sendable {
  public var kind: String
  public var kindQuote: String
  public var amountQuote: String
  /// When money was sent more than once: the words for each further amount.
  public var moreAmountQuotes: [String]
  public var senderBankQuote: String
  public var receiverBankQuote: String
  public var whenQuote: String
  public var paymentMethod: String
  public var paymentQuote: String
  public var maliciousApp: String
  public var maliciousAppQuote: String
  public var sharedIdentity: String
  public var sharedIdentityQuote: String

  public init(
    kind: String = "unknown", kindQuote: String = "", amountQuote: String = "",
    senderBankQuote: String = "", receiverBankQuote: String = "", whenQuote: String = "",
    paymentMethod: String = "unknown", paymentQuote: String = "",
    maliciousApp: String = "unknown",
    maliciousAppQuote: String = "", sharedIdentity: String = "unknown",
    sharedIdentityQuote: String = "", moreAmountQuotes: [String] = []
  ) {
    self.kind = kind
    self.kindQuote = kindQuote
    self.amountQuote = amountQuote
    self.moreAmountQuotes = moreAmountQuotes
    self.senderBankQuote = senderBankQuote
    self.receiverBankQuote = receiverBankQuote
    self.whenQuote = whenQuote
    self.paymentMethod = paymentMethod
    self.paymentQuote = paymentQuote
    self.maliciousApp = maliciousApp
    self.maliciousAppQuote = maliciousAppQuote
    self.sharedIdentity = sharedIdentity
    self.sharedIdentityQuote = sharedIdentityQuote
  }
}

/// Where a value in the record came from.
public enum FieldOrigin: String, Codable, Sendable {
  /// The model quoted words that are in the text, and code read the value from them.
  case quoted
  /// The model gave nothing usable; code found exactly one candidate in the text.
  case codeFound
  /// The person typed or corrected it.
  case typed
  /// Nothing reliable. The app asks instead of guessing.
  case missing
}

public struct Checked<Value: Codable & Equatable & Sendable>: Codable, Equatable, Sendable {
  public var value: Value?
  public var origin: FieldOrigin
  /// The words in the person's own text that back the value.
  public var quote: String?

  public init(value: Value?, origin: FieldOrigin, quote: String? = nil) {
    self.value = value
    self.origin = origin
    self.quote = quote
  }

  public static var missing: Checked<Value> { Checked(value: nil, origin: .missing) }
}

/// The checked record the rest of the app works from.
public struct IncidentRecord: Codable, Equatable, Sendable {
  public var kind: Checked<ScamKind>
  public var paymentMethod: Checked<PaymentMethod>
  public var amountKRW: Checked<Int>
  public var senderBankID: Checked<String>
  public var receiverBankID: Checked<String>
  /// Digits only. Never sent anywhere.
  public var receiverAccount: Checked<String>
  public var minutesSinceTransfer: Checked<Int>
  public var maliciousApp: Checked<TriState>
  public var sharedIdentity: Checked<TriState>
  /// Banks the text names without saying which side they were on. The person
  /// places them on the review screen. Optional so that older saved records load.
  public var unplacedBankIDs: [String]?

  public init(
    kind: Checked<ScamKind> = .missing,
    paymentMethod: Checked<PaymentMethod> = .missing,
    amountKRW: Checked<Int> = .missing,
    senderBankID: Checked<String> = .missing,
    receiverBankID: Checked<String> = .missing,
    receiverAccount: Checked<String> = .missing,
    minutesSinceTransfer: Checked<Int> = .missing,
    maliciousApp: Checked<TriState> = .missing,
    sharedIdentity: Checked<TriState> = .missing
  ) {
    self.kind = kind
    self.paymentMethod = paymentMethod
    self.amountKRW = amountKRW
    self.senderBankID = senderBankID
    self.receiverBankID = receiverBankID
    self.receiverAccount = receiverAccount
    self.minutesSinceTransfer = minutesSinceTransfer
    self.maliciousApp = maliciousApp
    self.sharedIdentity = sharedIdentity
  }

  /// Values the person still has to confirm or fill in before the plan is exact.
  public var openQuestions: [String] {
    var out: [String] = []
    if kind.value == nil || kind.value == .unknown { out.append("kind") }
    if amountKRW.value == nil { out.append("amount") }
    if receiverBankID.value == nil { out.append("receiverBank") }
    if senderBankID.value == nil { out.append("senderBank") }
    return out
  }
}
