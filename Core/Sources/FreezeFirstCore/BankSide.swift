import Foundation

/// Which side of the transfer a named bank was on.
///
/// A model can point at a bank that really is in the text and still put it on
/// the wrong side, and a quote check cannot catch that: "케이뱅크인데 돌려받을 수
/// 있나요" names a bank and says nothing about whose it is. So the side is kept
/// only when the words next to the bank's name say it: "제 국민은행 계좌에서",
/// "신한은행 110-…으로", "from my Kookmin account", "sent … to NH account 301-…".
/// Otherwise the bank is handed to the person to place.
///
/// The cues are deliberately narrow. "토스뱅크로 이체했어요" can mean to Toss Bank
/// or by way of it, and "went to Shinhan Bank to report it" is no transfer, so
/// neither counts.
public enum BankSide: String, Sendable {
  case sender, receiver

  private static let ownBefore = ["제 ", "내 ", "저의 ", "나의 ", "본인 ", "my ", "my own "]

  private static func regex(_ pattern: String) -> NSRegularExpression {
    try! NSRegularExpression(pattern: pattern)
  }

  private static let nameTail = "(?:은행|뱅크| bank)?"
  private static let digits = "[0-9\\- ]{0,26}"
  /// "… (제) 계좌에서", "… 110-… 계좌에서": the money left this account. Korean
  /// only: in English "from" stands before the thing it belongs to.
  private static let fromAfter = regex(
    "^" + nameTail + "\\s*(?:제|내|저의|나의|본인)?\\s*" + digits + "\\s*(?:계좌|통장)\\s*" + digits + "\\s*에서"
  )
  /// "from Kookmin account": needs the word "account", so that "from Hana
  /// Bank's fraud team" is not a transfer.
  private static let accountAfter = regex("^" + nameTail + "\\s*(?:account|acct)\\b")
  /// "… 계좌로", "… 110-…으로": an account word or an account number stands
  /// between the name and "(으)로", and a space or the end follows.
  private static let toAfter = regex(
    "^" + nameTail + "\\s*(?:(?:계좌|통장)\\s*(?:번호)?\\s*" + digits + "|[0-9][0-9\\- ]{5,26})\\s*(?:으로|로)(?=\\s|$)"
  )
  /// "sent … to", "transferred … to a": a verb of sending earlier in the same sentence.
  private static let sentTo = regex(
    "\\b(?:sent|send|sending|transferred|transfer|wired|wire|paid|pay|deposited|deposit|remitted|moved)\\b"
      + "(?:[^.?!]|\\.[0-9]){0,70}\\bto (?:a |an |the |his |her |their )?$"
  )
  /// What may stand between a bank's name and an account number for the number
  /// to count as that bank's: "수협 계좌였고 번호는 1010-…", "NH account 301-…".
  private static let plainGap = regex(
    "^\\s*(?:계좌|통장|account|acct)?(?:였고|이었고|이고|인데|이며|고)?,?\\s*(?:번호|number|no\\.?)?\\s*(?:는|은|가|:|is)?\\s*$"
  )
  /// After an account number: the money came out of it.
  private static let leavesAfterNumber = regex("^\\s*(?:계좌|통장|account|acct)?\\s*(?:에서|from\\b)")

  private static func matches(_ r: NSRegularExpression, _ s: String) -> Bool {
    r.firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length)) != nil
  }

  /// True when the words around this mention say the bank was on `side`.
  public func isShown(
    at mention: BankDirectory.Mention, in text: String, others: [BankDirectory.Mention]
  ) -> Bool {
    let hay = text.lowercased() as NSString
    let start = mention.location
    guard start <= hay.length else { return false }
    let end = min(hay.length, start + (mention.alias as NSString).length)
    // A leading space stands in for the start of the text, so that "제 " counts
    // at the very beginning and "어제 " never does.
    let before = " " + hay.substring(with: NSRange(location: max(0, start - 90), length: min(90, start)))
    let after = hay.substring(with: NSRange(location: end, length: min(60, hay.length - end)))
    let own = Self.ownBefore.contains { before.hasSuffix(" " + $0) }
    let from = Self.matches(Self.fromAfter, after)
      || (before.hasSuffix(" from ") && Self.matches(Self.accountAfter, after))

    switch self {
    case .sender:
      return own || from
    case .receiver:
      if own || from { return false }
      if Self.matches(Self.toAfter, after) { return true }
      if Self.matches(Self.sentTo, before) { return true }
      // An account number straight after the name: "수협 계좌였고 번호는 1010-…".
      for account in Parsers.sensitiveNumbers(in: text) where account.kind == .account {
        let gap = account.range.location - end
        guard gap >= 0, gap <= 30 else { continue }
        let between = hay.substring(with: NSRange(location: end, length: gap))
        guard Self.matches(Self.plainGap, between) else { continue }
        if others.contains(where: { $0.location >= end && $0.location < account.range.location }) {
          continue
        }
        let tailStart = min(account.range.location + account.range.length, hay.length)
        let tail = hay.substring(with: NSRange(location: tailStart, length: min(12, hay.length - tailStart)))
        if Self.matches(Self.leavesAfterNumber, tail) { continue }
        return true
      }
      return false
    }
  }
}
