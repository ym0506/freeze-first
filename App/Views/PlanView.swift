import FreezeFirstCore
import SwiftUI

/// The ordered steps. Every phone number and deadline here comes from the
/// rulebook and the bank table; none of it was written by a model.
struct PlanView: View {
  @EnvironmentObject var model: AppModel

  var body: some View {
    let steps = model.plannedSteps
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        if let minutes = model.record.minutesSinceTransfer.value, let made = model.planMadeAt {
          TimelineView(.periodic(from: .now, by: 30)) { context in
            let elapsed = minutes + Int(context.date.timeIntervalSince(made) / 60)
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
          Text(step.body).font(.subheadline).foregroundStyle(Theme.ink.opacity(0.85))
        }
      }

      ForEach(step.calls, id: \.number) { call in
        if let url = URL(string: "tel:" + call.number.filter { $0.isNumber }) {
          Link(destination: url) {
            HStack {
              Image(systemName: "phone.fill")
              VStack(alignment: .leading, spacing: 1) {
                Text(call.number).font(.title3.monospacedDigit().weight(.bold))
                Text(call.label).font(.footnote)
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

      if let script = step.script { ScriptBlock(script: script) }

      if let deadline = step.deadline, let label = step.deadlineLabel {
        Label {
          Text(label + " " + deadline.formatted(
            .dateTime.year().month().day().weekday(.wide)
              .locale(Locale(identifier: model.language == .ko ? "ko_KR" : "en_US"))
          ))
          .font(.subheadline.weight(.semibold))
        } icon: {
          Image(systemName: "calendar.badge.clock")
        }
        .foregroundStyle(Theme.urgent)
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
        ForEach(step.sources) { SourceBlock(source: $0) }
      }
    }
    .accessibilityIdentifier("step-\(step.id)")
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

      if !source.quote.isEmpty && model.ai.onDeviceStatus != .notConfigured {
        if let e = explanation, e.loading {
          ProgressView()
        } else if let e = explanation, let text = e.text {
          VStack(alignment: .leading, spacing: 6) {
            EngineBadge(engine: e.engine)
            Text(text).font(.subheadline).foregroundStyle(Theme.ink)
            Text(model.s("A model rewrote the official text above. No personal data was in the request. Every number was checked against the original.",
                         "모델이 위 공식 문장을 풀어 쓴 것입니다. 요청에 개인 정보는 없었습니다. 숫자는 모두 원문과 대조했습니다."))
              .font(.caption2).foregroundStyle(Theme.soft)
          }
        } else if let e = explanation, !e.rejected.isEmpty {
          Text(model.s("The rewrite added numbers that are not in the official text (\(e.rejected.joined(separator: ", "))), so it is not shown.",
                       "풀어 쓴 글에 원문에 없는 숫자(\(e.rejected.joined(separator: ", ")))가 들어가 보여 드리지 않습니다."))
            .font(.footnote).foregroundStyle(Theme.urgent)
        } else {
          if let failed = explanation?.failed {
            Text(failed).font(.caption2).foregroundStyle(Theme.urgent)
          }
          Button(model.s("Put this in plain words", "쉬운 말로 풀어 보기")) {
            Task { await model.explain(source) }
          }
          .font(.footnote.weight(.semibold))
          .foregroundStyle(Theme.ink)
        }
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
