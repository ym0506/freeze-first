import FreezeFirstCore
import SwiftUI

/// Shows what was read, where each value came from, and lets the person correct it
/// before any step is shown.
struct ReviewView: View {
  @EnvironmentObject var model: AppModel

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        HStack {
          EngineBadge(engine: model.readEngine)
          Spacer()
          if model.readEngine == .onDevice {
            Text(model.s("This reading was done on the phone.", "이 읽기는 폰 안에서 했습니다."))
              .font(.footnote)
              .foregroundStyle(Theme.soft)
          }
        }

        if model.isReading {
          Card {
            HStack(spacing: 10) {
              ProgressView()
              Text(model.s("Waiting for the model. The values below may change.",
                           "모델의 답을 기다리는 중입니다. 아래 값이 바뀔 수 있습니다."))
                .font(.subheadline)
            }
          }
        } else if model.readEngine == .none || model.readNotice != nil {
          Card {
            Text(model.readNotice ?? model.noModelNotice)
              .font(.subheadline).foregroundStyle(Theme.ink)
            if model.ai.cloudConfigured {
              Button(model.s("See what a cloud read would send", "클라우드로 보낼 내용 미리 보기")) {
                model.prepareCloudRead()
              }
              .buttonStyle(QuietButtonStyle())
              .accessibilityIdentifier("cloudReadButton")
            }
          }
        }

        if !shownText.isEmpty {
          Card {
            SectionTitle(text: model.s("Your words", "내가 쓴 글"))
            Text(highlightedAccount)
              .font(.subheadline)
              .foregroundStyle(Theme.ink)
              .accessibilityIdentifier("highlightedAccount")
            Text(model.s(
              "Highlighted: the words each value below was read from. A value with no words behind it is left empty.",
              "색칠한 부분이 아래 각 값의 근거가 된 말입니다. 근거가 없는 값은 비워 둡니다."
            ))
            .font(.caption)
            .foregroundStyle(Theme.soft)
          }
        }

        Text(model.s("Check these before we show your steps",
                     "순서를 보여 드리기 전에 확인해 주세요"))
          .font(.title3.weight(.bold))
          .foregroundStyle(Theme.ink)

        Card {
          kindRow
          Divider()
          paymentRow
          Divider()
          amountRow
          Divider()
          bankRow(
            title: model.s("Your bank (sent from)", "내 은행(보낸 곳)"),
            field: \.senderBankID
          )
          Divider()
          bankRow(
            title: model.s("Bank the money went to", "돈을 받은 은행"),
            field: \.receiverBankID
          )
          unplacedBanksNote
          Divider()
          accountRow
          Divider()
          minutesRow
        }

        Card {
          triRow(
            title: model.s("Did you install an app or open a link they sent?",
                           "상대가 보낸 앱을 깔거나 링크를 열었나요?"),
            field: \.maliciousApp
          )
          Divider()
          triRow(
            title: model.s("Did you give ID, card, password or code details?",
                           "신분증·카드·비밀번호·인증번호를 알려 줬나요?"),
            field: \.sharedIdentity
          )
        }

