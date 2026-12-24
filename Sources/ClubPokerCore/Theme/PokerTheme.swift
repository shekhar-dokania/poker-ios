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
        .background(PokerColors.surfaceDark)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(PokerColors.surfaceElevated, lineWidth: 1)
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
