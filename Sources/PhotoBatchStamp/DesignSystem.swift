import PhotoBatchCore
import SwiftUI

/// Cohesive futuristic darkroom & studio design tokens and fluid UI components.
enum StudioTheme {
    static let amberGlow = Color(red: 0.98, green: 0.67, blue: 0.25)
    static let cyanPulse = Color(red: 0.26, green: 0.78, blue: 0.96)
    static let fujiEmerald = Color(red: 0.22, green: 0.78, blue: 0.58)
    static let studioCanvasDark = Color(red: 0.055, green: 0.06, blue: 0.08)
    static let studioPanelDark = Color(red: 0.085, green: 0.092, blue: 0.118)
    static let studioCardDark = Color(red: 0.12, green: 0.132, blue: 0.172)

    static let fluidSpring = Animation.spring(response: 0.32, dampingFraction: 0.84)
    static let quickSpring = Animation.spring(response: 0.22, dampingFraction: 0.86)
}

/// Sleek frosted glass container card used across inspectors and floating docks.
struct GlassCard<Content: View>: View {
    var darkroomStyled: Bool = false
    var padding: CGFloat = 12
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            content()
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if darkroomStyled {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(StudioTheme.studioCardDark.opacity(0.88))
            } else {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.regularMaterial)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(darkroomStyled ? 0.14 : 0.22),
                            Color.white.opacity(0.04)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
    }
}

/// Animated sliding pill switcher with matchedGeometryEffect for fluid mode transitions.
struct FluidSegmentedSwitch<T: Hashable>: View {
    let options: [(value: T, title: String, icon: String?)]
    @Binding var selection: T
    var accent: Color = StudioTheme.amberGlow
    @Namespace private var pillNamespace

    var body: some View {
        HStack(spacing: 3) {
            ForEach(options, id: \.value) { option in
                let isSelected = selection == option.value
                Button {
                    withAnimation(StudioTheme.fluidSpring) {
                        selection = option.value
                    }
                } label: {
                    HStack(spacing: 5) {
                        if let icon = option.icon {
                            Image(systemName: icon)
                                .font(.system(size: 11, weight: .semibold))
                        }
                        Text(option.title)
                            .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                            .lineLimit(1)
                    }
                    .foregroundStyle(isSelected ? Color.black.opacity(0.92) : Color.primary.opacity(0.78))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5.5)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [accent, accent.opacity(0.82)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .shadow(color: accent.opacity(0.35), radius: 6, x: 0, y: 2)
                                .matchedGeometryEffect(id: "ActivePill", in: pillNamespace)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Color.primary.opacity(0.09), in: Capsule())
        .overlay(
            Capsule().stroke(Color.primary.opacity(0.10), lineWidth: 0.75)
        )
    }
}

/// Interactive floating dock action button with crisp icon + readable short label.
struct DockActionButton: View {
    let icon: String
    let label: String
    var isActive: Bool = false
    var accent: Color = StudioTheme.amberGlow
    var isDisabled: Bool = false
    var helpText: String = ""
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                Text(label)
                    .font(.system(size: 11.5, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(
                isDisabled
                    ? Color.secondary.opacity(0.45)
                    : (isActive ? Color.black.opacity(0.92) : Color.primary.opacity(0.92))
            )
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background {
                if isActive {
                    Capsule().fill(accent)
                } else if isHovered && !isDisabled {
                    Capsule().fill(Color.primary.opacity(0.12))
                } else {
                    Capsule().fill(Color.clear)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isHovered = hovering
            }
        }
        .help(helpText.isEmpty ? label : helpText)
    }
}

/// Modern slider with modified indicator dot, value pill, double-click reset, and optional beginner hint.
struct FluidSlider: View {
    let title: String
    var hint: String? = nil
    var showHint: Bool = false
    @Binding var value: Double
    let range: ClosedRange<Double>
    var resetValue: Double = 0.0
    var accent: Color = StudioTheme.amberGlow
    let format: (Double) -> String

    private var isModified: Bool {
        abs(value - resetValue) > 1e-4
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                if isModified {
                    Circle()
                        .fill(accent)
                        .frame(width: 5, height: 5)
                }
                Text(title)
                    .font(.system(size: 11.5, weight: isModified ? .semibold : .regular))
                    .foregroundStyle(isModified ? .primary : .secondary)
                    .onTapGesture(count: 2) {
                        withAnimation(StudioTheme.quickSpring) {
                            value = resetValue
                        }
                    }
                    .help("Double-click to reset \(title)")

                Spacer()

                Text(format(value))
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(isModified ? accent : .secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(
                        (isModified ? accent.opacity(0.14) : Color.primary.opacity(0.06)),
                        in: Capsule()
                    )
                    .onTapGesture(count: 2) {
                        withAnimation(StudioTheme.quickSpring) {
                            value = resetValue
                        }
                    }
            }

            if showHint, let hint, !hint.isEmpty {
                Text(hint)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Slider(value: $value, in: range)
                .controlSize(.small)
                .tint(accent)
        }
    }
}

/// Optional collapsible beginner-friendly helper banner shown when Guide Mode is active.
struct GuideCallout: View {
    let text: String
    var accent: Color = StudioTheme.cyanPulse

    var body: some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "lightbulb.fill")
                .font(.system(size: 10.5))
                .foregroundStyle(accent)
                .padding(.top, 1)
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineSpacing(1.8)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(accent.opacity(0.22), lineWidth: 0.75)
        )
    }
}

