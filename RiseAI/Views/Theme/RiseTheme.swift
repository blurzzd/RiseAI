import SwiftUI
import UIKit

enum RiseTheme {
    static let sunriseStart = Color(red: 1.0, green: 0.42, blue: 0.21)
    static let sunriseEnd = Color(red: 1.0, green: 0.71, blue: 0.15)
    static let dawnRose = Color(red: 0.96, green: 0.34, blue: 0.42)
    static let verifiedGreen = Color(red: 0.06, green: 0.73, blue: 0.51)
    static let alertRed = Color(red: 0.94, green: 0.27, blue: 0.27)
    static let skyBlue = Color(red: 0.22, green: 0.62, blue: 0.98)

    static var sunriseGradient: LinearGradient {
        LinearGradient(
            colors: [sunriseStart, sunriseEnd],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static var activeAlarmGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 0.10, green: 0.08, blue: 0.18),
                Color(red: 0.24, green: 0.11, blue: 0.16),
                Color(red: 0.08, green: 0.09, blue: 0.15)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static var background: Color {
        Color(UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 0.043, green: 0.055, blue: 0.090, alpha: 1.0)
                : UIColor(red: 0.965, green: 0.957, blue: 0.941, alpha: 1.0)
        })
    }

    static var surface: Color {
        Color(UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 0.086, green: 0.106, blue: 0.165, alpha: 1.0)
                : UIColor.white
        })
    }

    static var elevatedSurface: Color {
        Color(UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 0.125, green: 0.153, blue: 0.227, alpha: 1.0)
                : UIColor(red: 0.985, green: 0.980, blue: 0.972, alpha: 1.0)
        })
    }

    static var hairlineBorder: Color {
        Color(UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor.white.withAlphaComponent(0.09)
                : UIColor.black.withAlphaComponent(0.07)
        })
    }
}

struct RiseCardModifier: ViewModifier {
    var padding: CGFloat = 18

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(RiseTheme.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(RiseTheme.hairlineBorder, lineWidth: 1)
                    )
                    .shadow(color: Color.black.opacity(0.06), radius: 14, x: 0, y: 6)
            )
    }
}

struct PrimarySunriseButtonStyle: ButtonStyle {
    var isDisabled: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .padding(.horizontal, 20)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isDisabled ? AnyShapeStyle(Color.gray.opacity(0.4)) : AnyShapeStyle(RiseTheme.sunriseGradient))
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .opacity(configuration.isPressed ? 0.92 : 1.0)
            .animation(.spring(response: 0.25, dampingFraction: 0.75), value: configuration.isPressed)
    }
}

struct SecondaryGlassButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .padding(.horizontal, 18)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(RiseTheme.elevatedSurface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(RiseTheme.hairlineBorder, lineWidth: 1)
                    )
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.spring(response: 0.25, dampingFraction: 0.75), value: configuration.isPressed)
    }
}

extension View {
    func riseCard(padding: CGFloat = 18) -> some View {
        modifier(RiseCardModifier(padding: padding))
    }
}

struct MissionBadgeView: View {
    let mission: MissionConfiguration

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: mission.type.systemImage)
                .font(.caption.weight(.semibold))
            Text(mission.type.title)
                .font(.caption.weight(.semibold))
            if mission.requiresGeminiAI {
                Text("AI")
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(RiseTheme.sunriseStart.opacity(0.2)))
            }
        }
        .foregroundStyle(RiseTheme.sunriseStart)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill(RiseTheme.sunriseStart.opacity(0.12))
        )
    }
}
