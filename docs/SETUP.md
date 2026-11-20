# Setup

You need a Mac with Xcode 26.2 or later, [XcodeGen](https://github.com/yonaskolb/XcodeGen)
(`brew install xcodegen`) and a Firebase project of your own. Everything used here is on the
free tier.

## 1. Firebase project

1. In the [Firebase console](https://console.firebase.google.com/) create a project.
2. Go to **AI Services > AI Logic** and click **Get started**. Choose the
   **Gemini Developer API**. The workflow turns on the required APIs and enforces
   App Check for AI Logic.
3. Add an **iOS app** with the bundle ID `dev.freezefirst.app`, download
   `GoogleService-Info.plist` and save it as `App/Resources/GoogleService-Info.plist`.
   The file is ignored by git. Without it the app still builds and runs, with no model.
4. Optional: in **Remote Config** add a string parameter `cloud_model_name`
   (default in code: `gemini-3.5-flash-lite`) to change the cloud model without an app update.
   On the no-cost tier each model has its own daily request limit; `gemini-3.8-flash`
   allowed 20 requests a day on 20 November 2026, which is too few for the test run.

## 2. Build and run

```bash
xcodegen generate
open FreezeFirst.xcodeproj
```

Run the `FreezeFirst` scheme on an iOS 26 simulator or an iPhone running iOS 26.

## 3. App Check debug token

Debug builds use the App Check debug provider. On first launch Xcode's console prints

```
[AppCheckCore][I-GAC004001] App Check debug token: '…'
```

Copy the token into **Security > App Check > Apps > (your app) > Manage debug tokens**.
Cloud requests are rejected until this is done. Never commit the token. Release builds use
App Attest.

## 4. The on-device model

On-device inference uses Apple's Foundation Models through Firebase AI Logic, so the device
needs Apple Intelligence switched on (Settings > Apple Intelligence & Siri). In the simulator
the model comes from the host Mac, which needs Apple Intelligence switched on in System
Settings. The first screen of the app says which state the device is in.

## 5. Tests

```bash
cd Core && swift test
```

The core package (parsing, masking, quote checking, the rule engine, the call script) has no
Firebase dependency and runs on macOS.

## 6. Evaluation

In a debug build, the **Eval** link at the bottom of the first screen runs the labelled cases
in `App/Resources/eval_cases.json` through the same code path the app uses, on the device
model, the cloud model, or code alone, and writes `eval-<time>.json` to the app's Documents
folder. From the command line:

```bash
xcrun simctl launch booted dev.freezefirst.app -runEval codeOnly,onDevice,cloud,phones -evalSplit held
```

## Why Firebase iOS SDK 12.19.3

The project pins `firebase-ios-sdk` 12.19.3. That line has the hybrid inference API used here
(`HybridModel`, `FirebaseAI.SystemLanguageModel`, `GenerativeModelSession`) and builds with
Xcode 26. Version 13 replaced it with an adapter for Apple's `LanguageModelSession` that needs
Xcode 27 and iOS 27. All model calls live in `App/AI/FirebaseAIService.swift`, so moving to
the newer API means changing that one file.
