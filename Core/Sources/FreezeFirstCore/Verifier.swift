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

    // Kind and payment method are labels, so each needs a supporting quote
    // (see LabelQuote for which quotes count). A kind whose quoted words point
    // to a different kind is not kept. Both drive the plan, and the review
    // screen shows both for confirmation.
    if let kind = ScamKind(rawValue: draft.kind), kind != .unknown,
       let quote = LabelQuote.forKind(draft.kindQuote, in: text),
       KindCues.agree(kind, words: quote.words, leftOver: quote.leftOver) {
      record.kind = Checked(value: kind, origin: .quoted, quote: quote.words)
    }
    if let method = PaymentMethod(rawValue: draft.paymentMethod), method != .unknown,
       let quote = LabelQuote.exact(draft.paymentQuote, in: text) {
      record.paymentMethod = Checked(value: method, origin: .quoted, quote: quote)
    }

    // Amount. The model points at words; code reads the number. Each quote must
    // hold exactly one amount, and that amount must be one the whole text holds,
    // so quoting "20만 원" out of "320만 원" gets nothing. When money was sent
    // more than once the model points at each amount and code adds them up; an
    // amount counts only as often as the text states it.
    let amountQuotes = ([draft.amountQuote] + draft.moreAmountQuotes)
      .map { $0.trimmingCharacters(in: .whitespaces) }
      .filter { !$0.isEmpty }
    if let first = amountQuotes.first, Parsers.contains(text, quote: first) {
      var left = Parsers.money(in: text)
      var counted: [Int] = []
      var total = 0
      var allRead = true
      let ns = text.lowercased() as NSString
      for quote in amountQuotes {
        guard Parsers.contains(text, quote: quote),
              let m = Parsers.onlyAmount(in: quote),
              let at = left.firstIndex(where: { $0.amountKRW == m.amountKRW }) else {
          allRead = false
          break
        }
        let place = left.remove(at: at).range
        // The same amount a second time counts only when the words around it
        // say it was sent again. "320만 원을 보냈어요. 그 320만 원 돌려받을 수
        // 있나요" and "320만 원(3,200,000 won)" state one transfer, not two.
        if counted.contains(m.amountKRW) {
          let before = ns.substring(with: NSRange(
            location: max(0, place.location - 14), length: min(14, place.location)
          ))
          let afterStart = min(ns.length, place.location + place.length)
          let after = ns.substring(with: NSRange(location: afterStart, length: min(8, ns.length - afterStart)))
          let againBefore = ["또", "추가", "다시", "한 번 더", "한번 더", "another", "again", "second", "more"]
          let againAfter = ["더", "추가", "more", "again"]
          guard againBefore.contains(where: { before.contains($0) })
            || againAfter.contains(where: { after.contains($0) }) else { continue }
        }
        counted.append(m.amountKRW)
        total += m.amountKRW
      }
      if allRead {
        record.amountKRW = Checked(
          value: total, origin: .quoted, quote: amountQuotes.joined(separator: " + ")
        )
      }
      // The model pointed at real words that code cannot read as one amount each
      // ("오백만원", or two amounts in one quote). A partial sum would be a wrong
      // total, so nothing is kept. Do not guess from elsewhere; ask.
    } else if let only = Parsers.onlyAmount(in: text) {
      record.amountKRW = Checked(value: only.amountKRW, origin: .codeFound, quote: only.text)
    }

    // Banks: the quote must be in the text and name exactly one bank from the table.
    let sender = bank(fromQuote: draft.senderBankQuote, text: text)
    let receiver = bank(fromQuote: draft.receiverBankQuote, text: text)
    if let sender, let receiver, sender.id == receiver.id,
       banks.mentions(in: text).filter({ $0.bankID == sender.id }).count < 2 {
      // One mention of a bank cannot be both sides. Keep neither; ask.
    } else {
      // The bank is in the text; whether it sent or received is kept only when
      // the words next to its name say so. Otherwise the person is asked.
      var unplaced: [String] = []
      if let sender {
        if sideIsShown(.sender, bankID: sender.id, text: text) {
          record.senderBankID = Checked(value: sender.id, origin: .quoted, quote: sender.quote)
        } else {
          unplaced.append(sender.id)
        }
      }
      if let receiver {
        if sideIsShown(.receiver, bankID: receiver.id, text: text) {
          record.receiverBankID = Checked(value: receiver.id, origin: .quoted, quote: receiver.quote)
        } else if !unplaced.contains(receiver.id) {
          unplaced.append(receiver.id)
        }
      }
      if !unplaced.isEmpty { record.unplacedBankIDs = unplaced }
    }

    // Every bank the text names and that is on neither side is listed, with or
    // without a model, so the plan can still offer its number. Code does not
    // put a bank on a side by itself: a trial of that on unseen accounts added
    // wrong values, and for the freeze request the law accepts either bank.
    let named = namedBanks(in: text)
    let placed = [record.senderBankID.value, record.receiverBankID.value]
    let unplacedNow = ((record.unplacedBankIDs ?? []) + named).reduce(into: [String]()) { out, id in
      if !placed.contains(id), !out.contains(id) { out.append(id) }
    }
    record.unplacedBankIDs = unplacedNow.isEmpty ? nil : unplacedNow

    // Account number: by pattern, and only when the words around it say it is
    // the account the money went to.
    if let account = Parsers.receivingAccount(in: text, bankAliases: banks.allAliases) {
      record.receiverAccount = Checked(value: account, origin: .codeFound, quote: account)
    }

    // Time, on the same terms as the amount.
    let whenQuote = draft.whenQuote.trimmingCharacters(in: .whitespaces)
    if !whenQuote.isEmpty, Parsers.contains(text, quote: whenQuote) {
      if let t = Parsers.onlyTime(in: whenQuote),
         Parsers.relativeTimes(in: text).contains(where: { $0.minutes == t.minutes }) {
        record.minutesSinceTransfer = Checked(value: t.minutes, origin: .quoted, quote: t.text)
      }
    } else if let t = Parsers.onlyTime(in: text) {
      record.minutesSinceTransfer = Checked(value: t.minutes, origin: .codeFound, quote: t.text)
    }

    record.maliciousApp = flag(draft.maliciousApp, quote: draft.maliciousAppQuote, text: text)
    record.sharedIdentity = flag(draft.sharedIdentity, quote: draft.sharedIdentityQuote, text: text)
    return record
  }

  /// With no model at all, code can still find one amount, one account number
  /// and one time, and list the banks the text names. It cannot tell the kind of
  /// fraud or which bank played which part.
  public func codeOnly(_ text: String) -> IncidentRecord {
    verify(ExtractionDraft(), against: text)
  }

  /// The bank a quote points at: the quote must be in the text, and exactly one
  /// bank must be named inside the quoted words, read in the context of the
  /// whole text (so "국민" counts in "국민으로 보냈어요" but not in "국민연금").
  /// Banks the text names as banks. Stricter than `mentions`: a short name that
  /// is also an ordinary word ("하나", "국민", "우체국", "credit union") counts
  /// only with a bank word straight after it, and "국민은행 직원이라는 사람" names
  /// someone claiming to be the bank, not a bank the money went through.
  private func namedBanks(in text: String) -> [String] {
    let hay = text.lowercased() as NSString
    let bankWords = ["은행", "뱅크", "계좌", "통장", " 계좌", " 통장", " bank", " account"]
    let claimWords = [
      "직원", "사칭", "이라고", "라고", "이라며", "라며", "이라는", "라는", "이라면서", "라면서",
      "'s ", "’s ", "staff", "employee", "officer", "fraud team",
    ]
    var out: [String] = []
    for m in banks.mentions(in: text) where !out.contains(m.bankID) {
      let end = min(hay.length, m.location + (m.alias as NSString).length)
      let after = hay.substring(with: NSRange(location: end, length: min(14, hay.length - end)))
      if BankDirectory.ambiguous.contains(m.alias) || m.alias == "credit union",
         !bankWords.contains(where: { after.hasPrefix($0) }) { continue }
      let tail = after.trimmingCharacters(in: .whitespaces)
      if claimWords.contains(where: { tail.hasPrefix($0) || after.hasPrefix($0) }) { continue }
      out.append(m.bankID)
    }
    return out
  }

  private func sideIsShown(_ side: BankSide, bankID: String, text: String) -> Bool {
    let all = banks.mentions(in: text)
    return all.filter { $0.bankID == bankID }.contains { mention in
      side.isShown(at: mention, in: text, others: all.filter { $0 != mention })
    }
  }

  private func bank(fromQuote quote: String, text: String) -> (id: String, quote: String)? {
    let q = quote.trimmingCharacters(in: .whitespaces)
    guard q.count >= 2 else { return nil }
    let hay = text.lowercased() as NSString
    let r = hay.range(of: q.lowercased())
    guard r.location != NSNotFound else { return nil }
    let inside = banks.mentions(in: text).filter {
      $0.location >= r.location && $0.location < r.location + r.length
    }
    let ids = Set(inside.map(\.bankID))
    guard ids.count == 1, let id = ids.first else { return nil }
    return (id, q)
  }

  /// "yes" and "no" both need words from the text; otherwise the answer is unknown.
  private func flag(_ raw: String, quote: String, text: String) -> Checked<TriState> {
    guard let state = TriState(rawValue: raw), state != .unknown,
          let words = LabelQuote.forAnswer(quote, yes: state == .yes, in: text) else {
      return Checked(value: .unknown, origin: .missing)
    }
    return Checked(value: state, origin: .quoted, quote: words)
  }
}
