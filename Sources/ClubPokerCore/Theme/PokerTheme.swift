import SwiftUI

public enum PokerColorHex {
    public static let deepBg: UInt32 = 0x071310
    public static let surfaceDark: UInt32 = 0x0E211B
    public static let surfaceElevated: UInt32 = 0x153128
    public static let feltCenter: UInt32 = 0x125A43
    public static let feltEdge: UInt32 = 0x093225
    public static let railWood: UInt32 = 0x2B1D14
    public static let gold: UInt32 = 0xD9B25F
    public static let onGold: UInt32 = 0x1B1405
    public static let emeraldAction: UInt32 = 0x167A52
    public static let crimsonFold: UInt32 = 0xB22A30
    public static let callSlate: UInt32 = 0x2C5E8A
    public static let textPrimary: UInt32 = 0xF3F8F5
    public static let textMuted: UInt32 = 0x9BB8AC
    public static let white: UInt32 = 0xFFFFFF
    public static let signalGood: UInt32 = 0x34D399
    public static let signalFair: UInt32 = 0xFBBF24
    public static let signalPoor: UInt32 = 0xF87171
    public static let errorTint: UInt32 = 0xFFB4AB
}

public enum PokerColorContrast {
    /// Computes WCAG 2.2 relative luminance for a 24-bit sRGB hex color (`0xRRGGBB`).
    public static func relativeLuminance(hex: UInt32) -> Double {
        func linearize(_ channel: UInt32) -> Double {
            let s = Double(channel & 0xFF) / 255.0
            return s <= 0.04045 ? (s / 12.92) : pow((s + 0.055) / 1.055, 2.4)
        }
        let r = linearize(hex >> 16)
        let g = linearize(hex >> 8)
        let b = linearize(hex)
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
    }

    /// Computes WCAG 2.2 contrast ratio `(Lmax + 0.05) / (Lmin + 0.05)` between two hex colors.
    public static func ratio(fgHex: UInt32, bgHex: UInt32) -> Double {
        let l1 = relativeLuminance(hex: fgHex)
        let l2 = relativeLuminance(hex: bgHex)
        let lighter = max(l1, l2)
        let darker = min(l1, l2)
        return (lighter + 0.05) / (darker + 0.05)
    }
}

public enum PokerColors {
    public static let deepBg = Color(hex: PokerColorHex.deepBg)
    public static let surfaceDark = Color(hex: PokerColorHex.surfaceDark)
    public static let surfaceElevated = Color(hex: PokerColorHex.surfaceElevated)
    public static let feltCenter = Color(hex: PokerColorHex.feltCenter)
    public static let feltEdge = Color(hex: PokerColorHex.feltEdge)
    public static let railWood = Color(hex: PokerColorHex.railWood)
    public static let gold = Color(hex: PokerColorHex.gold)
    public static let goldSoft = Color(argb: 0x44D9B25F)
    public static let onGold = Color(hex: PokerColorHex.onGold)
    public static let emeraldAction = Color(hex: PokerColorHex.emeraldAction)
    public static let crimsonFold = Color(hex: PokerColorHex.crimsonFold)
    public static let callSlate = Color(hex: PokerColorHex.callSlate)
    public static let textPrimary = Color(hex: PokerColorHex.textPrimary)
    public static let textMuted = Color(hex: PokerColorHex.textMuted)
    public static let cardBg = Color(hex: 0xFAFAFA)
    public static let cardRed = Color(hex: 0xC62828)
    public static let cardBlack = Color(hex: 0x1A1C1E)
    public static let fourColorClubs = Color(hex: 0x1B7A43)
    public static let fourColorDiamonds = Color(hex: 0x1565C0)
    public static let signalGood = Color(hex: PokerColorHex.signalGood)
    public static let signalFair = Color(hex: PokerColorHex.signalFair)
    public static let signalPoor = Color(hex: PokerColorHex.signalPoor)

    // Material theme reference tokens from Color.kt
    public static let primaryLight = Color(hex: 0x00506E)
    public static let primaryContainerLight = Color(hex: 0x23759B)
    public static let secondaryLight = Color(hex: 0x486271)
    public static let tertiaryLight = Color(hex: 0x613A73)

    public static let primaryDark = Color(hex: 0x87CFF9)
    public static let primaryContainerDark = Color(hex: 0x005C7D)
    public static let secondaryDark = Color(hex: 0xB0CADC)
    public static let tertiaryDark = Color(hex: 0xE6B5F8)

