import Foundation

/// Reads amounts, times and account numbers out of free text with plain code.
/// The model is never asked for a number; it is asked which words hold it.
public enum Parsers {
  // MARK: Money

  public struct MoneyMatch: Equatable, Sendable {
    public let amountKRW: Int
    public let text: String
  }

  private static let koreanUnits: [(String, Double)] = [
    ("억", 100_000_000), ("천만", 10_000_000), ("백만", 1_000_000),
    ("십만", 100_000), ("만", 10_000), ("천", 1_000),
  ]

  private static let koreanMoney = try! NSRegularExpression(
    pattern: #"(?:[0-9][0-9,]*(?:\.[0-9]+)?\s*(?:억|천만|백만|십만|만|천)\s*)+(?:[0-9][0-9,]*\s*)?(?:원)?|[0-9][0-9,]{2,}\s*원"#
  )

  private static let englishMoney = try! NSRegularExpression(
    pattern: #"(?:(?:₩|krw)\s*([0-9][0-9,]*(?:\.[0-9]+)?)\s*(million|billion|thousand|mil|k|m)?\b)|(?:([0-9][0-9,]*(?:\.[0-9]+)?)\s*(million|billion|thousand|mil|k|m)?\s*(?:won|krw)\b)"#,
    options: [.caseInsensitive]
  )

  private static let numberUnit = try! NSRegularExpression(
    pattern: #"([0-9][0-9,]*(?:\.[0-9]+)?)\s*(억|천만|백만|십만|만|천)?"#
  )

  /// Every amount in Korean won found in `text`, in order of appearance.
  public static func money(in text: String) -> [MoneyMatch] {
    var out: [(Int, MoneyMatch)] = []
    let ns = text as NSString
    let whole = NSRange(location: 0, length: ns.length)

    for m in koreanMoney.matches(in: text, range: whole) {
      let piece = ns.substring(with: m.range)
      if let v = evaluateKorean(piece), v > 0 {
        out.append((m.range.location, MoneyMatch(
          amountKRW: v, text: piece.trimmingCharacters(in: .whitespaces)
        )))
      }
    }
    for m in englishMoney.matches(in: text, range: whole) {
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
      let v = Int((base * mult).rounded())
      if v > 0 {
        out.append((m.range.location, MoneyMatch(
          amountKRW: v, text: ns.substring(with: m.range).trimmingCharacters(in: .whitespaces)
        )))
      }
    }
    return out.sorted { $0.0 < $1.0 }.map(\.1)
  }

  private static func evaluateKorean(_ piece: String) -> Int? {
    let ns = piece as NSString
    var total = 0.0
    var sawUnit = false
    var sawNumber = false
    for m in numberUnit.matches(in: piece, range: NSRange(location: 0, length: ns.length)) {
      let raw = ns.substring(with: m.range(at: 1)).replacingOccurrences(of: ",", with: "")
      guard let n = Double(raw) else { continue }
      sawNumber = true
      if m.range(at: 2).location != NSNotFound {
        let unit = ns.substring(with: m.range(at: 2))
        if let mult = koreanUnits.first(where: { $0.0 == unit })?.1 {
          total += n * mult
          sawUnit = true
        }
      } else {
        total += n
      }
    }
    guard sawNumber else { return nil }
    // A bare number counts as money only when it is followed by 원.
    if !sawUnit && !piece.contains("원") { return nil }
    return Int(total.rounded())
  }

  // MARK: Time since the transfer

  private static let relativeTime = try! NSRegularExpression(
    pattern: #"(?:([0-9]+)\s*(분|시간|일)\s*(?:전|쯤 전|정도 전))|(?:([0-9]+)\s*(minutes?|mins?|hours?|hrs?|days?)\s*ago)|(an hour ago|half an hour ago|한\s*시간\s*전|반\s*시간\s*전|삼십\s*분\s*전)|(방금|조금 전|좀 전|just now|a moment ago|moments ago)"#,
    options: [.caseInsensitive]
  )

