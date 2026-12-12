import SwiftUI

public enum PokerColors {
    public static let deepBg = Color(hex: 0x071310)
    public static let surfaceDark = Color(hex: 0x0E211B)
    public static let surfaceElevated = Color(hex: 0x153128)
    public static let feltCenter = Color(hex: 0x125A43)
    public static let feltEdge = Color(hex: 0x093225)
    public static let railWood = Color(hex: 0x2B1D14)
    public static let gold = Color(hex: 0xD9B25F)
    public static let goldSoft = Color(argb: 0x44D9B25F)
    public static let onGold = Color(hex: 0x1B1405)
    public static let emeraldAction = Color(hex: 0x1D8A5E)
    public static let crimsonFold = Color(hex: 0xB22A30)
    public static let callSlate = Color(hex: 0x2C5E8A)
    public static let textPrimary = Color(hex: 0xF3F8F5)
    public static let textMuted = Color(hex: 0x9BB8AC)
    public static let cardBg = Color(hex: 0xFAFAFA)
    public static let cardRed = Color(hex: 0xC62828)
    public static let cardBlack = Color(hex: 0x1A1C1E)
    public static let fourColorClubs = Color(hex: 0x1B7A43)
    public static let fourColorDiamonds = Color(hex: 0x1565C0)
    public static let signalGood = Color(hex: 0x34D399)
    public static let signalFair = Color(hex: 0xFBBF24)
    public static let signalPoor = Color(hex: 0xF87171)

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
    public static let errorTint = Color(hex: 0xFFB4AB)
}

public enum PokerTypography {
    public static let bodyLarge: Font = .system(size: 16, weight: .regular)
    public static let bodyMedium: Font = .system(size: 14, weight: .regular)
    public static let titleLarge: Font = .system(size: 22, weight: .bold)
    public static let titleMedium: Font = .system(size: 17, weight: .semibold)
    public static let headlineMedium: Font = .system(size: 26, weight: .bold)
    public static let labelMedium: Font = .system(size: 12, weight: .semibold)
    public static let labelSmall: Font = .system(size: 11, weight: .medium)
    public static let monoDigits: Font = .system(size: 15, weight: .bold, design: .monospaced)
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