    // Real-World Felt & Royal Navy Card Back tokens
    public static let personalFeltTop = Color(hex: 0x0E3D2E)
    public static let personalFeltBottom = Color(hex: 0x072118)
    public static let cardBackNavyTop = Color(hex: 0x122645)
    public static let cardBackNavyBottom = Color(hex: 0x0A1629)
    public static let errorTint = Color(hex: PokerColorHex.errorTint)

    // Refined Midnight Felt & Champagne Gold tokens
    public static let sheetBg = Color(hex: 0x0B1A15)
    public static let cardGradientTop = Color(hex: 0x132C24)
    public static let cardGradientBottom = Color(hex: 0x0C1E18)
    public static let borderSubtle = Color.white.opacity(0.14)
    public static let borderEmerald = Color(hex: 0x34D399).opacity(0.26)
    public static let borderGold = Color(hex: 0xD9B25F).opacity(0.42)
    public static let goldBright = Color(hex: 0xF3D58D)
    public static let surfacePressed = Color(hex: 0x1A3A30)
}

public enum PokerPillTone: Sendable {
    case live
    case gold
    case neutral
    case danger
    case info
}

public struct PokerStatusPill: View {
    public let text: String
    public let tone: PokerPillTone
    public let leadingDot: Bool
    public let systemImage: String?

    public init(
        text: String,
        tone: PokerPillTone,
        leadingDot: Bool = false,
        systemImage: String? = nil
    ) {
        self.text = text
        self.tone = tone
        self.leadingDot = leadingDot
        self.systemImage = systemImage
    }

    private var palette: (bg: Color, border: Color, fg: Color, dot: Color) {
        switch tone {
        case .live:
            return (Color(hex: 0x167A52).opacity(0.26), PokerColors.borderEmerald, PokerColors.signalGood, PokerColors.signalGood)
        case .gold:
            return (PokerColors.gold.opacity(0.16), PokerColors.borderGold, PokerColors.goldBright, PokerColors.gold)
        case .neutral:
            return (PokerColors.surfaceElevated, PokerColors.borderSubtle, PokerColors.textMuted, PokerColors.textMuted)
        case .danger:
            return (PokerColors.crimsonFold.opacity(0.24), PokerColors.crimsonFold.opacity(0.55), PokerColors.errorTint, PokerColors.signalPoor)
        case .info:
            return (PokerColors.callSlate.opacity(0.28), PokerColors.callSlate.opacity(0.65), Color(hex: 0x93C5FD), Color(hex: 0x60A5FA))
        }
    }

    public var body: some View {
        let p = palette
        HStack(spacing: 4) {
            if leadingDot {
                Circle()
                    .fill(p.dot)
                    .frame(width: 6, height: 6)
            }
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 9.5, weight: .bold))
            }
            Text(text)
                .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                .lineLimit(1)
        }
        .foregroundStyle(p.fg)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(p.bg, in: Capsule())
        .overlay(Capsule().strokeBorder(p.border, lineWidth: 1))
    }
}

public struct PokerSurfaceCard<Content: View>: View {
    public let accentBorder: Bool
    public let cornerRadius: CGFloat
    public let padding: CGFloat
    private let content: Content

