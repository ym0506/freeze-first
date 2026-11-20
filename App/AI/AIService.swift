import Foundation
import FreezeFirstCore

/// Why the on-device model can or cannot be used right now.
enum OnDeviceStatus: Equatable {
  case available
  /// The device supports it but Apple Intelligence is switched off.
  case notEnabled
  /// The model is still downloading.
  case notReady
  /// This device cannot run it.
  case notEligible
  /// The app has no Firebase configuration, so no model can be reached at all.
  case notConfigured
  /// The system reports the model as available, but it did not answer a test
  /// request. Seen in the simulator when Apple Intelligence is off on the Mac.
  case notResponding
}

struct ModelText: Sendable {
  let text: String
  let engine: Engine
  /// True when the on-device model was the first choice for this request. With
  /// `engine == .cloud` it means Firebase AI Logic fell back to the cloud.
  var triedOnDeviceFirst = false
}

/// Every model call the app makes. All of them go through Firebase AI Logic.
///
/// There are two lanes, and the difference is the point of the app:
/// - Private lane: anything containing the person's own words. It runs on the
///   device. It reaches the cloud only after the person has seen the masked
///   text and agreed, never by automatic fallback.
/// - Public lane: text that holds no personal data (an official step to be
///   put in plain words). Here automatic on-device → cloud fallback is safe,
///   so it uses Firebase AI Logic's `HybridModel` directly.
///
/// `HybridModel` is deliberately not used in the private lane. Its fallback is
/// silent, and after a failed cloud attempt the app could not say truthfully
/// whether the text had left the phone.
protocol AIService {
  var onDeviceStatus: OnDeviceStatus { get }
  var cloudConfigured: Bool { get }
  var cloudModelName: String { get }

  /// Asks the on-device model for one word, with a fixed prompt that holds
  /// nothing the person wrote, to learn whether it really answers.
  func probeOnDevice() async -> Bool

  /// Private lane, on the device.
  func readOnDevice(_ account: String) async throws -> ExtractionDraft
  /// Private lane, cloud, after consent. `maskedAccount` must already be masked.
  func readInCloud(_ maskedAccount: String) async throws -> ExtractionDraft

  /// Public lane. Hybrid: on-device first, cloud if the device cannot.
  func explain(step: String, language: AppLanguage) async throws -> ModelText

  /// Private lane, on the device.
  func draftStatementOnDevice(input: String) async throws -> String
  /// Private lane, cloud, after consent. `maskedInput` must already be masked.
  /// There is no automatic fallback here: the caller records the attempt first
  /// and decides what to do if it fails.
  func draftStatementInCloud(maskedInput: String) async throws -> String

  /// Used only by the evaluation screen: ask a model to state a phone number
  /// from memory, to measure how often that goes wrong.
  func askFreely(_ question: String, engine: Engine) async throws -> String
}

enum AIError: LocalizedError {
  case onDeviceUnavailable(OnDeviceStatus)
  case notConfigured
  case notMasked
  case timedOut

  var errorDescription: String? {
    switch self {
    case .timedOut: return "The model did not answer in time."
    case let .onDeviceUnavailable(status): return "On-device model unavailable: \(status)"
    case .notConfigured: return "Firebase is not configured in this build."
    case .notMasked: return "Refused to send text that still contains account or phone numbers."
    }
  }
}

/// Used when the build has no GoogleService-Info.plist. The app still works
/// on code alone: amounts, account numbers and times are found by pattern.
struct UnconfiguredAIService: AIService {
  var onDeviceStatus: OnDeviceStatus { .notConfigured }
  var cloudConfigured: Bool { false }
  var cloudModelName: String { "" }
  func probeOnDevice() async -> Bool { false }
  func readOnDevice(_: String) async throws -> ExtractionDraft { throw AIError.notConfigured }
  func readInCloud(_: String) async throws -> ExtractionDraft { throw AIError.notConfigured }
  func explain(step _: String, language _: AppLanguage) async throws -> ModelText {
    throw AIError.notConfigured
  }

  func draftStatementOnDevice(input _: String) async throws -> String {
    throw AIError.notConfigured
  }

  func draftStatementInCloud(maskedInput _: String) async throws -> String {
    throw AIError.notConfigured
  }

  func askFreely(_: String, engine _: Engine) async throws -> String { throw AIError.notConfigured }
}
