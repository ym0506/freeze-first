#if DEBUG
  import Foundation
  import FreezeFirstCore

  /// A stand-in used only with the `-stubAI` launch argument, for interface
  /// tests and screenshots on machines with no model. It calls no model and is
  /// compiled out of release builds. Nothing it returns is used as a measurement.
  struct StubAIService: AIService {
    var onDeviceStatus: OnDeviceStatus
    var cloudConfigured: Bool { true }
    var cloudModelName: String { "stub" }
    func probeOnDevice() async -> Bool { onDeviceStatus == .available }

    private func pause() async {
      try? await Task.sleep(nanoseconds: 700_000_000)
    }

    private func firstMatch(_ text: String, _ candidates: [String]) -> String {
      candidates.first { text.localizedCaseInsensitiveContains($0) } ?? ""
    }

    private func canned(_ text: String) -> ExtractionDraft {
      var d = ExtractionDraft()
      let kinds: [(String, [String])] = [
        ("impersonation", ["검사", "검찰", "경찰", "금감원", "prosecutor", "police"]),
        ("loan", ["대출", "loan"]),
        ("messenger", ["엄마", "아들", "딸", "카톡", "my daughter", "my son", "kakaotalk"]),
        ("investment", ["투자", "리딩", "invest"]),
        ("goodsTrade", ["중고", "당근", "택배", "secondhand", "never arrived"]),
      ]
      for (kind, words) in kinds {
        let hit = firstMatch(text, words)
        if !hit.isEmpty {
          d.kind = kind
          d.kindQuote = hit
          break
        }
      }
      d.amountQuote = Parsers.money(in: text).first?.text ?? ""
      d.whenQuote = Parsers.onlyTime(in: text)?.text ?? ""
      let pay = firstMatch(text, ["보냈어요", "보내고", "I sent", "I paid"])
      if !pay.isEmpty {
        d.paymentMethod = "bankTransfer"
        d.paymentQuote = pay
      }
      d.senderBankQuote = firstMatch(text, ["신한은행 제 계좌", "my Shinhan account", "신한은행"])
      d.receiverBankQuote = firstMatch(text, ["국민은행", "Kookmin", "카카오뱅크", "농협"])
      let app = firstMatch(text, ["앱도 깔았", "앱을 깔", "installed the app", "installed an app"])
      if !app.isEmpty {
        d.maliciousApp = "yes"
        d.maliciousAppQuote = app
      }
      let ident = firstMatch(text, ["신분증", "주민번호", "ID card", "password"])
      if !ident.isEmpty {
        d.sharedIdentity = "yes"
        d.sharedIdentityQuote = ident
      }
      return d
    }

    func readOnDevice(_ account: String) async throws -> ExtractionDraft {
      guard onDeviceStatus == .available else { throw AIError.onDeviceUnavailable(onDeviceStatus) }
      await pause()
      return canned(account)
    }

    func readInCloud(_ maskedAccount: String) async throws -> ExtractionDraft {
      guard Masker.isClean(maskedAccount) else { throw AIError.notMasked }
      await pause()
      return canned(maskedAccount)
    }

    func explain(step: String, language: AppLanguage) async throws -> ModelText {
      await pause()
      let lead = language == .ko ? "[시험용 대역] " : "[stub] "
      return ModelText(text: lead + step, engine: onDeviceStatus == .available ? .onDevice : .cloud,
                       triedOnDeviceFirst: onDeviceStatus == .available)
    }

    func draftStatementOnDevice(input: String) async throws -> String {
      guard onDeviceStatus == .available else { throw AIError.onDeviceUnavailable(onDeviceStatus) }
      await pause()
      return "[시험용 대역] 저는 다음과 같은 피해를 입었습니다. " + (input.components(separatedBy: "\n").last ?? "")
    }

    func draftStatementInCloud(maskedInput: String) async throws -> String {
      guard Masker.isClean(maskedInput) else { throw AIError.notMasked }
      await pause()
      return "[시험용 대역] 저는 다음과 같은 피해를 입었습니다. " + (maskedInput.components(separatedBy: "\n").last ?? "")
    }

    func askFreely(_: String, engine _: Engine) async throws -> String { "stub" }
  }
#endif
