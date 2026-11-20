import FirebaseAppCheck
import FirebaseCore
import SwiftUI

@main
struct FreezeFirstApp: App {
  @StateObject private var model: AppModel

  init() {
    let args = ProcessInfo.processInfo.arguments
    var ai: AIService?
    #if DEBUG
      if let i = args.firstIndex(of: "-stubAI") {
        let mode = args.indices.contains(i + 1) ? args[i + 1] : "available"
        ai = StubAIService(onDeviceStatus: mode == "available" ? .available : .notEnabled)
      }
    #endif
    let service = ai ?? Self.makeFirebaseService()
    _model = StateObject(wrappedValue: AppModel(ai: service, arguments: args))
  }

  /// Firebase AI Logic requires App Check, so the provider is installed before
  /// Firebase starts: the debug provider in development builds, App Attest otherwise.
  private static func makeFirebaseService() -> AIService {
    guard Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else {
      return UnconfiguredAIService()
    }
    #if DEBUG
      AppCheck.setAppCheckProviderFactory(AppCheckDebugProviderFactory())
    #else
      AppCheck.setAppCheckProviderFactory(AppAttestFactory())
    #endif
    FirebaseApp.configure()
    return FirebaseAIService()
  }

  var body: some Scene {
    WindowGroup {
      RootView()
        .environmentObject(model)
    }
  }
}

final class AppAttestFactory: NSObject, AppCheckProviderFactory {
  func createProvider(with app: FirebaseApp) -> AppCheckProvider? {
    AppAttestProvider(app: app)
  }
}
