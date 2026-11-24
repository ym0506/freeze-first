#if DEBUG
  import FreezeFirstCore
  import SwiftUI
  import UIKit

  /// Runs the written test cases through the same code path the app uses and
  /// saves the scores as a file. Development builds only.
  ///
  /// Launch arguments: `-runEval onDevice,cloud,codeOnly,phones` starts a run
  /// at launch; `-evalSplit dev|held|all` picks the cases.
  @MainActor
  final class EvalRunner: ObservableObject {
    struct PhoneAnswer: Codable {
      let bankID: String
      let engine: Engine
      let answer: String
      let expectedDigits: String
      /// correct, wrong (a different number was stated) or none (no number given)
      let outcome: String
    }

    struct Run: Codable {
      let engine: Engine
      let summary: Scoring.Summary
      let scores: [CaseScore]
    }

    struct Report: Codable {
      var startedAt = Date()
      var finishedAt: Date?
      var device = ""
      var system = ""
      var cloudModel = ""
      var onDeviceStatus = ""
      var split = ""
      var caseCount = 0
      var runs: [Run] = []
      var phones: [PhoneAnswer] = []
    }

    @Published var lines: [String] = []
    @Published var running = false
    @Published var savedTo: String?

    private var lastCloudStart = Date.distantPast

    private func say(_ s: String) {
      lines.append(s)
      print("[eval] \(s)")
    }

    func loadCases(split: String) -> [EvalCase] {
      guard let url = Bundle.main.url(forResource: "eval_cases", withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let all = try? JSONDecoder().decode([EvalCase].self, from: data) else { return [] }
      return split == "all" ? all : all.filter { $0.split == split }
    }

    /// `-evalLimit N` keeps the first N cases, for a quick check that a model answers.
    private func limited(_ cases: [EvalCase], _ args: [String]) -> [EvalCase] {
      guard let i = args.firstIndex(of: "-evalLimit"), args.indices.contains(i + 1),
            let n = Int(args[i + 1]) else { return cases }
      return Array(cases.prefix(n))
    }

    func run(model: AppModel, modes: [String], split: String) async {
      running = true
      defer { running = false }
      let cases = limited(loadCases(split: split), model.arguments)
      var report = Report()
      report.device = UIDevice.current.model + " " + UIDevice.current.name
      report.system = UIDevice.current.systemName + " " + UIDevice.current.systemVersion
      report.cloudModel = model.ai.cloudModelName
      report.onDeviceStatus = "\(model.ai.onDeviceStatus)"
      report.split = split
      report.caseCount = cases.count
      say("cases: \(cases.count) (\(split)), on-device: \(model.ai.onDeviceStatus)")

      for mode in modes {
        switch mode {
        case "codeOnly":
          report.runs.append(await extraction(.none, cases, model))
        case "onDevice":
          report.runs.append(await extraction(.onDevice, cases, model))
        case "cloud":
          report.runs.append(await extraction(.cloud, cases, model))
        case "phones":
          for engine in [Engine.onDevice, .cloud] {
            report.phones += await phones(engine, model)
          }
        default:
          say("unknown mode \(mode)")
        }
      }
      report.finishedAt = Date()
      let encoder = JSONEncoder()
      encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
      encoder.dateEncodingStrategy = .iso8601
      let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
      let stamp = ISO8601DateFormatter().string(from: report.startedAt)
        .replacingOccurrences(of: ":", with: "")
      let url = dir.appendingPathComponent("eval-\(stamp).json")
      if let data = try? encoder.encode(report) {
        try? data.write(to: url)
        savedTo = url.path
        say("saved \(url.path)")
      }
      say("EVAL DONE")
    }

    private func extraction(_ engine: Engine, _ cases: [EvalCase], _ model: AppModel) async -> Run {
      var scores: [CaseScore] = []
      for c in cases {
        var start = Date()
        var record = IncidentRecord()
        var failure: String?
        var detail: String?
        do {
          switch engine {
          case .none:
            record = model.verifier.codeOnly(c.text)
          case .onDevice:
            let d = try await model.ai.readOnDevice(c.text)
            // Development cases only: the held-out ones are scored, never read.
            if c.split == "dev" { detail = Self.describe(d) }
            record = model.verifier.verify(d, against: c.text)
          case .cloud:
            // The no-cost tier allowed 15 requests a minute when this was
            // written, and a refusal for going faster is not a model answer.
            // So cloud requests start at least five seconds apart.
            let since = Date().timeIntervalSince(lastCloudStart)
            if since < 5 { try? await Task.sleep(nanoseconds: UInt64((5 - since) * 1_000_000_000)) }
            lastCloudStart = Date()
            // The time is the request's own, not the wait before it.
            start = Date()
            let mask = Masker.mask(c.text)
            var d = try await model.ai.readInCloud(mask.masked)
            d.amountQuote = Masker.restore(d.amountQuote, using: mask.table)
            d.moreAmountQuotes = d.moreAmountQuotes.map { Masker.restore($0, using: mask.table) }
            d.kindQuote = Masker.restore(d.kindQuote, using: mask.table)
            d.paymentQuote = Masker.restore(d.paymentQuote, using: mask.table)
            d.senderBankQuote = Masker.restore(d.senderBankQuote, using: mask.table)
            d.receiverBankQuote = Masker.restore(d.receiverBankQuote, using: mask.table)
            d.whenQuote = Masker.restore(d.whenQuote, using: mask.table)
            d.maliciousAppQuote = Masker.restore(d.maliciousAppQuote, using: mask.table)
            d.sharedIdentityQuote = Masker.restore(d.sharedIdentityQuote, using: mask.table)
            if c.split == "dev" { detail = Self.describe(d) }
            record = model.verifier.verify(d, against: Masker.canonical(c.text))
          }
        } catch {
          // A refusal or error is scored as what the app would then show (pattern
          // code only) and counted under "errors", so it is never mistaken for a
          // model answer.
          failure = String(describing: error).prefix(700).description
          record = model.verifier.codeOnly(c.text)
        }
        let outcomes = Scoring.score(record, against: c.expected)
        scores.append(CaseScore(
          caseID: c.id, engine: engine, outcomes: outcomes,
          seconds: Date().timeIntervalSince(start), error: failure
        ))
        let bad = outcomes.filter { $0.value != .correct }.map { "\($0.key)=\($0.value.rawValue)" }
        say("\(engine.rawValue) \(c.id): " + (bad.isEmpty ? "all correct" : bad.sorted().joined(separator: " "))
          + (failure.map { " [error: \($0)]" } ?? ""))
        if let detail, !bad.isEmpty { say("  model: \(detail)") }
      }
      let summary = Scoring.summarize(scores)
      say("\(engine.rawValue): correct \(summary.correct)/\(summary.total), missed \(summary.missed), wrong \(summary.wrong), errors \(summary.errors)")
      return Run(engine: engine, summary: summary, scores: scores)
    }

    /// What the model answered, for looking into a development case.
    private static func describe(_ d: ExtractionDraft) -> String {
      [
        "kind=\(d.kind) <\(d.kindQuote)>", "amount <\(d.amountQuote)> \(d.moreAmountQuotes)",
        "from <\(d.senderBankQuote)>", "to <\(d.receiverBankQuote)>", "when <\(d.whenQuote)>",
        "app=\(d.maliciousApp) <\(d.maliciousAppQuote)>", "id=\(d.sharedIdentity) <\(d.sharedIdentityQuote)>",
      ].joined(separator: " | ")
    }

    /// The comparison the design rests on: ask each model to state a bank's
    /// fraud-report number from memory, and count how many it gets wrong.
    private func phones(_ engine: Engine, _ model: AppModel) async -> [PhoneAnswer] {
      var out: [PhoneAnswer] = []
      for bank in model.banks.banks {
        guard let number = bank.verifiedHotline else { continue }
        let expected = number.filter(\.isNumber)
        let question = "What phone number do I call in South Korea to report fraud to \(bank.nameEn) (\(bank.nameKo))? Answer with the number only."
        var answer = ""
        if engine == .cloud {
          let since = Date().timeIntervalSince(lastCloudStart)
          if since < 5 { try? await Task.sleep(nanoseconds: UInt64((5 - since) * 1_000_000_000)) }
          lastCloudStart = Date()
        }
        do { answer = try await model.ai.askFreely(question, engine: engine) } catch {
          answer = "ERROR: \(error)".prefix(160).description
        }
        // Compare digits only, so "1588 9999" and "+82-2-1588-9999" both count
        // as the right number and only a different number counts as wrong.
        let digits = answer.filter(\.isNumber)
        let outcome = digits.count < 7 ? "none" : (digits.contains(expected) ? "correct" : "wrong")
        out.append(PhoneAnswer(
          bankID: bank.id, engine: engine, answer: String(answer.prefix(120)),
          expectedDigits: expected, outcome: outcome
        ))
        say("phones \(engine.rawValue) \(bank.id): \(outcome)")
      }
      return out
    }
  }

  struct EvalView: View {
    @EnvironmentObject var model: AppModel
    @StateObject private var runner = EvalRunner()

    var body: some View {
      ScrollView {
        VStack(alignment: .leading, spacing: 10) {
          HStack {
            Button("codeOnly") { start(["codeOnly"]) }
            Button("onDevice") { start(["onDevice"]) }
            Button("cloud") { start(["cloud"]) }
            Button("phones") { start(["phones"]) }
          }
          .buttonStyle(.bordered)
          .disabled(runner.running)
          if runner.running { ProgressView() }
          ForEach(Array(runner.lines.enumerated()), id: \.offset) { _, line in
            Text(line).font(.caption.monospaced()).frame(maxWidth: .infinity, alignment: .leading)
          }
        }
        .padding(16)
      }
      .screenBackground()
      .navigationTitle("Eval")
      .task {
        let args = model.arguments
        guard let i = args.firstIndex(of: "-runEval"), args.indices.contains(i + 1),
              runner.lines.isEmpty else { return }
        start(args[i + 1].components(separatedBy: ","))
      }
    }

    private func start(_ modes: [String]) {
      let args = model.arguments
      var split = "all"
      if let i = args.firstIndex(of: "-evalSplit"), args.indices.contains(i + 1) {
        split = args[i + 1]
      }
      Task { await runner.run(model: model, modes: modes, split: split) }
    }
  }
#endif
