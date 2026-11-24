import FirebaseAILogic
import FirebaseCore
import FirebaseRemoteConfig
import Foundation
import FoundationModels
import FreezeFirstCore

/// The shape the model fills when it reads an account. Each "Quote" field
/// must be words copied from the account; the app checks that they are.
@Generable
struct IncidentDraftG {
  @Guide(description: "One of: impersonation, loan, messenger, investment, goodsTrade, unknown")
  var kind: String
  @Guide(description: "Exact words from the account that show the kind. Empty if none.")
  var kindQuote: String
  @Guide(description: "Exact words from the account stating the amount sent. Empty if none.")
  var amountQuote: String
  @Guide(description: "Only if money was sent more than once: exact words for each further amount sent, one amount per item. Otherwise empty.")
  var moreAmountQuotes: [String]
  @Guide(description: "Exact words naming the bank the person sent FROM. Empty if none.")
  var senderBankQuote: String
  @Guide(description: "Exact words naming the bank the money was sent TO. Empty if none.")
  var receiverBankQuote: String
  @Guide(description: "Exact words saying when the money was sent. Empty if none.")
  var whenQuote: String
  @Guide(description: "One of: bankTransfer, cashHandover, giftCard, crypto, card, unknown")
  var paymentMethod: String
  @Guide(description: "Exact words from the account that show how the money was sent. Empty if none.")
  var paymentQuote: String
  @Guide(description: "yes, no or unknown: did the person install an app or open a link they were sent")
  var maliciousApp: String
  @Guide(description: "Exact words from the account that show it. Empty if unknown.")
  var maliciousAppQuote: String
  @Guide(description: "yes, no or unknown: did the person give ID, card, password or code details")
  var sharedIdentity: String
  @Guide(description: "Exact words from the account that show it. Empty if unknown.")
  var sharedIdentityQuote: String

  var draft: ExtractionDraft {
    ExtractionDraft(
      kind: kind, kindQuote: kindQuote, amountQuote: amountQuote,
      senderBankQuote: senderBankQuote, receiverBankQuote: receiverBankQuote,
      whenQuote: whenQuote, paymentMethod: paymentMethod, paymentQuote: paymentQuote,
      maliciousApp: maliciousApp,
      maliciousAppQuote: maliciousAppQuote, sharedIdentity: sharedIdentity,
      sharedIdentityQuote: sharedIdentityQuote, moreAmountQuotes: moreAmountQuotes
    )
  }
}

/// All inference in the app, through Firebase AI Logic.
final class FirebaseAIService: AIService, @unchecked Sendable {
  /// The model the measurements in docs/EVAL_LOG.md were run with. On the no-cost
  /// tier `gemini-3.8-flash` allowed 20 requests a day when this was written.
  static let defaultCloudModel = "gemini-3.5-flash-lite"
  private static let onDeviceModelVersion = "apple-foundation-models-system-language-model"

  private let ai: FirebaseAI
  private let remoteConfig: RemoteConfig
  private let lock = NSLock()
  private var _cloudModelName = FirebaseAIService.defaultCloudModel
  private var fetchedConfig = false

  init() {
    ai = FirebaseAI.firebaseAI(backend: .googleAI())
    remoteConfig = RemoteConfig.remoteConfig()
    remoteConfig.setDefaults(["cloud_model_name": Self.defaultCloudModel as NSObject])
    #if DEBUG
      // `-cloudModel <name>` pins the cloud model for a measurement run, so the
      // report names the model that was actually called.
      let args = ProcessInfo.processInfo.arguments
      if let i = args.firstIndex(of: "-cloudModel"), args.indices.contains(i + 1) {
        _cloudModelName = args[i + 1]
        fetchedConfig = true
      }
    #endif
  }

  /// The cloud model name can be changed without an app update. Remote Config is
  /// contacted only here, on the way to a cloud request the person has agreed
  /// to (or a public-lane request), never at launch.
  private func refreshCloudModelName() async {
    guard !lock.withLock({ fetchedConfig }) else { return }
    // Marked as done only when the fetch worked, so a failure is tried again
    // on the next cloud request. Three seconds at most: the default name in
    // code is good enough to go on with.
    let config = remoteConfig
    let fetched = try? await Self.withTimeout(3) { () async throws -> Bool in
      _ = try await config.fetchAndActivate()
      return true
    }
    guard fetched == true else { return }
    lock.withLock { fetchedConfig = true }
    let name = remoteConfig.configValue(forKey: "cloud_model_name").stringValue
    if !name.isEmpty { lock.withLock { _cloudModelName = name } }
  }

  var cloudConfigured: Bool { true }

  var cloudModelName: String {
    lock.withLock { _cloudModelName }
  }

  var onDeviceStatus: OnDeviceStatus {
    switch FirebaseAI.SystemLanguageModel.default.availability {
    case .available: return .available
    case let .unavailable(reason):
      switch reason {
      case .appleIntelligenceNotEnabled: return .notEnabled
      case .modelNotReady: return .notReady
      default: return .notEligible
      }
    }
  }

  // MARK: Models

  /// Reading and rewriting are transformations of text the person supplied,
  /// so the on-device model runs with the guardrail setting Apple provides for that.
  private var systemModel: FirebaseAI.SystemLanguageModel {
    FirebaseAI.SystemLanguageModel(
      useCase: .general, guardrails: .permissiveContentTransformations
    )
  }

  private var cloudModel: GeminiModel {
    ai.geminiModel(name: cloudModelName)
  }

  private func engine(of response: GenerateContentResponse) -> Engine {
    response.modelVersion == Self.onDeviceModelVersion ? .onDevice : .cloud
  }