    public init(
        accentBorder: Bool = false,
        cornerRadius: CGFloat = 16,
        padding: CGFloat = 14,
        @ViewBuilder content: () -> Content
    ) {
        self.accentBorder = accentBorder
        self.cornerRadius = cornerRadius
        self.padding = padding
        self.content = content()
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let borderColor = accentBorder ? PokerColors.borderGold : PokerColors.borderSubtle
        let sheenColor = accentBorder ? Color(hex: 0xF3D58D).opacity(0.18) : Color.white.opacity(0.09)

        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .background(
                LinearGradient(
                    colors: [PokerColors.cardGradientTop, PokerColors.cardGradientBottom],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                in: shape
            )
            .overlay(alignment: .top) {
                LinearGradient(
                    colors: [.clear, sheenColor, .clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(height: 1)
                .padding(.horizontal, cornerRadius * 0.8)
            }
            .overlay(shape.strokeBorder(borderColor, lineWidth: 1))
    }
}

public struct PokerSectionHeader: View {
    public let title: String
    public let systemImage: String?
    public let badgeText: String?
    public let actionLabel: String?
    public let onAction: (() -> Void)?

    public init(
        title: String,
        systemImage: String? = nil,
        badgeText: String? = nil,
        actionLabel: String? = nil,
        onAction: (() -> Void)? = nil
    ) {
        self.title = title
        self.systemImage = systemImage
        self.badgeText = badgeText
        self.actionLabel = actionLabel
        self.onAction = onAction
    }

    public var body: some View {
        HStack(spacing: 8) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(PokerColors.gold)
                    .frame(width: 28, height: 28)
                    .background(PokerColors.gold.opacity(0.14), in: Circle())
                    .overlay(Circle().strokeBorder(PokerColors.borderGold.opacity(0.6), lineWidth: 1))
            }
            Text(title)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(PokerColors.textPrimary)
                .lineLimit(1)
            if let badgeText, !badgeText.isEmpty {
                PokerStatusPill(text: badgeText, tone: .gold)
            }
            Spacer(minLength: 4)
            if let actionLabel, let onAction {
                Button(action: onAction) {
                    Text(actionLabel)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(PokerColors.gold)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

public struct PokerHairlineDivider: View {
    public let color: Color

    public init(color: Color = PokerColors.borderSubtle) {
        self.color = color
    }

    public var body: some View {
        Rectangle()
            .fill(color)
            .frame(height: 0.75)
            .frame(maxWidth: .infinity)
    }
}

public struct PokerPrimaryButton: View {
    public let title: String
    public let systemImage: String?
    public let isLoading: Bool
    public let isDisabled: Bool
    public let backgroundColor: Color
    public let foregroundColor: Color
    public let action: () -> Void

    public init(
        _ title: String,
        systemImage: String? = nil,
        isLoading: Bool = false,
        isDisabled: Bool = false,
        backgroundColor: Color = PokerColors.gold,
        foregroundColor: Color = PokerColors.onGold,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.isLoading = isLoading
        self.isDisabled = isDisabled
        self.backgroundColor = backgroundColor
        self.foregroundColor = foregroundColor
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if isLoading {
                    ProgressView()
                        .tint(foregroundColor)
                        .scaleEffect(0.85)
                } else if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 14, weight: .bold))
                }
                Text(title)
                    .font(.system(size: 14, weight: .bold))
                    .lineLimit(1)
            }
            .foregroundStyle(foregroundColor)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 48)
            .padding(.horizontal, 14)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill((isDisabled || isLoading) ? backgroundColor.opacity(0.4) : backgroundColor)
            )
        }
        .buttonStyle(.plain)
        .disabled(isDisabled || isLoading)
    }
}

public struct PokerSecondaryButton: View {
    public let title: String
    public let systemImage: String?
    public let isLoading: Bool
    public let isDisabled: Bool
    public let accentColor: Color
    public let action: () -> Void

    public init(
        _ title: String,
        systemImage: String? = nil,
        isLoading: Bool = false,
        isDisabled: Bool = false,
        accentColor: Color = PokerColors.gold,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.isLoading = isLoading
        self.isDisabled = isDisabled
        self.accentColor = accentColor
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if isLoading {
                    ProgressView()
                        .tint(accentColor)
                        .scaleEffect(0.85)
                } else if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 14, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(isDisabled ? PokerColors.textMuted : accentColor)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 48)
            .padding(.horizontal, 14)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(PokerColors.deepBg.opacity(0.5))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(isDisabled ? PokerColors.borderSubtle : accentColor.opacity(0.55), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(isDisabled || isLoading)
    }
}

public extension View {
    func pokerTextFieldChrome(isError: Bool = false) -> some View {
        self
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(PokerColors.deepBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(isError ? PokerColors.errorTint : PokerColors.borderSubtle, lineWidth: 1)
            )
    }

    func pokerSheetChrome() -> some View {
        self
            .presentationBackground(PokerColors.sheetBg)
            .presentationDragIndicator(.visible)
    }
}

public enum PokerTypography {
    public static let bodyLarge: Font = .body
    public static let bodyMedium: Font = .subheadline
    public static let titleLarge: Font = .title2.bold()
    public static let titleMedium: Font = .headline
    public static let headlineMedium: Font = .title.bold()
    public static let labelMedium: Font = .caption.weight(.semibold)
    public static let labelSmall: Font = .caption2.weight(.medium)
    public static let monoDigits: Font = .callout.weight(.bold).monospacedDigit()
}

