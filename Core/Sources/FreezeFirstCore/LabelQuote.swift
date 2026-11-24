import Foundation

/// The kind of fraud, how the money was sent, and the yes-or-no answers are
/// labels: the model picks one and quotes the words that show it. These rules
/// decide which quotes count for a label. Amounts, banks and times never use
/// them; those need the exact words.
///
/// The rule of the app holds here too: when in doubt, leave the label empty
/// and ask. None of these rules ever changes the label the model chose.
public enum LabelQuote {
  /// A quote for how the money was sent: the exact words of the text, ignoring
  /// case, spacing, quote marks around it and the kind of quote mark used.
  public static func exact(_ quote: String, in text: String) -> String? {
    let q = trimmed(quote)
    guard q.count >= 2, Parsers.contains(plainMarks(text), quote: plainMarks(q)) else { return nil }
    return ownWords(Array(q), in: Array(text)).map { String(Array(text)[$0]) } ?? q
  }

  /// A quote for a yes-or-no answer. Exact, as above, and three more checks,
  /// each of which leaves the answer empty when it fails:
  /// - the words must be found in place, so their neighbours can be read;
  /// - no "not" may stand just before or after them ("깔았어요" out of
  ///   "안 깔았어요", "앱 설치" out of "앱 설치 안 했어요", "I did" out of "I didn't");
  /// - the quote must agree with the answer: a "yes" quote holds no "not",
  ///   and a "no" quote does.
  public static func forAnswer(_ quote: String, yes: Bool, in text: String) -> String? {
    guard let words = exact(quote, in: text) else { return nil }
    let t = Array(text)
    guard let range = ownWords(Array(trimmed(quote)), in: t) else { return nil }
    let before = String(t[max(0, range.lowerBound - 3)..<range.lowerBound]).lowercased()
    let after = String(t[range.upperBound..<min(t.count, range.upperBound + 5)]).lowercased()
    if ["안", "못"].contains(where: { before.contains($0) }) { return nil }
    let notAfter = ["n't", "n’t", " not", "지 않", "지않", "지 못", "지못", " 안 ", " 안했", " 못 ", " 못했"]
    if notAfter.contains(where: { after.hasPrefix($0) }) { return nil }
    return saysNot(words) == !yes ? words : nil
  }

  /// Whether the words say "not". Used only to check that a quote agrees with
  /// a yes or a no.
  static func saysNot(_ s: String) -> Bool {
    let l = " " + s.lowercased() + " "
    let marks = ["안 ", "안했", "않", "못 ", "못했", "없", "아니", " not ", "n't", "n’t", " never ", " no "]
    return marks.contains(where: { l.contains($0) })
  }

  /// A quote for the kind of fraud. Besides an exact quote, this also accepts
  /// one whose ending was changed, because the small on-device model often
  /// copies a sentence and rewrites its end ("전화받고" comes back as
  /// "전화받았어요"). The text must hold the quote's beginning word for word: at
  /// least six characters and 60 percent of it, with at most six characters
  /// left over. What is kept is the text's own words. Returns those words and
  /// the left-over ending, so that the caller can check neither says otherwise.
  public static func forKind(_ quote: String, in text: String) -> (words: String, leftOver: String)? {
    if let words = exact(quote, in: text) { return (words, "") }
    let q = Array(trimmed(quote))
    let t = Array(text)
    guard q.count >= 2, !t.isEmpty else { return nil }
    let qk = q.map(key), tk = t.map(key)
    var best = 0, at = 0
    for start in tk.indices where tk[start] == qk[0] {
      var n = 0
      while n < qk.count, start + n < tk.count, tk[start + n] == qk[n] { n += 1 }
      if n > best { best = n; at = start }
    }
    guard best >= 6, qk.count - best <= 6, Double(best) >= Double(qk.count) * 0.6 else { return nil }
    let leftOver = String(q[best...])
    // Finish the word the run stops in, so "전화받" is kept as "전화받고".
    var end = at + best
    while end < t.count, end - (at + best) < 4, !t[end].isWhitespace, !t[end].isPunctuation {
      end += 1
    }
    let kept = String(t[at..<end]).trimmingCharacters(in: .whitespaces)
    return kept.count >= 2 ? (kept, leftOver) : nil
  }

