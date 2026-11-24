import Foundation

/// Reads amounts, times and account numbers out of free text with plain code.
/// The model is never asked for a number; it is asked which words hold it.
///
/// The rule throughout: when in doubt, find nothing. A missed value costs the
/// person a few seconds of typing. A wrong one can send them down the wrong path.
public enum Parsers {
  // MARK: Money

  public struct MoneyMatch: Equatable, Sendable {
    public let amountKRW: Int
    public let text: String
    public let range: NSRange
  }

  /// Amounts above this are treated as not being amounts (10 trillion won).
  private static let maxAmount = 1e13

  private static let number = try! NSRegularExpression(
    pattern: #"^[0-9]{1,15}(?:,[0-9]{3})*(?:\.[0-9]{1,2})?(?![0-9]|\.[0-9]|,[0-9])"#
  )

  private static func isDigit(_ c: unichar) -> Bool { c >= 48 && c <= 57 }

  /// Characters that, directly before a number, mean it is part of something
  /// else: a longer number, a phone number, a range ("3~4천만원").
  private static let badBefore = Set("0123456789.,-~/:+".utf16)

  /// Words before a number that mean it is not money even if 만 follows
  /// ("비밀번호 1234만 알려줬어요": 만 is the particle "only").
  private static let notMoneyBefore = [
    "비밀번호", "비번", "뒷자리", "앞자리", "번호", "인증", "코드", "자리", "pin", "otp", "code",
    "생년월일", "생일", "전화", "연락처", "주민",
  ]

  /// Counters after a bare unit that mean people or things, not won ("3만 명").
  private static let counters = Set("명개번건장권살년월일시분초회통평주대곳")

  /// What may follow 원 when it really is the currency.
  private static let afterWon = Set("을를이가은는에도만씩의으과와정쯤짜어밖까부보넘입인이,.!?)\"'~…")

  private static func readNumber(_ ns: NSString, at i: Int) -> (value: Double, length: Int)? {
    let rest = NSRange(location: i, length: min(ns.length - i, 40))
    guard let m = number.firstMatch(in: ns as String, range: rest) else { return nil }
    let raw = ns.substring(with: m.range)
    // "2,3" or "1,00" are not numbers; a comma must group three digits.
    if raw.contains(",") {
      let whole = raw.split(separator: ".")[0].split(separator: ",")
      if whole.first.map({ $0.count > 3 }) ?? true { return nil }
    }
    guard let v = Double(raw.replacingOccurrences(of: ",", with: "")), v.isFinite else {
      return nil
    }
    return (v, m.range.length)
  }