/// Canonical 6-state UI taxonomy shared across ClubPoker screens.
public enum PokerScreenStateKind: String, CaseIterable, Sendable {
    case loading
    case empty
    case error
    case offline
    case disabled
    case content

    public var accessibilityId: String {
        "state_\(rawValue)"
    }
}

/// Reusable 6-state card view with WCAG 2.2 AA contrast, >= 44pt actions, and Dynamic Type.
public struct PokerStateCardView: View {
    public let kind: PokerScreenStateKind
    public let title: String
    public let message: String?
    public let systemImage: String?
    public let retryTitle: String?
    public let onRetry: (() -> Void)?
    public let ctaTitle: String?
    public let onCta: (() -> Void)?

    public init(
        kind: PokerScreenStateKind,
        title: String,
        message: String? = nil,
        systemImage: String? = nil,
        retryTitle: String? = nil,
        onRetry: (() -> Void)? = nil,
        ctaTitle: String? = nil,
        onCta: (() -> Void)? = nil
    ) {
        self.kind = kind
        self.title = title
        self.message = message
        self.systemImage = systemImage
        self.retryTitle = retryTitle
        self.onRetry = onRetry
        self.ctaTitle = ctaTitle
        self.onCta = onCta
    }

    private var defaultIcon: String {
        switch kind {
        case .loading: return "hourglass"
        case .empty: return "tray"
        case .error: return "exclamationmark.triangle.fill"
        case .offline: return "wifi.slash"
        case .disabled: return "nosign"
        case .content: return "checkmark.circle.fill"
        }
    }

    private var accentColor: Color {
        switch kind {
        case .loading: return PokerColors.gold
        case .empty: return PokerColors.textMuted
        case .error: return PokerColors.errorTint
        case .offline: return PokerColors.signalFair
        case .disabled: return PokerColors.textMuted
        case .content: return PokerColors.signalGood
        }
    }

    public var body: some View {
        VStack(spacing: 12) {
            if kind == .loading {
                ProgressView()
                    .tint(PokerColors.gold)
                    .scaleEffect(1.1)
            } else {
                Image(systemName: systemImage ?? defaultIcon)
                    .font(.title2.weight(.semibold))
                    .foregroundColor(accentColor)
                    .accessibilityHidden(true)
            }

            Text(title)
                .font(PokerTypography.titleMedium)
                .foregroundColor(PokerColors.textPrimary)
                .multilineTextAlignment(.center)

            if let message, !message.isEmpty {
                Text(message)
                    .font(PokerTypography.bodyMedium)
                    .foregroundColor(PokerColors.textMuted)
                    .multilineTextAlignment(.center)
            }

            if (onRetry != nil && retryTitle != nil) || (onCta != nil && ctaTitle != nil) {
                HStack(spacing: 10) {
                    if let onRetry, let retryTitle {
                        Button(action: onRetry) {
                            Text(retryTitle)
                                .font(PokerTypography.bodyMedium.weight(.bold))
                                .foregroundColor(PokerColors.onGold)
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: 44)
                                .padding(.horizontal, 14)
                                .background(PokerColors.gold)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .accessibilityIdentifier("state_retry_btn")
                        .accessibilityHint("Retries loading this view")
                    }

                    if let onCta, let ctaTitle {
                        Button(action: onCta) {
                            Text(ctaTitle)
                                .font(PokerTypography.bodyMedium.weight(.semibold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: 44)
                                .padding(.horizontal, 14)
                                .background(PokerColors.emeraldAction)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .accessibilityIdentifier("state_cta_btn")
                        .accessibilityHint("Performs the primary action for this state")
                    }
                }
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .background(
            LinearGradient(
                colors: [PokerColors.cardGradientTop, PokerColors.cardGradientBottom],
                startPoint: .top,
                endPoint: .bottom
            ),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(kind == .error ? PokerColors.crimsonFold.opacity(0.55) : PokerColors.borderSubtle, lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(kind.accessibilityId)
    }
}

public extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }

    init(argb: UInt32) {
        let a = Double((argb >> 24) & 0xFF) / 255.0
        let r = Double((argb >> 16) & 0xFF) / 255.0
        let g = Double((argb >> 8) & 0xFF) / 255.0
        let b = Double(argb & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }
}