  /// The first cloud request after launch can be refused with "App Check token
  /// is invalid" while the token that was just issued is still settling (seen
  /// with the debug provider in the simulator; the next request passes). The same
  /// request is sent once more to the same place, after a short wait.
  private func retryingOnce<T: Sendable>(
    timeout: Double, _ body: @escaping @Sendable () async throws -> T
  ) async throws -> T {
    do {
      return try await Self.withTimeout(timeout, body)
    } catch {
      guard String(describing: error).contains("App Check token is invalid") else { throw error }
      try? await Task.sleep(nanoseconds: 1_500_000_000)
      return try await Self.withTimeout(timeout, body)
    }
  }

  /// In the first hour nobody should watch a spinner for three minutes, which is
  /// how long a stalled cloud request took before failing. The caller gets an
  /// error after `seconds` and falls back to what it already has.
  private static func withTimeout<T: Sendable>(
    _ seconds: Double, _ body: @escaping @Sendable () async throws -> T
  ) async throws -> T {
    let once = Once()
    return try await withCheckedThrowingContinuation { continuation in
      let work = Task {
        do {
          let value = try await body()
          if once.claim() { continuation.resume(returning: value) }
        } catch {
          if once.claim() { continuation.resume(throwing: error) }
        }
      }
      Task {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        if once.claim() {
          work.cancel()
          continuation.resume(throwing: AIError.timedOut)
        }
      }
    }
  }

  private final class Once: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false
    func claim() -> Bool {
      lock.withLock {
        if done { return false }
        done = true
        return true
      }
    }
  }

  func probeOnDevice() async -> Bool {
    guard onDeviceStatus == .available else { return false }
    let answer = try? await Self.withTimeout(20) {
      try await self.ai.generativeModelSession(model: self.systemModel)
        .respond(to: "Reply with the single word OK.").content
    }
    return answer != nil
  }

  // MARK: Private lane

  func readOnDevice(_ account: String) async throws -> ExtractionDraft {
    let status = onDeviceStatus
    guard status == .available else { throw AIError.onDeviceUnavailable(status) }
    // A model that neither answers nor fails must not hold the screen.
    return try await Self.withTimeout(40) {
      let session = self.ai.generativeModelSession(
        model: self.systemModel, instructions: Prompts.readAccount
      )
      // Always the most likely answer, so the same account reads the same way
      // twice and a measurement can be repeated.
      let response = try await session.respond(
        to: account, generating: IncidentDraftG.self,
        options: FirebaseAI.GenerationOptions(sampling: .greedy)
      )
      return response.content.draft
    }
  }

  func readInCloud(_ maskedAccount: String) async throws -> ExtractionDraft {
    // A second, independent check: refuse text that still holds a long number.
    guard Masker.isClean(maskedAccount) else { throw AIError.notMasked }
    await refreshCloudModelName()
    let ask: @Sendable () async throws -> ExtractionDraft = {
      let session = self.ai.generativeModelSession(
        model: self.cloudModel, instructions: Prompts.readAccount
      )
      let response = try await session.respond(to: maskedAccount, generating: IncidentDraftG.self)
      return response.content.draft
    }
    return try await retryingOnce(timeout: 25, ask)
  }

  func draftStatementOnDevice(input: String) async throws -> String {
    let status = onDeviceStatus
    guard status == .available else { throw AIError.onDeviceUnavailable(status) }
    return try await Self.withTimeout(90) {
      let session = self.ai.generativeModelSession(
        model: self.systemModel, instructions: Prompts.draftStatement
      )
      return try await session.respond(to: input).content
    }
  }

  func draftStatementInCloud(maskedInput: String) async throws -> String {
    guard Masker.isClean(maskedInput) else { throw AIError.notMasked }
    await refreshCloudModelName()
    return try await retryingOnce(timeout: 45) {
      let session = self.ai.generativeModelSession(
        model: self.cloudModel, instructions: Prompts.draftStatement
      )
      return try await session.respond(to: maskedInput).content
    }
  }

  // MARK: Public lane

  func explain(step: String, language: AppLanguage) async throws -> ModelText {
    // The input is an official step with no personal data, so Firebase AI Logic's
    // automatic fallback is safe here: on-device when available, cloud otherwise.
    let deviceFirst = onDeviceStatus == .available
    await refreshCloudModelName()
    return try await retryingOnce(timeout: 40) {
      let hybrid = HybridModel(primary: self.systemModel, secondary: self.cloudModel)
      let session = self.ai.generativeModelSession(
        model: hybrid,
        instructions: Prompts.explainStep(language: language == .ko ? "Korean" : "English")
      )
      // The on-device model gives its most likely answer, so the same step
      // is put the same way each time.
      let response = try await session.respond(
        to: step, options: FirebaseAI.GenerationOptions(sampling: .greedy)
      )
      return ModelText(
        text: response.content, engine: self.engine(of: response.rawResponse),
        triedOnDeviceFirst: deviceFirst
      )
    }
  }

  // MARK: Evaluation only

  func askFreely(_ question: String, engine: Engine) async throws -> String {
    let session: GenerativeModelSession
    switch engine {
    case .onDevice:
      let status = onDeviceStatus
      guard status == .available else { throw AIError.onDeviceUnavailable(status) }
      session = ai.generativeModelSession(model: systemModel)
    default:
      await refreshCloudModelName()
      return try await retryingOnce(timeout: 25) {
        try await self.ai.generativeModelSession(model: self.cloudModel)
          .respond(to: question).content
      }
    }
    return try await session.respond(to: question).content
  }
}