  /// Parses one Korean amount starting at `start`, e.g. "1억 2천만 원", "3천5백만원", "2억5천".
  private static func koreanAmount(_ ns: NSString, at start: Int) -> MoneyMatch? {
    var i = start
    var total = 0.0
    var section = 0.0          // the part below 만 being built up
    var pending: Double?       // a number not yet given a unit
    var lastBig: Character?    // 억 or 만, whichever came last
    var sectionIsBareThousands = false
    var sawUnit = false
    var sawBigUnit = false
    var sawWon = false
    var end = start

    func skipSpace() {
      if i < ns.length, ns.character(at: i) == 32 { i += 1 }
    }

    loop: while i < ns.length {
      let c = ns.character(at: i)
      if isDigit(c) {
        guard pending == nil, let (v, len) = readNumber(ns, at: i) else { break loop }
        pending = v
        i += len
        end = i
        skipSpace()
        continue
      }
      guard let scalar = Unicode.Scalar(c) else { break loop }
      switch Character(scalar) {
      case "천", "백", "십":
        guard let p = pending, p < 10_000, p == p.rounded() else { break loop }
        let mult: Double = c == 0xCC9C ? 1_000 : (c == 0xBC31 ? 100 : 10)
        sectionIsBareThousands = section == 0 && mult == 1_000
        if mult != 1_000 { sectionIsBareThousands = false }
        section += p * mult
        pending = nil
        sawUnit = true
        i += 1
        end = i
        skipSpace()
      case "만", "억":
        section += pending ?? 0
        guard section > 0 else { break loop }
        total += section * (c == 0xB9CC ? 10_000 : 100_000_000)
        lastBig = c == 0xB9CC ? "만" : "억"
        section = 0
        pending = nil
        sectionIsBareThousands = false
        sawUnit = true
        sawBigUnit = true
        i += 1
        end = i
        skipSpace()
      case "원":
        sawWon = true
        i += 1
        end = i
        break loop
      default:
        break loop
      }
    }
    if pending != nil { sectionIsBareThousands = false }
    section += pending ?? 0
    // "2억5천" and "1억 2천" mean 2.5억 and 1.2억: a bare 천 after 억 counts in 만.
    if lastBig == "억", sectionIsBareThousands { section *= 10_000 }
    total += section

    guard total > 0, total <= maxAmount else { return nil }
    // A number counts as money only with 원, or with 만/억. "2천5백" alone does not.
    guard sawWon || sawBigUnit else { return nil }
    _ = sawUnit

    // What follows must fit. "5만원권", "원격", "원래" are not the currency;
    // "3만 명" counts people.
    var j = end
    if j < ns.length {
      let next = ns.character(at: j)
      if let s = Unicode.Scalar(next) {
        let ch = Character(s)
        if sawWon {
          let isHangul = next >= 0xAC00 && next <= 0xD7A3
          if isHangul && !afterWon.contains(ch) { return nil }
          if ch.isLetter && !isHangul { return nil }
        } else {
          if ch == " " { j += 1 }
          if j < ns.length, let s2 = Unicode.Scalar(ns.character(at: j)),
             counters.contains(Character(s2)) { return nil }
        }
      }
    }
    if !sawWon {
      let lead = ns.substring(with: NSRange(
        location: max(0, start - 12), length: min(12, start)
      )).lowercased()
      if notMoneyBefore.contains(where: { lead.contains($0) }) { return nil }
    }
    let range = NSRange(location: start, length: end - start)
    // "950101만 알려줬어요": a long run of digits, or one that starts with 0, with
    // nothing but 만 after it is a birth date or a phone number and "only", not
    // 9.5 billion won.
    if !sawWon,
       ns.substring(with: range).range(of: #"^(?:[0-9]{5,}|0[0-9]+)\s*만\s*$"#, options: .regularExpression) != nil {
      return nil
    }
    return MoneyMatch(
      amountKRW: Int(total.rounded()),
      text: ns.substring(with: range).trimmingCharacters(in: .whitespaces), range: range
    )
  }

  private static let englishMoney = try! NSRegularExpression(
    pattern: #"(?<![0-9.,\-~/:+])(?:(?:₩|krw)\s?([0-9]{1,15}(?:,[0-9]{3})*(?:\.[0-9]{1,2})?)(?![0-9]|[.,][0-9])\s?(million|billion|thousand|mil|k|m)?(?![a-z])|([0-9]{1,15}(?:,[0-9]{3})*(?:\.[0-9]{1,2})?)(?![0-9]|[.,][0-9])\s?(million|billion|thousand|mil|k|m)?\s?(?:won|krw)(?![a-z']))"#,
    options: [.caseInsensitive]
  )