        Button(model.s("Show my steps", "내 순서 보기")) { model.makePlan() }
          .buttonStyle(PrimaryButtonStyle())
          .accessibilityIdentifier("showStepsButton")
      }
      .padding(16)
    }
    .screenBackground()
    .navigationTitle(model.s("What we read", "읽은 내용"))
    .navigationBarTitleDisplayMode(.inline)
    .scrollDismissesKeyboard(.interactively)
  }

  // MARK: Rows

  private func originNote<V>(_ field: Checked<V>) -> some View {
    let (text, color): (String, Color) = {
      switch field.origin {
      case .quoted where (field.quote ?? "").contains(" + "):
        // Several amounts added up by code: the total itself is not in the text.
        return (model.s("Added up from your words: ", "내 글의 금액을 더함: ") + "“\(field.quote ?? "")”"
          + model.s(". Check the total.", ". 합계를 확인해 주세요."), Theme.device)
      case .quoted:
        return (model.s("From your words: ", "내 글에서: ") + "“\(field.quote ?? "")”", Theme.device)
      case .codeFound:
        return (model.s("Found by pattern: ", "패턴으로 찾음: ") + "“\(field.quote ?? "")”", Theme.soft)
      case .typed:
        return (model.s("You entered this", "직접 입력함"), Theme.soft)
      case .missing:
        return (model.s("Not found in your text. Please fill in if you know.",
                        "글에서 찾지 못했습니다. 알면 채워 주세요."), Theme.urgent)
      }
    }()
    return Text(text).font(.footnote).foregroundStyle(color)
  }

  private var kindRow: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(model.s("What kind of fraud", "사기 유형")).font(.subheadline.weight(.semibold))
      Picker("", selection: Binding(
        get: { model.record.kind.value ?? .unknown },
        set: { model.record.kind = Checked(value: $0, origin: .typed) }
      )) {
        ForEach(ScamKind.allCases, id: \.self) { Text(kindName($0)).tag($0) }
      }
      .pickerStyle(.menu)
      .labelsHidden()
      .tint(Theme.ink)
      .padding(.leading, -12)
      .accessibilityIdentifier("kindPicker")
      originNote(model.record.kind)
      Text(model.s(
        "This decides the steps. Fraud by phone or message can use the payment freeze; a sale that never arrived goes through the police instead.",
        "이 값에 따라 순서가 달라집니다. 전화·메시지 사기는 지급정지를 신청할 수 있고, 물건이 안 온 거래는 경찰 신고로 진행합니다."
      ))
      .font(.footnote)
      .foregroundStyle(Theme.soft)
    }
  }

  func kindName(_ k: ScamKind) -> String {
    switch k {
    case .impersonation: return model.s("Posed as prosecutor, police or bank", "검찰·경찰·은행 사칭")
    case .loan: return model.s("Fake loan", "대출 사기")
    case .messenger: return model.s("Message posing as family or friend", "가족·지인 사칭 메시지")
    case .investment: return model.s("Fake investment", "투자 사기")
    case .goodsTrade: return model.s("Paid for goods that never came", "물건·서비스 거래 사기")
    case .unknown: return model.s("Not sure", "잘 모르겠음")
    }
  }

  private var paymentRow: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(model.s("How the money was sent", "돈을 보낸 방법")).font(.subheadline.weight(.semibold))
      Picker("", selection: Binding(
        get: { model.record.paymentMethod.value ?? .unknown },
        set: { model.record.paymentMethod = Checked(value: $0, origin: .typed) }
      )) {
        Text(model.s("Bank transfer", "계좌 이체")).tag(PaymentMethod.bankTransfer)
        Text(model.s("Cash handed over", "현금을 직접 건넴")).tag(PaymentMethod.cashHandover)
        Text(model.s("Gift card codes", "상품권 번호")).tag(PaymentMethod.giftCard)
        Text(model.s("Crypto", "가상자산")).tag(PaymentMethod.crypto)
        Text(model.s("Card payment", "카드 결제")).tag(PaymentMethod.card)
        Text(model.s("Not sure", "잘 모르겠음")).tag(PaymentMethod.unknown)
      }
      .pickerStyle(.menu)
      .labelsHidden()
      .tint(Theme.ink)
      .padding(.leading, -12)
      .accessibilityIdentifier("paymentPicker")
      originNote(model.record.paymentMethod)
      Text(model.s("This also decides the steps. If left as not sure, the bank-transfer steps are shown.",
                   "이 값도 순서를 정합니다. 모르겠음으로 두면 계좌 이체 기준 순서를 보여 줍니다."))
        .font(.footnote)
        .foregroundStyle(Theme.soft)
    }
  }

  private var amountRow: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(model.s("Amount sent (won)", "보낸 금액(원)")).font(.subheadline.weight(.semibold))
      TextField("0", text: Binding(
        get: { model.record.amountKRW.value.map(Format.wonDigits) ?? "" },
        set: {
          let n = Int($0.filter(\.isNumber))
          model.record.amountKRW = Checked(value: n, origin: n == nil ? .missing : .typed)
        }
      ))
      .keyboardType(.numberPad)
      .font(.title3.monospacedDigit().weight(.semibold))
      .accessibilityIdentifier("amountField")
      originNote(model.record.amountKRW)
    }
  }

  /// The person's own text with every quoted span marked, so "the model quotes,
  /// the app decides" is visible at a glance.
  /// The text the values were read from, which may differ from the box by now.
  private var shownText: String { model.readText.isEmpty ? model.account : model.readText }

  private var highlightedAccount: AttributedString {
    var out = AttributedString(shownText)
    let r = model.record
    var quotes: [String?] = [
      r.kind.quote, r.paymentMethod.quote, r.senderBankID.quote, r.receiverBankID.quote,
      r.minutesSinceTransfer.quote, r.maliciousApp.quote, r.sharedIdentity.quote,
      r.receiverAccount.quote,
    ]
    quotes += (r.amountKRW.quote ?? "").components(separatedBy: " + ")
    for quote in quotes.compactMap({ $0 }) where quote.count >= 2 {
      if let range = out.range(of: quote, options: .caseInsensitive) {
        out[range].backgroundColor = Theme.device.opacity(0.22)
      }
    }
    return out
  }

  /// Banks the text names without saying which side they were on. The app does
  /// not guess; it says what it saw and leaves the two choices above to the person.
  @ViewBuilder private var unplacedBanksNote: some View {
    let chosen = [model.record.senderBankID.value, model.record.receiverBankID.value]
    let names = (model.record.unplacedBankIDs ?? [])
      .filter { !chosen.contains($0) }
      .compactMap { model.banks.bank(id: $0) }
      .map { model.language == .ko ? $0.nameKo : $0.nameEn }
    if !names.isEmpty {
      let list = names.joined(separator: ", ")
      Label(model.s(
        "Named in your text: \(list). The app has not put it on a side by itself. If you know, choose it above.",
        "글에 나온 은행: \(list). 앱이 스스로 어느 쪽인지 정하지 않았습니다. 알면 위에서 골라 주세요."
      ), systemImage: "questionmark.circle")
        .font(.footnote)
        .foregroundStyle(Theme.urgent)
        .accessibilityIdentifier("unplacedBanksNote")
      Button(model.s("Not a bank in this case", "이번 일과 관계없는 은행")) {
        model.record.unplacedBankIDs = nil
      }
      .font(.footnote.weight(.semibold))
      .foregroundStyle(Theme.soft)
    }
  }

  private func bankRow(
    title: String, field: WritableKeyPath<IncidentRecord, Checked<String>>
  ) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(title).font(.subheadline.weight(.semibold))
      Picker("", selection: Binding(
        get: { model.record[keyPath: field].value ?? "" },
        set: {
          model.record[keyPath: field] = $0.isEmpty
            ? .missing : Checked(value: $0, origin: .typed)
        }
      )) {
        Text(model.s("Not sure", "모름")).tag("")
        ForEach(model.banks.banks) { bank in
          Text(model.language == .ko ? bank.nameKo : bank.nameEn).tag(bank.id)
        }
      }
      .pickerStyle(.menu)
      .labelsHidden()
      .tint(Theme.ink)
      .padding(.leading, -12)
      originNote(model.record[keyPath: field])
    }
  }

  private var accountRow: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(model.s("Account number it went to", "돈을 받은 계좌번호"))
        .font(.subheadline.weight(.semibold))
      TextField(model.s("If you have it", "알면 입력"), text: Binding(
        get: { model.record.receiverAccount.value ?? "" },
        set: {
          model.record.receiverAccount = $0.isEmpty
            ? .missing : Checked(value: $0, origin: .typed)
        }
      ))
      .keyboardType(.numbersAndPunctuation)
      .font(.body.monospacedDigit())
      originNote(model.record.receiverAccount)
      Text(model.s("Stays on this phone. It is never sent to a model in the cloud.",
                   "이 폰에만 둡니다. 클라우드 모델로 보내지 않습니다."))
        .font(.footnote)
        .foregroundStyle(Theme.soft)
    }
  }

  private var minutesRow: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(model.s("Minutes since you sent it", "보낸 뒤 지난 시간(분)"))
        .font(.subheadline.weight(.semibold))
      TextField(model.s("If you know", "알면 입력"), text: Binding(
        get: { model.record.minutesSinceTransfer.value.map(String.init) ?? "" },
        set: {
          let n = Int($0.filter(\.isNumber))
          model.record.minutesSinceTransfer = Checked(
            value: n, origin: n == nil ? .missing : .typed
          )
        }
      ))
      .keyboardType(.numberPad)
      .font(.body.monospacedDigit())
      originNote(model.record.minutesSinceTransfer)
    }
  }

  private func triRow(
    title: String, field: WritableKeyPath<IncidentRecord, Checked<TriState>>
  ) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(title).font(.subheadline.weight(.semibold))
      Picker("", selection: Binding(
        get: { model.record[keyPath: field].value ?? .unknown },
        set: { model.record[keyPath: field] = Checked(value: $0, origin: .typed) }
      )) {
        Text(model.s("Yes", "예")).tag(TriState.yes)
        Text(model.s("No", "아니오")).tag(TriState.no)
        Text(model.s("Not sure", "모름")).tag(TriState.unknown)
      }
      .pickerStyle(.segmented)
      if model.record[keyPath: field].origin == .quoted {
        originNote(model.record[keyPath: field])
      }
    }
  }
}

