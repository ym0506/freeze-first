import Foundation

/// Replaces account, phone, card and resident numbers with placeholders before
/// any text is offered to the cloud, and puts the real values back afterwards
/// on the device. The cloud model never sees the numbers.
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

  public static func mask(_ text: String) -> MaskResult {
    let matches = Parsers.sensitiveNumbers(in: text)
    var table: [String: String] = [:]
    var seen: [String: String] = [:]
    var counts: [Parsers.NumberKind: Int] = [:]
    var out = text as NSString
    // Number placeholders in reading order, then replace from the end so ranges stay valid.
    var planned: [(NSRange, String)] = []
    for m in matches {
      let key = m.kind.rawValue + ":" + m.text.filter(\.isNumber)
      let placeholder: String
      if let existing = seen[key] {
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

  /// True when nothing that looks like a sensitive number is left.
  public static func isClean(_ text: String) -> Bool {
    Parsers.sensitiveNumbers(in: text).isEmpty
  }
}
