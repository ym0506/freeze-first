import Foundation

/// Which side of the transfer a named bank was on.
///
/// A model can point at a bank that really is in the text and still put it on
/// the wrong side, and a quote check cannot catch that: "케이뱅크인데 돌려받을 수
/// 있나요" names a bank and says nothing about whose it is. So the side is kept
/// only when the words next to the bank's name say it: "제 국민은행 계좌에서",
/// "신한은행 110-…으로", "from my Kookmin account", "to NH account 301-…".
/// Otherwise the bank is handed to the person to place.
public enum BankSide: String, Sendable {
  case sender, receiver

  private static let ownBefore = ["제 ", "내 ", "저의 ", "나의 ", "본인 ", "my ", "my own "]
  private static let toBefore = [" to ", " to a ", " to an ", " to the ", " into "]

  private static let nameTail = "(?:은행|뱅크| bank)?"
  private static let accountTail = "\\s*(?:계좌|통장|account|acct)?\\s*(?:번호|number|no\\.?)?\\s*[0-9\\- ]{0,26}"
  /// "… 계좌에서": money left this account.
  private static let fromAfter = try! NSRegularExpression(
    pattern: "^" + nameTail + "\\s*(?:제|내|저의|나의|본인)?\\s*(?:계좌|통장|account|acct)\\s*[0-9\\- ]{0,26}(?:에서| from)"
  )
  /// "…(으)로" followed by a space or the end: money went to this bank or account.
  private static let toAfter = try! NSRegularExpression(
    pattern: "^" + nameTail + accountTail + "(?:으로|로)(?=\\s|$)"
  )

  /// True when the words around this mention say the bank was on `side`.
  public func isShown(
    at mention: BankDirectory.Mention, in text: String, others: [BankDirectory.Mention]
  ) -> Bool {
    let hay = text.lowercased() as NSString
    let start = mention.location
    let end = min(hay.length, start + (mention.alias as NSString).length)
    guard start <= hay.length else { return false }
    let before = " " + hay.substring(with: NSRange(location: max(0, start - 10), length: min(10, start)))
    let after = hay.substring(with: NSRange(location: end, length: min(48, hay.length - end)))
    let afterRange = NSRange(location: 0, length: (after as NSString).length)
    let own = Self.ownBefore.contains { before.hasSuffix(" " + $0) || before.hasSuffix($0) }
    let from = Self.fromAfter.firstMatch(in: after, range: afterRange) != nil

    switch self {
    case .sender:
      return own || from
    case .receiver:
      if own || from { return false }
      if Self.toBefore.contains(where: { before.hasSuffix($0) }) { return true }
      if Self.toAfter.firstMatch(in: after, range: afterRange) != nil { return true }
      // An account number right after the name, with no other bank and no
      // "from" in between: "수협 계좌였고 번호는 1010-…".
      for account in Parsers.sensitiveNumbers(in: text) where account.kind == .account {
        let gap = account.range.location - end
        guard gap >= 0, gap <= 30 else { continue }
        let between = hay.substring(with: NSRange(location: end, length: gap))
        if between.contains("에서") || between.contains("from") { continue }
        if others.contains(where: { $0.location >= end && $0.location < account.range.location }) {
          continue
        }
        let tailStart = account.range.location + account.range.length
        let tail = hay.substring(with: NSRange(
          location: min(tailStart, hay.length), length: min(6, max(0, hay.length - tailStart))
        ))
        if tail.hasPrefix("에서") || tail.hasPrefix(" from") { continue }
        return true
      }
      return false
    }
  }
}
