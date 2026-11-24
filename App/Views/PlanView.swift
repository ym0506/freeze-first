import FreezeFirstCore
import SwiftUI

/// The ordered steps. Every phone number and deadline here comes from the
/// rulebook and the bank table; none of it was written by a model.
struct PlanView: View {
  @EnvironmentObject var model: AppModel

  var body: some View {
    let steps = model.plannedSteps()
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        if let minutes = model.record.minutesSinceTransfer.value, let read = model.readAt {
          TimelineView(.periodic(from: .now, by: 30)) { context in
            let elapsed = minutes + max(0, Int(context.date.timeIntervalSince(read) / 60))
            HStack(alignment: .firstTextBaseline, spacing: 8) {
              Text("\(elapsed)")
                .font(.system(size: 44, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.urgent)
              Text(model.s("minutes since the money was sent", "분 지남(돈을 보낸 뒤)"))
                .font(.subheadline)
                .foregroundStyle(Theme.soft)
            }
            .accessibilityElement(children: .combine)
          }
        }
        Text(model.s(
          "Do these in order. Numbers and deadlines come from official sources listed under each step.",
          "위에서부터 차례로 하세요. 번호와 기한은 각 단계 아래에 적힌 공식 출처에서 가져왔습니다."
        ))
        .font(.subheadline)
        .foregroundStyle(Theme.soft)

        ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
          StepCard(number: index + 1, step: step)
        }

        Button(model.s("Draft my written statement", "경위서 초안 만들기")) {
          model.path.append(.statement)
        }
        .buttonStyle(PrimaryButtonStyle())
        .accessibilityIdentifier("statementButton")

        Text(model.rulebook.disclaimer.text(model.language))
          .font(.footnote)
          .foregroundStyle(Theme.soft)
      }
      .padding(16)
    }
    .screenBackground()
    .navigationTitle(model.s("Your steps", "내 순서"))
    .navigationBarTitleDisplayMode(.inline)
  }
}

struct StepCard: View {
  @EnvironmentObject var model: AppModel
  let number: Int
  let step: PlannedStep
  @State private var showSources = false
  @State private var expanded = false

  /// The first official sentence behind this step, if it has one.
  private var explainable: RuleSource? {
    step.sources.first { !$0.quote.isEmpty }
  }

  private var done: Bool { model.doneSteps.contains(step.id) }