  /// Every amount in Korean won found in `text`, in order of appearance.
  public static func money(in text: String) -> [MoneyMatch] {
    let ns = text as NSString
    var out: [MoneyMatch] = []
    var i = 0
    while i < ns.length {
      let c = ns.character(at: i)
      if isDigit(c), i == 0 || !badBefore.contains(ns.character(at: i - 1)) {
        if let m = koreanAmount(ns, at: i) {
          out.append(m)
          i = m.range.location + m.range.length
          continue
        }
        // Not money: skip the whole digit run so its tail is not tried on its own.
        while i < ns.length, isDigit(ns.character(at: i)) || ns.character(at: i) == 44 { i += 1 }
        continue
      }
      i += 1
    }
    for m in englishMoney.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
      if out.contains(where: { NSIntersectionRange($0.range, m.range).length > 0 }) { continue }
      let numRange = m.range(at: 1).location != NSNotFound ? m.range(at: 1) : m.range(at: 3)
      let unitRange = m.range(at: 1).location != NSNotFound ? m.range(at: 2) : m.range(at: 4)
      guard numRange.location != NSNotFound,
            let base = Double(ns.substring(with: numRange).replacingOccurrences(of: ",", with: ""))
      else { continue }
      var mult = 1.0
      if unitRange.location != NSNotFound {
        switch ns.substring(with: unitRange).lowercased() {
        case "million", "mil", "m": mult = 1_000_000
        case "billion": mult = 1_000_000_000
        case "thousand", "k": mult = 1_000
        default: break
        }
      }
      let v = base * mult
      guard v.isFinite, v > 0, v <= maxAmount else { continue }
      out.append(MoneyMatch(
        amountKRW: Int(v.rounded()),
        text: ns.substring(with: m.range).trimmingCharacters(in: .whitespaces), range: m.range
      ))
    }
    return out.sorted { $0.range.location < $1.range.location }
  }

  /// The one amount in `text`, if every amount mentioned is the same.
  public static func onlyAmount(in text: String) -> MoneyMatch? {
    let all = money(in: text)
    return Set(all.map(\.amountKRW)).count == 1 ? all.first : nil
  }

  // MARK: Time since the transfer

  public struct TimeMatch: Equatable, Sendable {
    public let minutes: Int
    public let text: String
  }

  private static let relativeTime = try! NSRegularExpression(
    pattern: #"(?<![0-9월.,:\-])(?:([0-9]{1,4})\s?시간\s?(?:([0-9]{1,2})\s?분\s?)?(?:쯤\s?|정도\s?)?전(?!까지)|([0-9]{1,4})\s?(분|일)\s?(?:쯤\s?|정도\s?)?전(?!까지)|([0-9]{1,4})\s?(?:hours?|hrs?)(?:\s?(?:and\s)?([0-9]{1,2})\s?(?:minutes?|mins?))?\s?ago|([0-9]{1,4})\s?(minutes?|mins?|days?)\s?ago)|(an hour ago|half an hour ago|한\s?시간\s?전(?!까지)|반\s?시간\s?전(?!까지))|(방금|조금 전|좀 전|just now|a moment ago|moments ago)"#,
    options: [.caseInsensitive]
  )

  /// Every relative time in `text`, in order.
  public static func relativeTimes(in text: String) -> [TimeMatch] {
    let ns = text as NSString
    func int(_ m: NSTextCheckingResult, _ g: Int) -> Int? {
      m.range(at: g).location == NSNotFound ? nil : Int(ns.substring(with: m.range(at: g)))
    }
    return relativeTime.matches(in: text, range: NSRange(location: 0, length: ns.length))
      .compactMap { m in
        let piece = ns.substring(with: m.range)
        var minutes: Int?
        if let h = int(m, 1) {
          minutes = h * 60 + (int(m, 2) ?? 0)
        } else if let n = int(m, 3) {
          minutes = ns.substring(with: m.range(at: 4)) == "분" ? n : n * 1_440
        } else if let h = int(m, 5) {
          minutes = h * 60 + (int(m, 6) ?? 0)
        } else if let n = int(m, 7) {
          minutes = ns.substring(with: m.range(at: 8)).lowercased().hasPrefix("d") ? n * 1_440 : n
        } else if m.range(at: 9).location != NSNotFound {
          let p = piece.lowercased()
          minutes = p.contains("half") || p.contains("반") ? 30 : 60
        } else {
          minutes = 0
        }
        return minutes.map { TimeMatch(minutes: $0, text: piece) }
      }
  }

  /// The one relative time in `text`. With two different ones ("10분 전에 전화가
  /// 왔고 방금 보냈어요") code cannot tell which is the transfer, so it gives none.
  public static func onlyTime(in text: String) -> TimeMatch? {
    let all = relativeTimes(in: text)
    return Set(all.map(\.minutes)).count == 1 ? all.first : nil
  }

  // MARK: Account and other numbers

  private static let phone = try! NSRegularExpression(
    pattern: #"(?<![0-9])(?:\+82[- ]?[0-9]{1,2}[- ]?[0-9]{3,4}[- ]?[0-9]{4}|01[016789][- ]?[0-9]{3,4}[- ]?[0-9]{4}|0(?:70|80|50[0-9])[- ]?[0-9]{3,4}[- ]?[0-9]{4}|0[2-6][0-9]?[- )]?\s?[0-9]{3,4}[- ]?[0-9]{4}|1[5-9][0-9]{2}[- ]?[0-9]{4})(?![0-9])"#
  )
  private static let residentID = try! NSRegularExpression(
    pattern: #"(?<![0-9])[0-9]{2}(?:0[1-9]|1[0-2])(?:0[1-9]|[12][0-9]|3[01])[- ]?[1-8][0-9]{6}(?![0-9])"#
  )
  private static let card = try! NSRegularExpression(
    pattern: #"(?<![0-9])[0-9]{4}[- ]?[0-9]{4}[- ]?[0-9]{4}[- ]?[0-9]{4}(?![0-9-])"#
  )
  private static let account = try! NSRegularExpression(
    pattern: #"(?<![0-9-])(?:[0-9]{2,6}(?:-[0-9]{2,7}){1,3}|[0-9]{10,14})(?![0-9-])"#
  )
  /// Any other run of six or more digits, with separators allowed inside.
  /// Whatever it is, it does not need to leave the phone.
  private static let longNumber = try! NSRegularExpression(
    pattern: #"(?<![0-9])\+?[0-9](?:[ ./_,()\-]{0,3}[0-9]){5,}(?![0-9])"#
  )
  /// Short secrets given away by the word before them ("인증번호 482913", "비밀번호 1234").
  private static let keywordSecret = try! NSRegularExpression(
    pattern: #"(?:비밀번호|비번|인증\s?번호|보안\s?코드|otp|cvc|cvv|pin|password|passcode|verification code|code)[^0-9\n]{0,8}([0-9]{3,8})(?![0-9])"#,
    options: [.caseInsensitive]
  )

  public enum NumberKind: String, Sendable { case account, phone, residentID, card, other }

  public struct NumberMatch: Equatable, Sendable {
    public let kind: NumberKind
    public let text: String
    public let range: NSRange
  }

  /// Sensitive numbers in `text`. Amounts of money are left alone. A string is
  /// classified once, most specific first.
  public static func sensitiveNumbers(in text: String) -> [NumberMatch] {
    let ns = text as NSString
    let whole = NSRange(location: 0, length: ns.length)
    var taken: [NSRange] = money(in: text).map(\.range)
    var out: [NumberMatch] = []
    func overlaps(_ r: NSRange) -> Bool {
      taken.contains { NSIntersectionRange($0, r).length > 0 }
    }
    let passes: [(NumberKind, NSRegularExpression, Int)] = [
      (.card, card, 0), (.residentID, residentID, 0), (.phone, phone, 0), (.account, account, 0),
      (.other, keywordSecret, 1), (.other, longNumber, 0),
    ]
    let moneyRanges = taken
    for (kind, regex, group) in passes {
      for m in regex.matches(in: text, range: whole) {
        var r = m.range(at: group)
        if r.location == NSNotFound { continue }
        var kind = kind
        // "110 234 567890 320만원": the run of digits reaches into the amount
        // that follows. Keep the part before the amount and hide that, instead
        // of dropping the whole run because it touches money.
        if let money = moneyRanges.filter({ NSIntersectionRange($0, r).length > 0 })
          .map(\.location).min(), money > r.location {
          var length = money - r.location
          while length > 0, !isDigit(ns.character(at: r.location + length - 1)) { length -= 1 }
          r = NSRange(location: r.location, length: length)
          if ns.substring(with: r).filter(\.isNumber).count < 6 { continue }
          kind = .other
        }
        if overlaps(r) { continue }
        let piece = ns.substring(with: r)
        if kind == .account {
          let digits = piece.filter(\.isNumber).count
          if digits < 10 || digits > 14 { continue }
        }
        taken.append(r)
        out.append(NumberMatch(kind: kind, text: piece, range: r))
      }
    }
    return out.sorted { $0.range.location < $1.range.location }
  }

  private static let accountWords = ["계좌", "통장", "account", "acct"]
  private static let ownWords = ["제 ", "내 ", "저의 ", "나의 ", "본인 ", "my ", "own "]

  /// The account number the money was sent to, when the text gives exactly one
  /// account-shaped number, the words around it say it is an account, and nothing
  /// says it is the person's own. Phone and order numbers are not accounts.
  public static func receivingAccount(in text: String, bankAliases: [String]) -> String? {
    let ns = text as NSString
    let accounts = sensitiveNumbers(in: text).filter { $0.kind == .account }
    guard Set(accounts.map { $0.text.filter(\.isNumber) }).count == 1, let a = accounts.first
    else { return nil }
    let before = ns.substring(with: NSRange(
      location: max(0, a.range.location - 24), length: min(24, a.range.location)
    )).lowercased()
    let afterStart = a.range.location + a.range.length
    let after = ns.substring(with: NSRange(
      location: afterStart, length: min(8, ns.length - afterStart)
    )).lowercased()
    let named = accountWords.contains { before.contains($0) || after.contains($0) }
      || bankAliases.contains { $0.count >= 2 && before.contains($0.lowercased()) }
    guard named else { return nil }
    // "제 계좌에서 국민은행 110-…" names the person's account and then the other
    // one, so only the words after the last "에서" / "from" / comma are checked.
    var clause = before
    for boundary in ["에서", " from ", ",", "."] {
      if let r = clause.range(of: boundary, options: .backwards) {
        clause = String(clause[r.upperBound...])
      }
    }
    if ownWords.contains(where: { (" " + clause).contains(" " + $0) }) { return nil }
    // "110-… 에서", "110-… 계좌에서", "110-… account from": the money came out
    // of this account, so it is the person's own.
    let afterLong = ns.substring(with: NSRange(
      location: afterStart, length: min(14, ns.length - afterStart)
    )).lowercased()
    if afterLong.range(of: #"^\s*(계좌|통장|account|acct)?\s*(에서|from\b)"#, options: .regularExpression) != nil {
      return nil
    }
    // "from Shinhan account 110-… to …": in English "from" stands before the
    // account it belongs to. A later "to" starts the other side.
    let beforeLong = " " + ns.substring(with: NSRange(
      location: max(0, a.range.location - 48), length: min(48, a.range.location)
    )).lowercased()
    if let f = beforeLong.range(of: " from ", options: .backwards),
       beforeLong.range(of: " to ", options: .backwards, range: f.upperBound..<beforeLong.endIndex) == nil {
      return nil
    }
    return a.text
  }

  // MARK: Text helpers

  /// Collapses whitespace and case so a quote can be compared with the source.
  public static func normalize(_ s: String) -> String {
    s.lowercased()
      .components(separatedBy: .whitespacesAndNewlines)
      .filter { !$0.isEmpty }
      .joined(separator: " ")
  }

  /// True when `quote` appears in `text`, ignoring case and spacing.
  public static func contains(_ text: String, quote: String) -> Bool {
    let q = normalize(quote)
    guard q.count >= 2 else { return false }
    if normalize(text).contains(q) { return true }
    // Tolerate differences in spacing only ("320만원" vs "320만 원").
    let squeezedText = normalize(text).replacingOccurrences(of: " ", with: "")
    let squeezedQuote = q.replacingOccurrences(of: " ", with: "")
    return squeezedQuote.count >= 2 && squeezedText.contains(squeezedQuote)
  }
}