  /// Minutes since the transfer, when the text states it in relative terms.
  public static func minutesAgo(in text: String) -> (minutes: Int, text: String)? {
    let ns = text as NSString
    guard let m = relativeTime.firstMatch(in: text, range: NSRange(location: 0, length: ns.length))
    else { return nil }
    let piece = ns.substring(with: m.range)
    func scaled(_ n: Int, _ unit: String) -> Int {
      let u = unit.lowercased()
      if u.hasPrefix("분") || u.hasPrefix("min") { return n }
      if u.hasPrefix("시간") || u.hasPrefix("h") { return n * 60 }
      return n * 60 * 24
    }
    if m.range(at: 1).location != NSNotFound, let n = Int(ns.substring(with: m.range(at: 1))) {
      return (scaled(n, ns.substring(with: m.range(at: 2))), piece)
    }
    if m.range(at: 3).location != NSNotFound, let n = Int(ns.substring(with: m.range(at: 3))) {
      return (scaled(n, ns.substring(with: m.range(at: 4))), piece)
    }
    if m.range(at: 5).location != NSNotFound {
      let p = piece.lowercased()
      if p.contains("half") || p.contains("반") || p.contains("삼십") { return (30, piece) }
      return (60, piece)
    }
    return (0, piece)
  }

  // MARK: Account and other numbers

  private static let phone = try! NSRegularExpression(
    pattern: #"(?<![0-9])(?:01[016789][- ]?[0-9]{3,4}[- ]?[0-9]{4}|0[2-6][0-9]?[- ]?[0-9]{3,4}[- ]?[0-9]{4}|1[5-9][0-9]{2}[- ]?[0-9]{4})(?![0-9])"#
  )
  private static let residentID = try! NSRegularExpression(
    pattern: #"(?<![0-9])[0-9]{6}[- ]?[1-8][0-9]{6}(?![0-9])"#
  )
  private static let card = try! NSRegularExpression(
    pattern: #"(?<![0-9])[0-9]{4}[- ]?[0-9]{4}[- ]?[0-9]{4}[- ]?[0-9]{4}(?![0-9])"#
  )
  /// Any other long run of digits (spaces, dots or hyphens allowed inside).
  /// Whatever it is, it does not need to leave the phone.
  private static let longNumber = try! NSRegularExpression(
    pattern: #"(?<![0-9])\+?[0-9](?:[ .\-]?[0-9]){8,}(?![0-9])"#
  )
  private static let account = try! NSRegularExpression(
    pattern: #"(?<![0-9-])(?:[0-9]{2,6}(?:-[0-9]{2,7}){1,3}|[0-9]{10,14})(?![0-9-])"#
  )

  public enum NumberKind: String, Sendable { case account, phone, residentID, card, other }

  public struct NumberMatch: Equatable, Sendable {
    public let kind: NumberKind
    public let text: String
    public let range: NSRange
  }

  /// Sensitive numbers in `text`. A string is classified once, in the order
  /// card, resident ID, phone, account, so a phone number is never called an account.
  public static func sensitiveNumbers(in text: String) -> [NumberMatch] {
    let ns = text as NSString
    let whole = NSRange(location: 0, length: ns.length)
    var taken: [NSRange] = []
    var out: [NumberMatch] = []
    func overlaps(_ r: NSRange) -> Bool {
      taken.contains { NSIntersectionRange($0, r).length > 0 }
    }
    let passes: [(NumberKind, NSRegularExpression)] = [
      (.card, card), (.residentID, residentID), (.phone, phone), (.account, account),
      (.other, longNumber),
    ]
    for (kind, regex) in passes {
      for m in regex.matches(in: text, range: whole) where !overlaps(m.range) {
        let piece = ns.substring(with: m.range)
        if kind == .account {
          let digits = piece.filter(\.isNumber).count
          if digits < 10 || digits > 14 { continue }
        }
        taken.append(m.range)
        out.append(NumberMatch(kind: kind, text: piece, range: m.range))
      }
    }
    return out.sorted { $0.range.location < $1.range.location }
  }

  public static func accountNumbers(in text: String) -> [String] {
    sensitiveNumbers(in: text).filter { $0.kind == .account }.map(\.text)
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
