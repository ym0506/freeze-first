import FreezeFirstCore
import SwiftUI

/// Drafts the written statement a bank or police station asks for.
/// Private lane: on the device by default. The cloud is used only when the
/// person switches it on after seeing the masked input.
struct StatementView: View {
  @EnvironmentObject var model: AppModel
  @State private var allowCloud = false

  var body: some View {
    let preview = model.statementInput()
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        Text(model.s(
          "A written account in formal Korean, for the application form or the police report. Read it and correct it; it is your statement.",
          "신청서나 신고서에 붙일 격식 있는 한국어 글입니다. 본인의 진술이니 읽고 고쳐서 쓰세요."
        ))
        .font(.subheadline)
        .foregroundStyle(Theme.soft)

        Card {
          Toggle(isOn: $allowCloud) {
            VStack(alignment: .leading, spacing: 2) {
              Text(model.s("Let the cloud model write it", "클라우드 모델이 쓰게 하기"))
                .font(.subheadline.weight(.semibold))
              Text(model.s("Better formal Korean. Numbers are hidden first. Off: written on this phone.",
                           "격식 있는 문장이 더 낫습니다. 번호는 먼저 가립니다. 끄면 이 폰에서 씁니다."))
                .font(.footnote).foregroundStyle(Theme.soft)
            }
          }
          .tint(Theme.cloud)
          .accessibilityIdentifier("allowCloudToggle")

          if model.onDeviceStatus != .available, !allowCloud {
            Label(model.s("The on-device model is not answering on this device, so a draft needs the cloud option.",
                          "이 기기에서는 기기 안 모델이 응답하지 않아, 초안을 만들려면 클라우드 선택이 필요합니다."),
                  systemImage: "iphone.slash")
              .font(.footnote)
              .foregroundStyle(Theme.urgent)
          }
          if allowCloud {
            Text(model.s(
              "This build uses Google's no-cost tier: what is sent may be used to improve Google's products and may be read by human reviewers.",
              "이 빌드는 구글의 무료 등급을 씁니다. 보낸 내용은 구글 제품 개선에 쓰일 수 있고 사람이 읽을 수 있습니다."
            ))
            .font(.footnote)
            .foregroundStyle(Theme.soft)
            Link(model.s("Gemini API terms: unpaid services", "Gemini API 약관: 무료 이용"),
                 destination: URL(string: "https://ai.google.dev/gemini-api/terms#unpaid-services")!)
              .font(.footnote.weight(.semibold))
              .foregroundStyle(Theme.cloud)
            SectionTitle(text: model.s("This exact text would be sent", "아래 글자 그대로 보냅니다"))
            Text(preview.input)
              .font(.footnote)
              .padding(12)
              .frame(maxWidth: .infinity, alignment: .leading)
              .background(Theme.cloud.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
          }
        }

        Button {
          Task { await model.draftStatement(allowCloud: allowCloud) }
        } label: {
          if model.statement.loading {
            ProgressView().tint(Theme.card)
          } else {
            Text(allowCloud
              ? model.s("Send and draft", "보내고 초안 만들기")
              : model.s("Draft on this iPhone", "이 아이폰에서 초안 만들기"))
          }
        }
        .buttonStyle(PrimaryButtonStyle(color: allowCloud ? Theme.cloud : Theme.ink))
        .disabled(model.statement.loading)
        .accessibilityIdentifier("draftButton")

        if let failed = model.statement.failed {
          Text(failed).font(.footnote).foregroundStyle(Theme.urgent)
        }

        if !model.statement.text.isEmpty {
          Card {
            HStack {
              EngineBadge(engine: model.statement.engine)
              Spacer()
              ShareLink(item: model.statement.text) {
                Label(model.s("Share", "공유"), systemImage: "square.and.arrow.up")
                  .font(.footnote.weight(.semibold))
              }
              .foregroundStyle(Theme.ink)
            }
            if model.statement.stale {
              Label(model.s("The facts were changed after this draft was written. Draft it again.",
                            "이 초안을 쓴 뒤에 사실을 고쳤습니다. 초안을 다시 만드세요."),
                    systemImage: "exclamationmark.triangle.fill")
                .font(.footnote)
                .foregroundStyle(Theme.urgent)
            }
            ForEach(model.statement.warnings, id: \.self) { warning in
              Label(warning, systemImage: "exclamationmark.triangle.fill")
                .font(.footnote)
                .foregroundStyle(Theme.urgent)
            }
            TextEditor(text: $model.statement.text)
              .frame(minHeight: 260)
              .scrollContentBackground(.hidden)
              .accessibilityIdentifier("statementEditor")
            if model.statement.engine == .cloud {
              Text(model.s("Account and phone numbers were put back on this phone after the draft came back.",
                           "계좌번호와 전화번호는 초안이 온 뒤 이 폰에서 다시 채워 넣었습니다."))
                .font(.caption2).foregroundStyle(Theme.soft)
            }
          }
        }
      }
      .padding(16)
    }
    .screenBackground()
    .navigationTitle(model.s("Written statement", "경위서"))
    .navigationBarTitleDisplayMode(.inline)
    .scrollDismissesKeyboard(.interactively)
    .onAppear {
      #if DEBUG
        if model.arguments.contains("-demoCloud") { allowCloud = true }
      #endif
    }
  }
}