  var body: some View {
    Card {
      HStack(alignment: .top, spacing: 12) {
        Text("\(number)")
          .font(.headline.monospacedDigit())
          .frame(width: 32, height: 32)
          .foregroundStyle(done ? Theme.card : Theme.ink)
          .background(done ? Theme.device : Theme.line.opacity(0.6), in: Circle())
        VStack(alignment: .leading, spacing: 6) {
          Text(step.title).font(.headline).foregroundStyle(Theme.ink)
          // Short first, so the number to call is on screen without scrolling.
          Text(step.body).font(.subheadline).foregroundStyle(Theme.ink.opacity(0.85))
            .lineLimit(expanded ? nil : 3)
          Button(expanded ? model.s("Less", "접기") : model.s("More", "더 보기")) {
            withAnimation(.snappy) { expanded.toggle() }
          }
          .font(.footnote.weight(.semibold))
          .foregroundStyle(Theme.soft)
        }
      }

      if !step.calls.isEmpty, model.record.maliciousApp.value == .yes {
        Label(model.s(
          "If this is the phone their app was installed on, do not call from it. Use another phone.",
          "이 폰이 상대의 앱을 깐 폰이라면 여기서 전화하지 마세요. 다른 폰을 쓰세요."
        ), systemImage: "exclamationmark.triangle.fill")
          .font(.footnote.weight(.semibold))
          .foregroundStyle(Theme.urgent)
      }
      ForEach(Array(step.calls.enumerated()), id: \.offset) { _, call in
        if let url = URL(string: "tel:" + call.number.filter { $0.isNumber }) {
          Link(destination: url) {
            HStack {
              Image(systemName: "phone.fill")
              VStack(alignment: .leading, spacing: 1) {
                Text(call.number).font(.title3.monospacedDigit().weight(.bold))
                Text(call.label).font(.footnote).multilineTextAlignment(.leading)
              }
              Spacer()
            }
            .padding(12)
            .foregroundStyle(Theme.card)
            .background(Theme.urgent, in: RoundedRectangle(cornerRadius: 12))
          }
          .accessibilityLabel("\(call.label) \(call.number)")
        }
      }
      ForEach(step.missingCalls, id: \.self) { role in
        Label(
          model.s(
            "We have no verified number for \(role). Go back and choose the bank, or use the number on your card or the bank's own app.",
            "\(role)의 확인된 번호가 없습니다. 앞 화면에서 은행을 고르거나, 카드 뒷면이나 은행 앱에 적힌 번호를 쓰세요."
          ),
          systemImage: "questionmark.circle"
        )
        .font(.footnote)
        .foregroundStyle(Theme.soft)
      }

      if let source = explainable { PlainWordsView(source: source) }

      if let script = step.script { ScriptBlock(script: script) }

      if let deadline = step.deadline, let label = step.deadlineLabel {
        VStack(alignment: .leading, spacing: 4) {
          Label {
            Text(label + " " + Self.seoulDay(deadline, language: model.language))
              .font(.subheadline.weight(.semibold))
          } icon: {
            Image(systemName: "calendar.badge.clock")
          }
          .foregroundStyle(Theme.urgent)
          Text(model.freezeRequestedAt != nil
            ? model.s("Counted from when you marked the phone request as done, in Korean time.",
                      "전화 신청을 완료로 표시한 때부터, 한국 시간으로 셌습니다.")
            : model.s("Counted from today because the phone request is not marked as done yet. Mark it when you have called, and confirm the date with the bank.",
                      "전화 신청이 아직 완료로 표시되지 않아 오늘부터 셌습니다. 전화한 뒤 완료로 표시하고, 날짜는 은행에 확인하세요."))
            .font(.footnote)
            .foregroundStyle(Theme.soft)
        }
      }

      ForEach(step.links, id: \.url) { link in
        if let url = URL(string: link.url) {
          Link(destination: url) {
            Label(link.label.text(model.language), systemImage: "arrow.up.right.square")
              .font(.subheadline.weight(.semibold))
          }
          .foregroundStyle(Theme.cloud)
        }
      }

      // The public lane: official wording only, so Firebase AI Logic's hybrid
      // model may answer on the phone or fall back to the cloud by itself.
      if let source = explainable, model.onDeviceStatus != .notConfigured,
         model.explanations[source.id] == nil || model.explanations[source.id]?.failed != nil {
        Button {
          Task { await model.explain(source) }
        } label: {
          VStack(alignment: .leading, spacing: 2) {
            Label(model.s("Put the official wording in plain words", "공식 문장을 쉬운 말로 풀기"),
                  systemImage: "sparkles")
              .font(.subheadline.weight(.semibold))
              .foregroundStyle(Theme.ink)
            Text(model.s("Hybrid: this iPhone first, the cloud if it cannot. Only the official sentence is used.",
                         "하이브리드: 이 아이폰이 먼저, 안 되면 클라우드. 공식 문장만 씁니다."))
              .font(.caption)
              .foregroundStyle(Theme.soft)
              .multilineTextAlignment(.leading)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(10)
          .background(Theme.line.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
        }
        .accessibilityIdentifier("plainWords-\(step.id)")
      }

      HStack {
        Button {
          model.toggleDone(step.id)
        } label: {
          Label(done ? model.s("Done", "완료") : model.s("Mark as done", "완료로 표시"),
                systemImage: done ? "checkmark.circle.fill" : "circle")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(done ? Theme.device : Theme.ink)
        }
        Spacer()
        Button {
          withAnimation(.snappy) { showSources.toggle() }
        } label: {
          Label(model.s("Source", "출처"), systemImage: showSources ? "chevron.up" : "chevron.down")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.soft)
        }
      }

      if showSources {
        ForEach(step.sources) { source in
          SourceBlock(source: source, inlineElsewhere: source.id == explainable?.id)
        }
      }
    }
    .accessibilityIdentifier("step-\(step.id)")
    .task {
      // The official sentences are in Korean. In English, the one behind the
      // urgent call is put in plain English without being asked for, through the
      // hybrid model: official wording only, nothing the person wrote.
      if model.language == .en, step.id.hasPrefix("freeze-call"), let source = explainable,
         model.explanations[source.id] == nil, model.onDeviceStatus != .notConfigured {
        await model.explain(source)
      }
    }
  }
}

extension StepCard {
  /// Deadlines are Korean dates, whatever time zone the phone is in.
  static func seoulDay(_ date: Date, language: AppLanguage) -> String {
    let f = DateFormatter()
    f.timeZone = TimeZone(identifier: "Asia/Seoul")
    f.locale = Locale(identifier: language == .ko ? "ko_KR" : "en_US")
    f.dateFormat = language == .ko ? "yyyy년 M월 d일 EEEE" : "EEEE, d MMMM yyyy"
    return f.string(from: date)
  }
}

/// What to say on the phone, large enough to hold up to a bank teller.
struct ScriptBlock: View {
  @EnvironmentObject var model: AppModel
  let script: CallScript

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      SectionTitle(text: model.s("Say this, or show this screen", "이렇게 말하거나 화면을 보여 주세요"))
      Text(script.korean)
        .font(.title3.weight(.semibold))
        .foregroundStyle(Theme.ink)
        .textSelection(.enabled)
        .accessibilityIdentifier("scriptKorean")
      if model.language == .en {
        Text(script.english).font(.subheadline).foregroundStyle(Theme.soft)
      }
      if !script.gaps.isEmpty {
        Text(model.s("Parts in brackets are missing. Fill them in on the previous screen if you can.",
                     "괄호 부분은 빠진 내용입니다. 알면 앞 화면에서 채워 주세요."))
          .font(.footnote)
          .foregroundStyle(Theme.urgent)
      }
      Label(model.s("Built from a fixed template and your confirmed facts. No model wrote this.",
                    "정해진 틀에 확인한 사실만 넣었습니다. 모델이 쓴 글이 아닙니다."),
            systemImage: "checkmark.shield")
        .font(.footnote)
        .foregroundStyle(Theme.device)
    }
    .padding(14)
    .background(Theme.paper, in: RoundedRectangle(cornerRadius: 12))
  }
}

