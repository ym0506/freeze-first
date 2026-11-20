import Foundation

/// Turns what a model said into a record the app is willing to act on.
///
/// The rule is simple: a value is accepted only when the words the model quoted
/// are really in the person's text, and the value itself is read from those
/// words by code. Anything else is left empty and the person is asked.
public struct Verifier: Sendable {
  public let banks: BankDirectory

  public init(banks: BankDirectory) {
    self.banks = banks
  }

  public func verify(_ draft: ExtractionDraft, against text: String) -> IncidentRecord {
    var record = IncidentRecord()

    // Kind: a label, so it needs a supporting quote. It also drives the plan,
    // which is why the review screen always shows it for confirmation.
    if let kind = ScamKind(rawValue: draft.kind), kind != .unknown,
       Parsers.contains(text, quote: draft.kindQuote) {
      record.kind = Checked(value: kind, origin: .quoted, quote: draft.kindQuote)
    }

    if let method = PaymentMethod(rawValue: draft.paymentMethod), method != .unknown {
      record.paymentMethod = Checked(value: method, origin: .quoted)
    }

    // Amount: parsed by code from the quoted words; the model never supplies digits.
    if Parsers.contains(text, quote: draft.amountQuote),
       let m = Parsers.money(in: draft.amountQuote).first {
      record.amountKRW = Checked(value: m.amountKRW, origin: .quoted, quote: draft.amountQuote)
    } else {
      let all = Parsers.money(in: text)
      if Set(all.map(\.amountKRW)).count == 1, let only = all.first {
        record.amountKRW = Checked(value: only.amountKRW, origin: .codeFound, quote: only.text)
      }
    }

    // Banks: the quote must be in the text and name exactly one bank from the table.
    let sender = bank(fromQuote: draft.senderBankQuote, text: text)
    let receiver = bank(fromQuote: draft.receiverBankQuote, text: text)
    if let sender, let receiver, sender.id == receiver.id, sender.quote == receiver.quote {
      // The same words cannot be both sides. Keep neither; ask.
    } else {
      if let sender {
        record.senderBankID = Checked(value: sender.id, origin: .quoted, quote: sender.quote)
      }
      if let receiver {
        record.receiverBankID = Checked(value: receiver.id, origin: .quoted, quote: receiver.quote)
      }
    }

    // Account number: found by pattern, and only when there is exactly one.
    let accounts = Parsers.accountNumbers(in: text)
    if Set(accounts.map { $0.filter(\.isNumber) }).count == 1, let only = accounts.first {
      record.receiverAccount = Checked(value: only, origin: .codeFound, quote: only)
    }

    // Time: read by code from the quoted words, else from the whole text.
    if Parsers.contains(text, quote: draft.whenQuote),
       let t = Parsers.minutesAgo(in: draft.whenQuote) {
      record.minutesSinceTransfer = Checked(value: t.minutes, origin: .quoted, quote: t.text)
    } else if let t = Parsers.minutesAgo(in: text) {
      record.minutesSinceTransfer = Checked(value: t.minutes, origin: .codeFound, quote: t.text)
    }

    record.maliciousApp = flag(draft.maliciousApp, quote: draft.maliciousAppQuote, text: text)
    record.sharedIdentity = flag(draft.sharedIdentity, quote: draft.sharedIdentityQuote, text: text)
    return record
  }

  /// With no model at all, code can still find the amount, the account number,
  /// the time and, when only one bank is named, nothing about its role.
  public func codeOnly(_ text: String) -> IncidentRecord {
    verify(ExtractionDraft(), against: text)
  }

  private func bank(fromQuote quote: String, text: String) -> (id: String, quote: String)? {
    guard Parsers.contains(text, quote: quote), let id = banks.onlyBank(in: quote) else {
      return nil
    }
    return (id, quote)
  }

  /// "yes" and "no" both need words from the text; otherwise the answer is unknown.
  private func flag(_ raw: String, quote: String, text: String) -> Checked<TriState> {
    guard let state = TriState(rawValue: raw), state != .unknown,
          Parsers.contains(text, quote: quote) else {
      return Checked(value: .unknown, origin: .missing)
    }
    return Checked(value: state, origin: .quoted, quote: quote)
  }
}
