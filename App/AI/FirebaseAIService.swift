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
  @Guide(description: "Exact words naming the bank the person sent FROM. Empty if none.")
  var senderBankQuote: String
  @Guide(description: "Exact words naming the bank the money was sent TO. Empty if none.")
  var receiverBankQuote: String
  @Guide(description: "Exact words saying when the money was sent. Empty if none.")
  var whenQuote: String
  @Guide(description: "One of: bankTransfer, cashHandover, giftCard, crypto, card, unknown")
  var paymentMethod: String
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
      whenQuote: whenQuote, paymentMethod: paymentMethod, maliciousApp: maliciousApp,
      maliciousAppQuote: maliciousAppQuote, sharedIdentity: sharedIdentity,
      sharedIdentityQuote: sharedIdentityQuote
    )
  }
}

/// All inference in the app, through Firebase AI Logic.
final class FirebaseAIService: AIService, @unchecked Sendable {
  static let defaultCloudModel = "gemini-3.8-flash"
  private static let onDeviceModelVersion = "apple-foundation-models-system-language-model"

  private let ai: FirebaseAI
  private let remoteConfig: RemoteConfig
  private let lock = NSLock()
  private var _cloudModelName = FirebaseAIService.defaultCloudModel

  init() {
    ai = FirebaseAI.firebaseAI(backend: .googleAI())
    remoteConfig = RemoteConfig.remoteConfig()
    remoteConfig.setDefaults(["cloud_model_name": Self.defaultCloudModel as NSObject])
    // The cloud model name can be changed without an app update.
    Task { [weak self] in
      guard let self else { return }
      _ = try? await self.remoteConfig.fetchAndActivate()
      let name = self.remoteConfig.configValue(forKey: "cloud_model_name").stringValue
      if !name.isEmpty {
        self.lock.withLock { self._cloudModelName = name }
      }
    }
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

  // MARK: Private lane

  func readOnDevice(_ account: String) async throws -> ExtractionDraft {
    let status = onDeviceStatus
    guard status == .available else { throw AIError.onDeviceUnavailable(status) }
    let session = ai.generativeModelSession(model: systemModel, instructions: Prompts.readAccount)
    let response = try await session.respond(to: account, generating: IncidentDraftG.self)
    return response.content.draft
  }

  func readInCloud(_ maskedAccount: String) async throws -> ExtractionDraft {
    // Last line of defence: this method refuses text that still holds numbers.
    guard Masker.isClean(maskedAccount) else { throw AIError.notMasked }
    let session = ai.generativeModelSession(model: cloudModel, instructions: Prompts.readAccount)
    let response = try await session.respond(to: maskedAccount, generating: IncidentDraftG.self)
    return response.content.draft
  }

  func draftStatement(input: String, allowCloud: Bool) async throws -> ModelText {
    if allowCloud {
      guard Masker.isClean(input) else { throw AIError.notMasked }
      // Cloud first for the quality of formal Korean; the device is the fallback when offline.
      let hybrid = HybridModel(primary: cloudModel, secondary: systemModel)
      let session = ai.generativeModelSession(model: hybrid, instructions: Prompts.draftStatement)
      let response = try await session.respond(to: input)
      return ModelText(text: response.content, engine: engine(of: response.rawResponse))
    }
    let status = onDeviceStatus
    guard status == .available else { throw AIError.onDeviceUnavailable(status) }
    let session = ai.generativeModelSession(model: systemModel, instructions: Prompts.draftStatement)
    let response = try await session.respond(to: input)
    return ModelText(text: response.content, engine: .onDevice)
  }

  // MARK: Public lane

  func explain(step: String, language: AppLanguage) async throws -> ModelText {
    // The input is an official step with no personal data, so Firebase AI Logic's
    // automatic fallback is safe here: on-device when available, cloud otherwise.
    let hybrid = HybridModel(primary: systemModel, secondary: cloudModel)
    let session = ai.generativeModelSession(
      model: hybrid,
      instructions: Prompts.explainStep(language: language == .ko ? "Korean" : "English")
    )
    let response = try await session.respond(to: step)
    return ModelText(text: response.content, engine: engine(of: response.rawResponse))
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
      session = ai.generativeModelSession(model: cloudModel)
    }
    return try await session.respond(to: question).content
  }
}