/// The only way anything the person wrote reaches the cloud: they see the
/// exact text first, with numbers already hidden, and then choose.
struct ConsentSheet: View {
  @EnvironmentObject var model: AppModel

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          EngineBadge(engine: .cloud)
          Text(model.s("This exact text would be sent", "아래 글자 그대로 보냅니다"))
            .font(.title3.weight(.bold))
          if let mask = model.pendingMask {
            Text(mask.masked)
              .font(.body)
              .padding(14)
              .frame(maxWidth: .infinity, alignment: .leading)
              .background(Theme.cloud.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
              .accessibilityIdentifier("maskedPreview")
            if mask.isEmpty {
              Text(model.s("No account, phone, card or ID numbers were found to hide.",
                           "가릴 계좌·전화·카드·주민번호를 찾지 못했습니다."))
                .font(.footnote).foregroundStyle(Theme.soft)
            } else {
              Text(model.s("Hidden before sending: ", "보내기 전에 가린 것: ") + hiddenSummary(mask))
                .font(.footnote.weight(.semibold)).foregroundStyle(Theme.device)
            }
          }
          Text(model.s(
            "It goes to a Gemini model through Firebase AI Logic. Names and places you wrote are not hidden, so read the text above first. The numbers stay on this phone and are put back here.",
            "Firebase AI Logic을 거쳐 Gemini 모델로 갑니다. 직접 쓴 이름이나 장소는 가려지지 않으니 위 글을 먼저 읽어 보세요. 번호는 이 폰에 남고, 여기서 다시 채워 넣습니다."
          ))
          .font(.footnote)
          .foregroundStyle(Theme.soft)
          Text(model.s(
            "This build uses Google's no-cost tier. Under Google's terms for unpaid use, what is sent may be used to improve Google's products and may be read by human reviewers. The paid terms do not allow that.",
            "이 빌드는 구글의 무료 등급을 씁니다. 무료 이용 약관에 따르면 보낸 내용은 구글 제품 개선에 쓰일 수 있고 사람이 읽을 수 있습니다. 유료 약관에서는 그렇지 않습니다."
          ))
          .font(.footnote)
          .foregroundStyle(Theme.soft)
          Link(model.s("Gemini API terms: unpaid services", "Gemini API 약관: 무료 이용"),
               destination: URL(string: "https://ai.google.dev/gemini-api/terms#unpaid-services")!)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.cloud)

