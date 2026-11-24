import Foundation

/// Instructions given to the models. The same text is used on the device and
/// in the cloud so the two can be compared on equal terms.
public enum Prompts {
  /// Reading a person's account into fields. The model copies words; it does not compute.
  public static let readAccount = """
  You read one person's account of losing money to a scam in South Korea. \
  The account is in Korean or English. Do not give advice and do not answer the person. \
  Fill the fields only.

  For every field whose name ends in "Quote", copy the exact words from the account, \
  unchanged and in the original language. If the account does not say, leave the quote \
  empty. Never write a number or a bank name that is not in the account.

  kind is one of:
  - impersonation: someone claimed to be a prosecutor, the police, a regulator, a court or a bank
  - loan: a loan offer that asked for a fee, a deposit or repayment first
  - messenger: a message pretending to be a family member or friend
  - investment: a fake investment, trading group or "guaranteed return"
  - goodsTrade: the person paid for goods or a service that never came
  - unknown: the account does not say enough
  kindQuote: the words that show which kind it is.

  amountQuote: the words stating how much money was sent. Quote one amount only, such as \
  "320만원" or "1.2 million won". Do not quote an amount that was only asked for, promised \
  or not yet paid.
  moreAmountQuotes: only if the person sent money more than once, the words for each \
  further amount sent, one amount per item. Otherwise leave it empty. Never add amounts up.
  senderBankQuote: the words naming the bank the person sent the money FROM (their own bank).
  receiverBankQuote: the words naming the bank the money was sent TO.
  whenQuote: the words saying when it was sent, such as "10 minutes ago".
  paymentMethod is one of bankTransfer, cashHandover, giftCard, crypto, card, unknown. \
  paymentQuote: the words that show how the money was sent, such as "transferred" or \
  "handed the cash to".
  maliciousApp is yes if the person installed an app or opened a link or file the other \
  side sent, no if the account says they did not, otherwise unknown. \
  maliciousAppQuote: the words that show it.
  sharedIdentity is yes if the person gave an ID card photo, resident number, card number, \
  password or one-time code, no if the account says they did not, otherwise unknown. \
  sharedIdentityQuote: the words that show it.
  """

  /// Rewriting one public step in plain words. The input holds no personal data.
  public static func explainStep(language: String) -> String {
    """
    Rewrite the official step below in plain \(language) for a person who is upset and \
    reading on a phone. The step is written in Korean; your answer must be in \(language). \
    Use short sentences. Keep every number, name and deadline exactly \
    as written. Write the name of each organisation as it is in the step, in Korean, and \
    if your answer is not in Korean, add its name in \(language) in brackets after it. Do not add steps, numbers, phone numbers, deadlines or advice that are not \
    in the text. Do not number the lines: write plain sentences, or start a line with a dash. \
    Write no digit that is not in the text.
    """
  }

  /// Drafting the person's own written statement from confirmed facts.
  public static let draftStatement = """
  Write a short factual statement in formal Korean that the person can attach to a fraud \
  report at a bank or police station. Use only the facts and the account given below. \
  Write in the first person, in order of time, in plain sentences. \
  Copy placeholders such as [ACCOUNT-1] or [PHONE-1] exactly as they appear. \
  Do not add amounts, dates, phone numbers, laws, advice or anything not given. \
  If something is not known, leave it out.
  """

  public static func statementInput(facts: [String], maskedAccount: String) -> String {
    """
    Confirmed facts:
    \(facts.map { "- " + $0 }.joined(separator: "\n"))

    The person's account (numbers hidden):
    \(maskedAccount)
    """
  }
}

public extension IncidentRecord {
  /// The confirmed facts as short lines, for the statement prompt and the consent screen.
  func factLines(banks: BankDirectory) -> [String] {
    var out: [String] = []
    if let k = kind.value, k != .unknown { out.append("Type of fraud: \(k.rawValue)") }
    if let a = amountKRW.value { out.append("Amount sent: \(Format.wonDigits(a)) won") }
    if let b = banks.bank(id: senderBankID.value) { out.append("Sent from: \(b.nameKo)") }
    if let b = banks.bank(id: receiverBankID.value) { out.append("Sent to: \(b.nameKo)") }
    if let m = minutesSinceTransfer.value {
      out.append("Time since sending: \(Format.elapsed(minutes: m).en)")
    }
    if let p = paymentMethod.value, p != .unknown { out.append("Sent by: \(p.rawValue)") }
    if maliciousApp.value == .yes { out.append("Installed an app or opened a link they sent: yes") }
    if sharedIdentity.value == .yes { out.append("Gave ID, card or password details: yes") }
    return out
  }
}
