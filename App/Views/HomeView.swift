import FreezeFirstCore
import SwiftUI

struct RootView: View {
  @EnvironmentObject var model: AppModel

  var body: some View {
    NavigationStack(path: $model.path) {
      HomeView()
        .navigationDestination(for: Route.self) { route in
          switch route {
          case .review: ReviewView()
          case .plan: PlanView()
          case .statement: StatementView()
          case .ledger: LedgerView()
          case .sources: SourcesView()
          #if DEBUG
            case .eval: EvalView()
          #endif
          }
        }
    }
    .tint(Theme.ink)
    .sheet(isPresented: Binding(
      get: { model.pendingMask != nil },
      set: { if !$0 { model.pendingMask = nil } }
    )) {
      ConsentSheet()
    }
    .task {
      #if DEBUG
        if model.arguments.contains("-runEval") { model.path = [.eval] }
      #endif
      await model.probeDevice()
      #if DEBUG
        await model.runDemoIfAsked()
      #endif
    }
  }
}

struct HomeView: View {
  @EnvironmentObject var model: AppModel
  @FocusState private var editing: Bool
  @State private var confirmErase = false

  private var examples: [(String, String)] {
    let titles = [
      model.s("Fake prosecutor", "검사 사칭"),
      model.s("\"Mom, my phone broke\"", "자녀 사칭 메시지"),
      model.s("Second-hand sale", "중고거래"),
    ]
    return Array(zip(titles, DemoText.examples(model.language)))
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        header
        Card {
          Text(model.s("What happened?", "무슨 일이 있었나요?"))
            .font(.title2.weight(.bold))
            .foregroundStyle(Theme.ink)
          Text(model.s(
            "Write it in your own words, in English or Korean. Nothing you write leaves this phone unless you say so.",
            "편한 말로 적어 주세요. 한국어나 영어 모두 됩니다. 허락하기 전에는 적은 내용이 이 폰 밖으로 나가지 않습니다."
          ))
          .font(.subheadline)
          .foregroundStyle(Theme.soft)
          ZStack(alignment: .topLeading) {
            TextEditor(text: $model.account)
              .focused($editing)
              .frame(minHeight: 150)
              .scrollContentBackground(.hidden)
              .padding(8)
              .background(Theme.paper, in: RoundedRectangle(cornerRadius: 12))
              .accessibilityIdentifier("accountEditor")
            if model.account.isEmpty {
              Text(model.s(
                "Who contacted you, how much you sent, from which bank to which bank, and when.",
                "누가 연락했는지, 얼마를, 어느 은행에서 어느 은행으로, 언제 보냈는지."
              ))
              .font(.body)
              .foregroundStyle(Theme.soft.opacity(0.8))
              .padding(.horizontal, 14)
              .padding(.vertical, 16)
              .allowsHitTesting(false)
            }
          }
          ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
              Text(model.s("Try:", "예시:")).font(.footnote).foregroundStyle(Theme.soft)
              ForEach(examples, id: \.0) { example in
                Button(example.0) {
                  model.account = example.1
                  editing = false
                }
                .font(.footnote.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Theme.line.opacity(0.5), in: Capsule())
                .foregroundStyle(Theme.ink)
              }
            }
          }
        }

        statusCard

        Button {
          editing = false
          Task { await model.read() }
        } label: {
          if model.isReading {
            ProgressView().tint(Theme.card)
          } else {
            Text(model.onDeviceStatus == .available
              ? model.s("Read it on this iPhone", "이 아이폰에서 읽기")
              : model.s("Find what can be found", "찾을 수 있는 것 찾기"))
          }
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(!model.canRead)
        .opacity(model.canRead ? 1 : 0.45)
        .accessibilityIdentifier("readButton")

        if model.hasRecord {
          Button(model.s("Back to my steps", "내 순서로 돌아가기")) {
            model.path = model.planMadeAt == nil ? [.review] : [.review, .plan]
          }
          .buttonStyle(QuietButtonStyle())
        }

        footer
      }
      .padding(16)
    }
    .screenBackground()
    .scrollDismissesKeyboard(.interactively)
    .toolbar(.hidden, for: .navigationBar)
    .confirmationDialog(
      model.s("Erase everything on this phone?", "이 폰에 저장된 내용을 모두 지울까요?"),
      isPresented: $confirmErase, titleVisibility: .visible
    ) {
      Button(model.s("Erase", "지우기"), role: .destructive) { model.eraseEverything() }
    }
  }

  private var header: some View {
    HStack(alignment: .firstTextBaseline) {
      VStack(alignment: .leading, spacing: 2) {
        Text("Freeze First")
          .font(.system(.largeTitle, design: .serif).weight(.bold))
          .foregroundStyle(Theme.ink)
        Text(model.s("The first hour after a money scam, in Korea",
                     "송금 사기 직후 첫 1시간"))
          .font(.subheadline)
          .foregroundStyle(Theme.soft)
      }
      Spacer()
      Picker("", selection: $model.language) {
        Text("EN").tag(AppLanguage.en)
        Text("한국어").tag(AppLanguage.ko)
      }
      .pickerStyle(.segmented)
      .frame(width: 124)
      .accessibilityIdentifier("languagePicker")
    }
    .padding(.top, 8)
  }

  private var statusCard: some View {
    let status = model.onDeviceStatus
    let (icon, color, title, detail): (String, Color, String, String) = {
      switch status {
      case .available:
        return ("iphone", Theme.device,
                model.s("On-device model ready", "기기 안 모델 준비됨"),
                model.s("Your words are read here, with or without a network.",
                        "인터넷이 있든 없든 이 폰 안에서 읽습니다."))
      case .notEnabled:
        return ("iphone.slash", Theme.urgent,
                model.s("On-device model is off", "기기 안 모델이 꺼져 있음"),
                model.s("Turn on Apple Intelligence in Settings to read on this phone. Until then the app works by pattern, and can ask the cloud only if you allow it.",
                        "설정에서 Apple Intelligence를 켜면 이 폰에서 읽습니다. 그 전에는 패턴으로 찾고, 허락할 때만 클라우드에 묻습니다."))
      case .notResponding:
        return ("iphone.slash", Theme.urgent,
                model.s("On-device model does not answer here", "기기 안 모델이 응답하지 않음"),
                model.s("The system reports it as available, but a test request got no answer. The app works by pattern, and can ask the cloud only if you allow it, with numbers hidden.",
                        "시스템은 사용 가능하다고 하지만 시험 요청에 답이 없습니다. 패턴으로 찾고, 허락할 때만 번호를 가린 채 클라우드에 묻습니다."))
      case .notReady:
        return ("arrow.down.circle", Theme.soft,
                model.s("On-device model is downloading", "기기 안 모델을 내려받는 중"),
                model.s("Until it is ready the app works by pattern.", "준비될 때까지는 패턴으로 찾습니다."))
      case .notEligible:
        return ("iphone.slash", Theme.soft,
                model.s("This phone has no on-device model", "이 폰은 기기 안 모델을 쓸 수 없음"),
                model.s("The app works by pattern, and can ask the cloud only if you allow it, with numbers hidden.",
                        "패턴으로 찾고, 허락할 때만 번호를 가린 채 클라우드에 묻습니다."))
      case .notConfigured:
        return ("wrench.and.screwdriver", Theme.soft,
                model.s("No model in this build", "이 빌드에는 모델이 없음"),
                model.s("Add GoogleService-Info.plist to use Firebase AI Logic. The steps and call script still work.",
                        "Firebase AI Logic을 쓰려면 GoogleService-Info.plist를 넣으세요. 순서와 전화 대본은 그대로 됩니다."))
      }
    }()
    return HStack(alignment: .top, spacing: 12) {
      Image(systemName: icon).font(.title3).foregroundStyle(color).frame(width: 28)
      VStack(alignment: .leading, spacing: 2) {
        Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
        Text(detail).font(.footnote).foregroundStyle(Theme.soft)
      }
    }
    .padding(14)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(color.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("engineStatus")
  }

  private var footer: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 10) {
        Button(model.s("What left this phone", "폰 밖으로 나간 것")) { model.path.append(.ledger) }
          .buttonStyle(QuietButtonStyle())
        Button(model.s("Sources", "출처")) { model.path.append(.sources) }
          .buttonStyle(QuietButtonStyle())
      }
      Text(model.rulebook.disclaimer.text(model.language))
        .font(.footnote)
        .foregroundStyle(Theme.soft)
      HStack {
        Button(model.s("Erase everything", "모두 지우기")) { confirmErase = true }
          .font(.footnote.weight(.semibold))
          .foregroundStyle(Theme.urgent)
        Spacer()
        #if DEBUG
          // Shown only when asked for, so it stays out of recordings.
          if model.arguments.contains("-debugTools") {
            Button("Eval") { model.path.append(.eval) }
              .font(.footnote)
              .foregroundStyle(Theme.soft)
          }
        #endif
      }
    }
    .padding(.top, 4)
  }
}