/// Every model call, newest first, and what (if anything) left the phone.
struct LedgerView: View {
  @EnvironmentObject var model: AppModel

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text(model.s(
          "Every time a model was used and how much was sent, including attempts that failed. The exact text is shown to you before sending, not kept here. The app has no account and no server of its own.",
          "모델을 쓴 모든 기록과 보낸 분량입니다. 실패한 시도도 남깁니다. 보낸 글 자체는 보내기 전에 보여 드리며 여기에 저장하지 않습니다. 이 앱에는 계정도 자체 서버도 없습니다."
        ))
        .font(.subheadline)
        .foregroundStyle(Theme.soft)

        if model.ledger.isEmpty {
          Card {
            Text(model.s("No model has been used yet.", "아직 모델을 쓴 적이 없습니다."))
              .font(.subheadline)
          }
        }
        ForEach(model.ledger) { entry in
          Card {
            HStack {
              EngineBadge(engine: entry.engine)
              Spacer()
              Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                .font(.caption).foregroundStyle(Theme.soft)
            }
            Text(purpose(entry.purpose)).font(.subheadline.weight(.semibold))
            Text(detail(entry)).font(.footnote).foregroundStyle(Theme.soft)
          }
        }
      }
      .padding(16)
    }
    .screenBackground()
    .navigationTitle(model.s("What left this phone", "폰 밖으로 나간 것"))
    .navigationBarTitleDisplayMode(.inline)
  }

  private func purpose(_ p: LedgerEntry.Purpose) -> String {
    switch p {
    case .readAccount: return model.s("Read your account", "내 글 읽기")
    case .explainStep: return model.s("Put official wording in plain words", "공식 문장 풀어 쓰기")
    case .draftStatement: return model.s("Draft the written statement", "경위서 초안")
    case .deviceCheck: return model.s("Check that the on-device model answers", "기기 안 모델 응답 확인")
    }
  }

  private func detail(_ e: LedgerEntry) -> String {
    if e.engine != .cloud, e.failed {
      return model.s("The on-device model was asked and did not answer. Nothing was sent.",
                     "기기 안 모델에 물었지만 답하지 않았습니다. 보낸 것이 없습니다.")
    }
    if e.engine != .cloud {
      return model.s("Nothing was sent. The work was done on this phone.",
                     "보낸 것이 없습니다. 이 폰에서 처리했습니다.")
    }
    if e.failed, e.publicTextOnly {
      return model.s(
        "Up to \(e.charactersSent) characters of official text may have been sent, and no usable answer came back. Nothing you wrote.",
        "공식 문장 최대 \(e.charactersSent)자가 나갔을 수 있고 쓸 수 있는 답은 오지 않았습니다. 내가 쓴 글은 없습니다."
      )
    }
    if e.failed {
      return model.s(
        "Sent \(e.charactersSent) characters after you agreed, but no usable answer came back. The text still left the phone.",
        "동의한 뒤 \(e.charactersSent)자를 보냈지만 쓸 수 있는 답이 오지 않았습니다. 글은 폰 밖으로 나갔습니다."
      )
    }
    if e.publicTextOnly {
      let first = e.note == "deviceFirst"
        ? model.s("This iPhone was tried first and did not answer, so Firebase AI Logic fell back to the cloud. ",
                  "이 아이폰이 먼저 시도했으나 답하지 않아 Firebase AI Logic이 클라우드로 넘겼습니다. ")
        : ""
      return first + model.s(
        "Sent \(e.charactersSent) characters of official text. Nothing you wrote.",
        "공식 문장 \(e.charactersSent)자를 보냈습니다. 내가 쓴 글은 없습니다."
      )
    }
    let hidden = e.masked.isEmpty
      ? model.s("no numbers needed hiding", "가릴 번호 없음")
      : e.masked.sorted { $0.key < $1.key }
        .map { "\(kindName($0.key)) \($0.value)" }.joined(separator: ", ")
    return model.s(
      "Sent \(e.charactersSent) characters after you agreed. Hidden first: \(hidden).",
      "동의한 뒤 \(e.charactersSent)자를 보냈습니다. 먼저 가린 것: \(hidden)."
    )
  }
}

