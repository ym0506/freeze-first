import Foundation

/// One bank and the number to call to report fraud.
/// Phone numbers come only from this table, never from a model.
public struct Bank: Codable, Equatable, Sendable, Identifiable {
  public let id: String
  public let nameKo: String
  public let nameEn: String
  /// Words people use for this bank ("국민", "KB", "kookmin").
  public let aliases: [String]
  /// Fraud or lost-card report line, as printed on the bank's own site.
  public let hotline: String?
  /// Where the number was read from.
  public let hotlineSource: String?
  /// The day somebody last checked the number against that page (ISO date).
  public let verifiedOn: String?
  public let open24h: Bool?

  public init(
    id: String, nameKo: String, nameEn: String, aliases: [String],
    hotline: String? = nil, hotlineSource: String? = nil,
    verifiedOn: String? = nil, open24h: Bool? = nil
  ) {
    self.id = id
    self.nameKo = nameKo
    self.nameEn = nameEn
    self.aliases = aliases
    self.hotline = hotline
    self.hotlineSource = hotlineSource
    self.verifiedOn = verifiedOn
    self.open24h = open24h
  }

  /// A number is shown only when it has a source and a check date.
  public var verifiedHotline: String? {
    guard let hotline, !hotline.isEmpty, hotlineSource?.isEmpty == false,
          verifiedOn?.isEmpty == false else { return nil }
    return hotline
  }
}

public struct BankDirectory: Codable, Equatable, Sendable {
  public let version: String
  public let banks: [Bank]

  public init(version: String, banks: [Bank]) {
    self.version = version
    self.banks = banks
  }

  public static func load(from data: Data) throws -> BankDirectory {
    try JSONDecoder().decode(BankDirectory.self, from: data)
  }

  public func bank(id: String?) -> Bank? {
    guard let id else { return nil }
    return banks.first { $0.id == id }
  }

  public struct Mention: Equatable, Sendable {
    public let bankID: String
    public let alias: String
    public let location: Int
  }

  /// Every bank named in `text`, earliest first. Longer aliases win so that
  /// "카카오뱅크" is not also read as some shorter alias inside it.
  public func mentions(in text: String) -> [Mention] {
    let haystack = text.lowercased() as NSString
    var found: [Mention] = []
    var taken: [NSRange] = []
    let pairs = banks
      .flatMap { b in b.aliases.map { (b.id, $0.lowercased()) } }
      .sorted { $0.1.count > $1.1.count }
    for (id, alias) in pairs where alias.count >= 2 {
      var search = NSRange(location: 0, length: haystack.length)
      while search.length > 0 {
        let r = haystack.range(of: alias, options: [], range: search)
        if r.location == NSNotFound { break }
        let isASCII = alias.unicodeScalars.allSatisfy(\.isASCII)
        let clean = (!isASCII || Self.isWordBounded(haystack, r))
          && Self.fitsContext(haystack, r, alias: alias)
        if clean && !taken.contains(where: { NSIntersectionRange($0, r).length > 0 }) {
          taken.append(r)
          found.append(Mention(bankID: id, alias: alias, location: r.location))
        }
        let next = r.location + r.length
        search = NSRange(location: next, length: haystack.length - next)
      }
    }
    return found.sorted { $0.location < $1.location }
  }

  /// Short names that are also ordinary words: "하나" is "one", "국민" is "citizens",
  /// "신한" sits inside "자신한테". They count only next to a bank-like word.
  static let ambiguous: Set<String> = ["하나", "국민", "신한", "우체국", "hana", "post office", "kb", "nh", "ibk"]
  /// What must not follow any alias: these name a different company or thing.
  private static let wrongFollowers = [
    "카드", "증권", "투자", "보험", "연금", "건강", "택배", "캐피탈", "생명", "저축", "페이",
    " card", " securities", " insurance",
  ]
  private static let bankFollowers = [
    "은행", "뱅크", "계좌", "통장", "으로", "로 ", "에서", "에 ", "쪽", " bank", " account",
  ]

  private static func fitsContext(_ s: NSString, _ r: NSRange, alias: String) -> Bool {
    let afterStart = r.location + r.length
    let after = s.substring(with: NSRange(
      location: afterStart, length: min(10, s.length - afterStart)
    ))
    if wrongFollowers.contains(where: { after.hasPrefix($0) }) { return false }
    guard ambiguous.contains(alias) else { return true }
    // An ambiguous Hangul name must not be the tail of a longer word ("자신한테").
    if r.location > 0, !alias.unicodeScalars.allSatisfy(\.isASCII) {
      let prev = s.character(at: r.location - 1)
      if prev >= 0xAC00 && prev <= 0xD7A3 { return false }
    }
    let trimmed = after.hasPrefix(" ") ? String(after.dropFirst()) : after
    return bankFollowers.contains { after.hasPrefix($0) || trimmed.hasPrefix($0.trimmingCharacters(in: .whitespaces)) }
  }

  /// Latin aliases such as "nh" or "sc" must stand alone, not sit inside a word.
  private static func isWordBounded(_ s: NSString, _ r: NSRange) -> Bool {
    func isLetter(_ i: Int) -> Bool {
      guard i >= 0, i < s.length, let u = Unicode.Scalar(s.character(at: i)) else { return false }
      return u.isASCII && CharacterSet.alphanumerics.contains(u)
    }
    return !isLetter(r.location - 1) && !isLetter(r.location + r.length)
  }

  public var allAliases: [String] { banks.flatMap(\.aliases) }

  /// The single bank named in `quote`, if there is exactly one.
  public func onlyBank(in quote: String) -> String? {
    let ids = Set(mentions(in: quote).map(\.bankID))
    return ids.count == 1 ? ids.first : nil
  }
}
