import Foundation

/// What to say on the phone. Built from a fixed template and the checked
/// record, so every number in it is one the person has seen and confirmed.
public struct CallScript: Equatable, Sendable {
  /// Korean, to read aloud or show to bank staff.
  public let korean: String
  /// The same content in English, for a person who does not read Korean.
  public let english: String
  /// Facts the script could not include because the record lacks them.
  public let gaps: [String]

  /// - Parameter minutesSinceRead: time that has passed since the record was
  ///   made, so the script does not keep saying "10 minutes ago" a day later.
  public static func freezeRequest(
    record: IncidentRecord, banks: BankDirectory, minutesSinceRead: Int = 0
  ) -> CallScript {
    var gaps: [String] = []
    let sender = banks.bank(id: record.senderBankID.value)
    let receiver = banks.bank(id: record.receiverBankID.value)

    let whenKo: String
    let whenEn: String
    if let m = record.minutesSinceTransfer.value {
      (whenKo, whenEn) = Format.elapsed(minutes: m + max(0, minutesSinceRead))
    } else {
      (whenKo, whenEn) = ("조금 전에", "A short while ago")
    }

    let amountKo: String
    let amountEn: String
    if let amount = record.amountKRW.value {
      amountKo = Format.wonKorean(amount)
      amountEn = Format.wonDigits(amount) + " won"
    } else {
      gaps.append("amount")
      amountKo = "(금액)"
      amountEn = "(amount)"
    }

    let fromKo = sender.map { "\($0.nameKo) 제 계좌에서 " } ?? "제 계좌에서 "
    let fromEn = sender.map { "my \($0.nameEn) account" } ?? "my account"
    if sender == nil { gaps.append("senderBank") }

    let toKo: String
    let toEn: String
    switch (receiver, record.receiverAccount.value) {
    case let (bank?, account?):
      toKo = "\(bank.nameKo) \(account) 계좌로"
      toEn = "\(bank.nameEn) account \(account)"
    case let (bank?, nil):
      gaps.append("receiverAccount")
      toKo = "\(bank.nameKo) 계좌로"
      toEn = "a \(bank.nameEn) account"
    case let (nil, account?):
      gaps.append("receiverBank")
      toKo = "\(account) 계좌로"
      toEn = "account \(account)"
    default:
      gaps.append("receiverBank")
      gaps.append("receiverAccount")
      toKo = "상대 계좌로"
      toEn = "the other party's account"
    }

    // For a fake investment the law's coverage is not settled in one official
    // sentence, so the script asks rather than asserts.
    let investment = record.kind.value == .investment
    let openKo = investment ? "투자 사기 피해 신고입니다." : "전기통신금융사기 피해 신고입니다."
    let openEn = investment
      ? "I am reporting an investment fraud."
      : "I am reporting telecommunications financial fraud."
    let askKo = investment
      ? "그 계좌를 지급정지할 수 있는지 확인해 주시고, 가능하면 정지해 주십시오."
      : "그 계좌의 지급정지를 요청합니다."
    let askEn = investment
      ? "Please check whether that account can be frozen and, if so, freeze it."
      : "I am asking for a payment freeze on that account."
    let korean = "\(openKo) \(whenKo) \(fromKo)\(toKo) \(amountKo)을 보냈습니다. \(askKo)"
    let english = "\(openEn) \(whenEn) I sent \(amountEn) from \(fromEn) to \(toEn). \(askEn)"
    return CallScript(korean: korean, english: english, gaps: gaps)
  }
}

public enum Format {
  /// 3200000 → "3,200,000"
  public static func wonDigits(_ amount: Int) -> String {
    let digits = Array(String(abs(amount)))
    var out = ""
    for (i, d) in digits.enumerated() {
      if i > 0 && (digits.count - i) % 3 == 0 { out.append(",") }
      out.append(d)
    }
    return amount < 0 ? "-" + out : out
  }

  /// 3200000 → "320만 원", 120000000 → "1억 2,000만 원", 3500 → "3,500원"
  public static func wonKorean(_ amount: Int) -> String {
    guard amount >= 10_000 else { return wonDigits(amount) + "원" }
    let eok = amount / 100_000_000
    let man = (amount % 100_000_000) / 10_000
    let rest = amount % 10_000
    var parts: [String] = []
    if eok > 0 { parts.append("\(wonDigits(eok))억") }
    if man > 0 { parts.append("\(wonDigits(man))만") }
    if rest > 0 { parts.append(wonDigits(rest)) }
    return parts.joined(separator: " ") + " 원"
  }

  public static func elapsed(minutes: Int) -> (ko: String, en: String) {
    switch minutes {
    case ..<3: return ("방금", "Just now")
    case ..<60: return ("약 \(minutes)분 전에", "About \(minutes) minutes ago")
    case ..<(60 * 24):
      let h = minutes / 60
      return ("약 \(h)시간 전에", h == 1 ? "About an hour ago" : "About \(h) hours ago")
    default:
      let d = minutes / (60 * 24)
      return ("약 \(d)일 전에", d == 1 ? "About a day ago" : "About \(d) days ago")
    }
  }
}