extension LedgerView {
  /// The kinds of number the app hides, in words rather than code names.
  func kindName(_ key: String) -> String {
    switch key {
    case "account": return model.s("account numbers", "계좌번호")
    case "phone": return model.s("phone numbers", "전화번호")
    case "residentID": return model.s("ID numbers", "주민·외국인등록번호")
    case "card": return model.s("card numbers", "카드번호")
    default: return model.s("other long numbers", "그 밖의 긴 숫자")
    }
  }
}

/// Where every rule and phone number comes from, with the date it was checked.
struct SourcesView: View {
  @EnvironmentObject var model: AppModel

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        Text(model.rulebook.disclaimer.text(model.language))
          .font(.subheadline)
          .foregroundStyle(Theme.soft)
        Text(model.s("Rulebook version ", "규칙집 판 ") + model.rulebook.version)
          .font(.footnote.monospaced())
          .foregroundStyle(Theme.soft)

        SectionTitle(text: model.s("Rules", "절차 근거"))
        ForEach(model.rulebook.sources) { SourceBlock(source: $0) }

        SectionTitle(text: model.s("Bank fraud-report numbers", "은행 사고 신고 번호"))
        ForEach(model.banks.banks) { bank in
          VStack(alignment: .leading, spacing: 4) {
            HStack {
              Text(model.language == .ko ? bank.nameKo : bank.nameEn)
                .font(.subheadline.weight(.semibold))
              Spacer()
              Text(bank.verifiedHotline ?? model.s("not verified", "미확인"))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(bank.verifiedHotline == nil ? Theme.urgent : Theme.ink)
            }
            if bank.verifiedHotline != nil, let src = bank.hotlineSource, let url = URL(string: src) {
              HStack {
                Link(model.s("Bank's page", "은행 페이지"), destination: url)
                  .font(.caption.weight(.semibold)).foregroundStyle(Theme.cloud)
                Text(model.s("checked ", "확인일 ") + (bank.verifiedOn ?? ""))
                  .font(.caption).foregroundStyle(Theme.soft)
              }
            }
          }
          .padding(12)
          .background(Theme.card, in: RoundedRectangle(cornerRadius: 10))
        }
        if let h = model.rulebook.holidaysSource {
          Text(model.s("Business days exclude weekends and the public holidays in the rulebook. ",
                       "영업일은 주말과 규칙집에 적힌 공휴일을 뺍니다. ") + h)
            .font(.footnote).foregroundStyle(Theme.soft)
        }
      }
      .padding(16)
    }
    .screenBackground()
    .navigationTitle(model.s("Sources", "출처"))
    .navigationBarTitleDisplayMode(.inline)
  }
}
