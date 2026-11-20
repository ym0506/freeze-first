import Foundation

/// Replaces account, phone, card, resident and other long numbers with
/// placeholders before any text is offered to the cloud, and puts the real
/// values back afterwards on the device. Amounts of money are left in, because
/// the model has to read them.
public struct MaskResult: Equatable, Sendable {
  public let masked: String
  /// placeholder → original text
  public let table: [String: String]
  /// What was hidden, for the consent screen ("2 account numbers, 1 phone number").
  public let counts: [Parsers.NumberKind: Int]

  public var isEmpty: Bool { table.isEmpty }
}

public enum Masker {
  private static func label(_ kind: Parsers.NumberKind) -> String {
    switch kind {
    case .account: return "ACCOUNT"
    case .phone: return "PHONE"
    case .residentID: return "ID-NUMBER"
    case .card: return "CARD"
    case .other: return "NUMBER"
    }
  }

  /// Full-width digits, odd dashes and non-breaking spaces would slip past the
  /// patterns, so the text is brought to one form first.
  public static func canonical(_ text: String) -> String {
    var t = text.precomposedStringWithCompatibilityMapping
    for dash in ["\u{2010}", "\u{2011}", "\u{2012}", "\u{2013}", "\u{2014}", "\u{2212}"] {
      t = t.replacingOccurrences(of: dash, with: "-")
    }
    return t.replacingOccurrences(of: "\u{00A0}", with: " ")
  }

  public static func mask(_ text: String) -> MaskResult {
    let source = canonical(text)
    let matches = Parsers.sensitiveNumbers(in: source)
    var table: [String: String] = [:]
    var seen: [String: String] = [:]
    var counts: [Parsers.NumberKind: Int] = [:]
    var out = source as NSString
    var planned: [(NSRange, String)] = []
    for m in matches {
      let key = m.kind.rawValue + ":" + m.text.filter(\.isNumber)
      let placeholder: String
      if let existing = seen[key], table[existing] == m.text {
        placeholder = existing
      } else {
        counts[m.kind, default: 0] += 1
        placeholder = "[\(label(m.kind))-\(counts[m.kind]!)]"
        seen[key] = placeholder
        table[placeholder] = m.text
      }
      planned.append((m.range, placeholder))
    }
    for (range, placeholder) in planned.reversed() {
      out = out.replacingCharacters(in: range, with: placeholder) as NSString
    }
    return MaskResult(masked: out as String, table: table, counts: counts)
  }

  /// Puts the real values back into text that came from the cloud.
  public static func restore(_ text: String, using table: [String: String]) -> String {
    var out = text
    for (placeholder, original) in table {
      out = out.replacingOccurrences(of: placeholder, with: original)
    }
    return out
  }

  private static let placeholder = try! NSRegularExpression(pattern: #"\[[A-Z-]+-[0-9]+\]"#)
  private static let separators = try! NSRegularExpression(pattern: #"(?<=[0-9])[ ./_,()\-]{1,3}(?=[0-9])"#)
  private static let sixDigits = try! NSRegularExpression(pattern: #"[0-9]{6,}"#)

  /// A separate check from the one that does the masking: after taking out
  /// placeholders and amounts of money, no run of six or more digits may remain,
  /// however it is punctuated. Used as the last gate before a cloud request.
  public static func isClean(_ text: String) -> Bool {
    var t = canonical(text) as NSString
    for m in Parsers.money(in: t as String).reversed() {
      t = t.replacingCharacters(in: m.range, with: " ") as NSString
    }
    var s = t as String
    for regex in [placeholder, separators] {
      s = regex.stringByReplacingMatches(
        in: s, range: NSRange(location: 0, length: (s as NSString).length),
        withTemplate: regex === placeholder ? " " : ""
      )
    }
    return sixDigits.firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length))
      == nil
  }
}