  /// Where the quote's characters stand in the text, compared one by one
  /// (case and quote marks aside). Nil when spacing differs.
  private static func ownWords(_ q: [Character], in t: [Character]) -> Range<Int>? {
    guard !q.isEmpty, q.count <= t.count else { return nil }
    let qk = q.map(key), tk = t.map(key)
    for start in 0...(tk.count - qk.count) where Array(tk[start..<(start + qk.count)]) == qk {
      return start..<(start + qk.count)
    }
    return nil
  }

  private static let marks: Set<Character> = ["\"", "'", "“", "”", "‘", "’", "`", "「", "」", "『", "』"]

  private static func key(_ c: Character) -> String {
    if marks.contains(c) { return "'" }
    if c.isWhitespace { return " " }
    return c.lowercased()
  }

  private static func plainMarks(_ s: String) -> String {
    String(s.map { marks.contains($0) ? "'" : $0 })
  }

  /// Quote marks, spaces and full stops around a quote are not words of the text.
  private static func trimmed(_ s: String) -> String {
    s.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines
      .union(CharacterSet(charactersIn: "\"'“”‘’`「」『』.,!?…")))
  }
}

/// Words that show a kind of fraud. Used only to catch a model that names one
/// kind while quoting words of another ("검찰이라고 해서 돈 보냈는데" read as a
/// loan). Such a kind is not kept; the person is asked. Code never picks a kind.
public enum KindCues {
  /// Regular expressions, matched case-blind. Each is written so that it does
  /// not fire inside an unrelated word ("딸기", "주식회사", "investigator").
  static let patterns: [ScamKind: [String]] = [
    .impersonation: ["검사(라|가|님|를|이|인|라는|라며|라고)", "검찰", "지검", "경찰", "수사관", "수사(에|를|중|기관)",
                     "금감원", "금융감독원", "금융위", "법원",
                     "\\bprosecutor", "\\bpolice\\b", "\\binvestigat", "\\bcourt\\b", "supervisory service",
                     "\\bfss\\b", "\\bdetective"],
    .loan: ["대출", "대환", "저금리", "신용점수", "신용등급",
            "\\bloans?\\b", "\\blender", "credit score", "\\brefinanc"],
    .messenger: ["딸(이|한테|인데|이라|이라고|이라며)", "아들(이|한테|인데|이라|이라고|이라며)", "엄마(야|가|인데|라고|라며)",
                 "아빠(야|가|인데|라고|라며)", "액정", "폰 고장", "폰이 고장", "휴대폰 고장",
                 "\\bmy (son|daughter|mom|mum|mother|dad|father)\\b",
                 "phone (broke|is broken|was broken|cracked)", "screen (broke|cracked)"],
    .investment: ["투자", "리딩방", "주식(?!회사)", "코인(?!노래)", "가상자산", "수익률",
                  "\\binvest(ment|ments|ing|ed|or|ors|s)?\\b", "\\btrading\\b", "\\bcrypto",
                  "\\bstocks?\\b", "guaranteed", "\\busdt\\b"],
    .goodsTrade: ["중고", "당근", "번개장터", "중고나라", "판매자",
                  "\\bseller", "\\bshipping\\b", "\\bshipped\\b", "\\bkarrot\\b", "\\bmarketplace\\b",
                  "second-hand", "secondhand"],
  ]

  /// The kinds whose words are in the text.
  public static func kinds(in text: String) -> Set<ScamKind> {
    var out = Set<ScamKind>()
    for (kind, list) in patterns where list.contains(where: {
      text.range(of: $0, options: [.regularExpression, .caseInsensitive]) != nil
    }) {
      out.insert(kind)
    }
    return out
  }

  /// True when the quoted words do not point to a different kind: they name
  /// the kind the model chose, or no kind at all. A changed ending the text does
  /// not hold must not name any kind, since it is the model's words, not yours.
  public static func agree(_ said: ScamKind, words: String, leftOver: String = "") -> Bool {
    guard kinds(in: leftOver).isEmpty else { return false }
    let found = kinds(in: words)
    return found.isEmpty || found.contains(said)
  }
}
