import FreezeFirstCore
import SwiftUI

enum Theme {
  private static func dynamic(_ light: UIColor, _ dark: UIColor) -> Color {
    Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
  }

  static let paper = dynamic(
    UIColor(red: 0.96, green: 0.95, blue: 0.93, alpha: 1),
    UIColor(red: 0.07, green: 0.08, blue: 0.10, alpha: 1)
  )
  static let card = dynamic(.white, UIColor(red: 0.12, green: 0.13, blue: 0.16, alpha: 1))
  static let ink = dynamic(
    UIColor(red: 0.08, green: 0.10, blue: 0.15, alpha: 1),
    UIColor(red: 0.94, green: 0.94, blue: 0.92, alpha: 1)
  )
  static let soft = dynamic(
    UIColor(red: 0.36, green: 0.39, blue: 0.45, alpha: 1),
    UIColor(red: 0.66, green: 0.68, blue: 0.72, alpha: 1)
  )
  /// The device lane.
  static let device = dynamic(
    UIColor(red: 0.04, green: 0.42, blue: 0.33, alpha: 1),
    UIColor(red: 0.36, green: 0.82, blue: 0.68, alpha: 1)
  )
  /// The cloud lane.
  static let cloud = dynamic(
    UIColor(red: 0.13, green: 0.33, blue: 0.75, alpha: 1),
    UIColor(red: 0.55, green: 0.71, blue: 1.0, alpha: 1)
  )
  static let urgent = dynamic(
    UIColor(red: 0.72, green: 0.20, blue: 0.08, alpha: 1),
    UIColor(red: 1.0, green: 0.55, blue: 0.40, alpha: 1)
  )
  static let line = dynamic(
    UIColor(red: 0.86, green: 0.85, blue: 0.82, alpha: 1),
    UIColor(red: 0.22, green: 0.23, blue: 0.27, alpha: 1)
  )
}

struct Card<Content: View>: View {
  @ViewBuilder var content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: 12) { content }
      .padding(16)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.line, lineWidth: 1)
      )
  }
}

/// Says which model produced what is on screen. Shown next to every model result.
struct EngineBadge: View {
  @EnvironmentObject var model: AppModel
  let engine: Engine

  var body: some View {
    let (icon, text, color): (String, String, Color) = {
      switch engine {
      case .onDevice:
        return ("iphone", model.s("On this iPhone", "이 아이폰에서 처리"), Theme.device)
      case .cloud:
        return ("cloud", model.s("Cloud (Gemini)", "클라우드(Gemini)"), Theme.cloud)
      case .none:
        return ("number", model.s("No model: pattern only", "모델 없음: 패턴만"), Theme.soft)
      }
    }()
    Label(text, systemImage: icon)
      .font(.footnote.weight(.semibold))
      .foregroundStyle(color)
      .padding(.horizontal, 10)
      .padding(.vertical, 6)
      .background(color.opacity(0.12), in: Capsule())
      .accessibilityLabel(text)
  }
}

struct PrimaryButtonStyle: ButtonStyle {
  var color: Color = Theme.ink

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.headline)
      .frame(maxWidth: .infinity, minHeight: 52)
      .foregroundStyle(Theme.card)
      .background(color.opacity(configuration.isPressed ? 0.8 : 1),
                  in: RoundedRectangle(cornerRadius: 14, style: .continuous))
  }
}

struct QuietButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.subheadline.weight(.semibold))
      .frame(maxWidth: .infinity, minHeight: 46)
      .foregroundStyle(Theme.ink)
      .background(Theme.line.opacity(configuration.isPressed ? 0.8 : 0.5),
                  in: RoundedRectangle(cornerRadius: 12, style: .continuous))
  }
}

struct SectionTitle: View {
  let text: String

  var body: some View {
    Text(text)
      .font(.caption.weight(.bold))
      .textCase(.uppercase)
      .tracking(0.8)
      .foregroundStyle(Theme.soft)
  }
}

extension View {
  func screenBackground() -> some View {
    background(Theme.paper.ignoresSafeArea())
  }
}