/// The official wording behind a step, and an optional plain-words version.
/// This is the public lane: the text holds no personal data, so Firebase AI
/// Logic's hybrid model may answer on the device or fall back to the cloud.
struct SourceBlock: View {
  @EnvironmentObject var model: AppModel
  let source: RuleSource
  /// True when the step card already shows this source's plain-words rewrite.
  var inlineElsewhere = false

  var body: some View {
    let explanation = model.explanations[source.id]
    VStack(alignment: .leading, spacing: 8) {
      Text(source.title).font(.footnote.weight(.bold)).foregroundStyle(Theme.ink)
      if !source.quote.isEmpty {
        Text("“\(source.quote)”").font(.footnote).foregroundStyle(Theme.ink.opacity(0.85))
      }
      HStack(spacing: 8) {
        Text(statusText).font(.caption2.weight(.semibold)).foregroundStyle(statusColor)
        Text(model.s("checked ", "확인일 ") + source.verifiedOn)
          .font(.caption2).foregroundStyle(Theme.soft)
      }
      if let url = URL(string: source.url) {
        Link(model.s("Open the official page", "공식 페이지 열기"), destination: url)
          .font(.footnote.weight(.semibold))
          .foregroundStyle(Theme.cloud)
      }

      if !source.quote.isEmpty && model.onDeviceStatus != .notConfigured && !inlineElsewhere {
        if explanation == nil || explanation?.failed != nil {
          Button(model.s("Put this in plain words", "쉬운 말로 풀어 보기")) {
            Task { await model.explain(source) }
          }
          .font(.footnote.weight(.semibold))
          .foregroundStyle(Theme.ink)
        }
        PlainWordsView(source: source)
      }
    }
    .padding(12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Theme.line.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
  }

  private var statusText: String {
    switch source.status {
    case "official": return model.s("Official text", "공식 원문")
    case "mirror": return model.s("Copy of official text", "공식 원문 사본")
    default: return model.s("Secondary source", "2차 자료")
    }
  }

  private var statusColor: Color {
    source.status == "official" ? Theme.device : Theme.urgent
  }
}

/// A plain-words rewrite of one official sentence, with the model that gave it.
/// Public lane: Firebase AI Logic's hybrid model, on-device first, then cloud.
struct PlainWordsView: View {
  @EnvironmentObject var model: AppModel
  let source: RuleSource

