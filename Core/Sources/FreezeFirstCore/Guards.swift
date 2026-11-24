import Foundation

/// Checks on text a model wrote, before the app shows it.
public enum Guards {
  private static let digitRun = try! NSRegularExpression(pattern: #"[0-9][0-9,.\-]*[0-9]|[0-9]"#)

  /// Digit sequences in `text`, with separators removed ("3,200,000" → "3200000").
  public static func numbers(in text: String) -> Set<String> {
    let ns = text as NSString
    var out = Set<String>()
    for m in digitRun.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
      let digits = ns.substring(with: m.range).filter(\.isNumber)
      if !digits.isEmpty { out.insert(digits) }
    }
    return out
  }

  /// Numbers that appear in `output` but nowhere in `source`.
  /// A rewrite or a drafted statement must not introduce any: no new amounts,
  /// dates, deadlines or phone numbers.
  public static func inventedNumbers(in output: String, source: String) -> [String] {
    let allowed = numbers(in: source)
    return numbers(in: output).filter { !allowed.contains($0) }.sorted()
  }

  /// Public bodies a rewrite might name: how the official text names each, and
  /// how a rewrite might (in English or Korean). Kept to the bodies the steps
  /// mention and the ones a model confuses them with.
  static let bodies: [(source: [String], output: [String])] = [
    (["금융감독원", "금감원"],
     ["financial supervisory service", "\\bfss\\b", "금융감독원", "금감원"]),
    (["금융위원회", "금융위"],
     ["financial services commission", "financial supervisory commission", "\\bfsc\\b", "금융위원회", "금융위"]),
    (["경찰"], ["police", "경찰"]),
    (["검찰", "검사"], ["prosecut", "검찰"]),
    (["한국인터넷진흥원", "KISA"], ["korea internet", "\\bkisa\\b", "한국인터넷진흥원"]),
  ]

  /// Names of public bodies that `output` gives and `source` does not. A rewrite
  /// that sends a person to the wrong body is worse than no rewrite. Checks
  /// these listed names only; any other name is not checked.
  public static func inventedBodies(in output: String, source: String) -> [String] {
    var out: [String] = []
    for body in bodies where !body.source.contains(where: { source.contains($0) }) {
      for pattern in body.output {
        if let r = output.range(of: pattern, options: [.regularExpression, .caseInsensitive]) {
          out.append(String(output[r]))
          break
        }
      }
    }
    return out
  }

  /// Turns "1. …", "2) …" at the start of a line into a dash. List numbering is
  /// layout, not content, and would otherwise count as numbers the model added.
  /// Only a marker at the start of a line is touched; a number inside a sentence stays.
  public static func withoutListNumbers(_ text: String) -> String {
    text.components(separatedBy: "\n").map { line -> String in
      guard let r = line.range(of: #"^\s*\d{1,2}[.)]\s+"#, options: .regularExpression) else {
        return line
      }
      return "- " + line[r.upperBound...]
    }.joined(separator: "\n")
  }

  /// Placeholders such as "[ACCOUNT-1]" that the model dropped or altered.
  public static func missingPlaceholders(in output: String, expected: [String]) -> [String] {
    expected.filter { !output.contains($0) }.sorted()
  }

  /// A rough upper bound on tokens, to keep on-device requests under the limit.
  /// Hangul and other non-ASCII characters are counted as one token each.
  public static func roughTokens(_ text: String) -> Int {
    var ascii = 0
    var other = 0
    for u in text.unicodeScalars {
      if u.isASCII { ascii += 1 } else { other += 1 }
    }
    return other + (ascii + 2) / 3
  }
}

/// One line in the "what left this device" list.
public struct LedgerEntry: Codable, Equatable, Sendable, Identifiable {
  public enum Purpose: String, Codable, Sendable {
    case readAccount, explainStep, draftStatement
    /// A one-word test of the on-device model with a fixed prompt.
    case deviceCheck
  }

  public let id: UUID
  public let date: Date
  public let purpose: Purpose
  public var engine: Engine
  /// True when the request contained nothing the person wrote.
  public let publicTextOnly: Bool
  /// Characters sent off the device (0 for on-device work).
  public var charactersSent: Int
  /// What was hidden before sending, e.g. ["account": 1].
  public let masked: [String: Int]
  public var note: String
  /// True when the request was sent but no usable answer came back.
  /// The text still left the phone, so the entry stays.
  public var failed: Bool

  public init(
    id: UUID = UUID(), date: Date, purpose: Purpose, engine: Engine,
    publicTextOnly: Bool, charactersSent: Int, masked: [String: Int] = [:], note: String = "",
    failed: Bool = false
  ) {
    self.failed = failed
    self.id = id
    self.date = date
    self.purpose = purpose
    self.engine = engine
    self.publicTextOnly = publicTextOnly
    self.charactersSent = charactersSent
    self.masked = masked
    self.note = note
  }
}