          Button(model.s("Send this to the cloud model", "이 내용을 클라우드 모델로 보내기")) {
            Task { await model.readInCloud() }
          }
          .buttonStyle(PrimaryButtonStyle(color: Theme.cloud))
          .accessibilityIdentifier("consentSendButton")
          Button(model.s("Keep it on this phone", "이 폰에만 두기")) { model.pendingMask = nil }
            .buttonStyle(QuietButtonStyle())
        }
        .padding(16)
      }
      .screenBackground()
      .navigationTitle(model.s("Before anything is sent", "보내기 전에"))
      .navigationBarTitleDisplayMode(.inline)
    }
    .presentationDetents([.large])
  }

  private func hiddenSummary(_ mask: MaskResult) -> String {
    func name(_ k: Parsers.NumberKind) -> String {
      switch k {
      case .account: return model.s("account number", "계좌번호")
      case .phone: return model.s("phone number", "전화번호")
      case .residentID: return model.s("resident number", "주민번호")
      case .card: return model.s("card number", "카드번호")
      case .other: return model.s("other long number", "그 밖의 긴 숫자")
      }
    }
    return mask.counts.sorted { $0.key.rawValue < $1.key.rawValue }
      .map { "\(name($0.key)) \($0.value)" }.joined(separator: ", ")
  }
}