  var body: some View {
    if let e = model.explanations[source.id] {
      VStack(alignment: .leading, spacing: 6) {
        if e.loading {
          HStack(spacing: 8) {
            ProgressView()
            Text(model.s("Putting the official sentence in plain words: this iPhone first, the cloud if it cannot.",
                         "공식 문장을 쉬운 말로 푸는 중: 이 아이폰이 먼저, 안 되면 클라우드."))
              .font(.caption).foregroundStyle(Theme.soft)
          }
        } else if let text = e.text {
          EngineBadge(engine: e.engine)
          Text(e.fellBack
            ? model.s("This iPhone was tried first and could not answer, so Firebase AI Logic passed the official sentence to the cloud model.",
                      "이 아이폰이 먼저 시도했으나 답하지 못해, Firebase AI Logic이 공식 문장을 클라우드 모델로 넘겼습니다.")
            : e.engine == .onDevice
              ? model.s("Answered on this iPhone. Nothing was sent.", "이 아이폰에서 답했습니다. 보낸 것이 없습니다.")
              : model.s("The cloud model answered.", "클라우드 모델이 답했습니다."))
            .font(.footnote.weight(.semibold))
            .foregroundStyle(e.engine == .onDevice ? Theme.device : Theme.cloud)
          Text(text).font(.subheadline).foregroundStyle(Theme.ink)
          Text(model.s("A model rewrote the official sentence \"\(source.title)\". No personal data was in the request. Its digits and the names of public bodies were checked against the original; numbers written as words were not.",
                       "모델이 공식 문장(\(source.title))을 풀어 쓴 것입니다. 요청에 개인 정보는 없었습니다. 아라비아 숫자와 기관 이름은 원문과 대조했고, 글자로 쓴 수는 대조하지 않았습니다."))
            .font(.caption2).foregroundStyle(Theme.soft)
        } else if !e.rejected.isEmpty {
          EngineBadge(engine: e.engine)
          Text(e.engine == .onDevice
            ? model.s("Answered on this iPhone. Nothing was sent.", "이 아이폰에서 답했습니다. 보낸 것이 없습니다.")
            : model.s("The cloud model answered.", "클라우드 모델이 답했습니다."))
            .font(.footnote.weight(.semibold))
            .foregroundStyle(e.engine == .onDevice ? Theme.device : Theme.cloud)
          Text(model.s("The rewrite named numbers or public bodies that are not in the official text (\(e.rejected.joined(separator: ", "))), so it is not shown. Use the official sentence under Source.",
                       "풀어 쓴 글에 원문에 없는 숫자나 기관(\(e.rejected.joined(separator: ", ")))이 들어가 보여 드리지 않습니다. 출처의 공식 문장을 보세요."))
            .font(.footnote).foregroundStyle(Theme.urgent)
        } else if let failed = e.failed {
          Text(failed).font(.caption).foregroundStyle(Theme.urgent)
        }
      }
      .padding(10)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Theme.cloud.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
      .accessibilityIdentifier("plainWordsResult")
    }
  }
}