/// Visual color-signature swatch pair representing each film stock's look in the film rack.
extension FilmStyleFilter {
    var swatchColors: (Color, Color) {
        switch self {
        case .none:
            return (Color(white: 0.45), Color(white: 0.28))
        case .kodakGold200:
            return (Color(red: 0.98, green: 0.74, blue: 0.28), Color(red: 0.72, green: 0.44, blue: 0.16))
        case .ultramax400:
            return (Color(red: 0.92, green: 0.34, blue: 0.26), Color(red: 0.20, green: 0.48, blue: 0.86))
        case .portra400:
            return (Color(red: 0.96, green: 0.78, blue: 0.64), Color(red: 0.76, green: 0.64, blue: 0.56))
        case .portra800:
            return (Color(red: 0.96, green: 0.66, blue: 0.36), Color(red: 0.28, green: 0.46, blue: 0.52))
        case .triX400:
            return (Color(white: 0.86), Color(white: 0.10))
        case .ektachromeE100:
            return (Color(red: 0.26, green: 0.66, blue: 0.92), Color(red: 0.16, green: 0.44, blue: 0.58))
        case .fujiClassicChrome:
            return (Color(red: 0.42, green: 0.62, blue: 0.68), Color(red: 0.48, green: 0.36, blue: 0.32))
        case .fujiClassicNeg:
            return (Color(red: 0.86, green: 0.54, blue: 0.34), Color(red: 0.18, green: 0.42, blue: 0.38))
        case .fujiVelvia:
            return (Color(red: 0.16, green: 0.76, blue: 0.44), Color(red: 0.90, green: 0.24, blue: 0.34))
        case .fujiProvia:
            return (Color(red: 0.34, green: 0.68, blue: 0.88), Color(red: 0.30, green: 0.72, blue: 0.48))
        case .fujiAstia:
            return (Color(red: 0.98, green: 0.74, blue: 0.68), Color(red: 0.54, green: 0.74, blue: 0.86))
        case .fujiProNegHi:
            return (Color(red: 0.84, green: 0.72, blue: 0.66), Color(red: 0.32, green: 0.34, blue: 0.40))
        case .fujiEterna:
            return (Color(red: 0.38, green: 0.58, blue: 0.58), Color(red: 0.24, green: 0.30, blue: 0.34))
        case .fujiAcros:
            return (Color(white: 0.92), Color(white: 0.18))
        case .fujiNostalgicNeg:
            return (Color(red: 0.95, green: 0.64, blue: 0.28), Color(red: 0.54, green: 0.34, blue: 0.22))
        case .fujiRealaAce:
            return (Color(red: 0.40, green: 0.70, blue: 0.82), Color(red: 0.86, green: 0.48, blue: 0.36))
        case .cinestill800T:
            return (Color(red: 0.16, green: 0.48, blue: 0.68), Color(red: 0.98, green: 0.36, blue: 0.20))
        case .ilfordHP5:
            return (Color(white: 0.74), Color(white: 0.24))
        case .caffenol:
            return (Color(red: 0.82, green: 0.66, blue: 0.48), Color(red: 0.28, green: 0.18, blue: 0.11))
        }
    }
}
