import SwiftUI

public struct PokerAvatarPreset: Sendable, Equatable, Identifiable {
    public let id: String
    public let label: String
    public let glyph: String
    public let topHex: UInt32
    public let bottomHex: UInt32
    public let borderHex: UInt32

    public var bgStart: Color { Color(hex: topHex) }
    public var bgEnd: Color { Color(hex: bottomHex) }
    public var accentRim: Color { Color(hex: borderHex) }

    public init(
        id: String,
        label: String,
        glyph: String,
        topHex: UInt32,
        bottomHex: UInt32,
        borderHex: UInt32
    ) {
        self.id = id
        self.label = label
        self.glyph = glyph
        self.topHex = topHex
        self.bottomHex = bottomHex
        self.borderHex = borderHex
    }
}

public enum PokerAvatarCatalog {
    public static let presets: [PokerAvatarPreset] = [
        PokerAvatarPreset(id: "shark", label: "Shark", glyph: "🦈", topHex: 0x155E75, bottomHex: 0x0A2538, borderHex: 0x38BDF8),
        PokerAvatarPreset(id: "fox", label: "Fox", glyph: "🦊", topHex: 0xB45309, bottomHex: 0x451A03, borderHex: 0xFBBF24),
        PokerAvatarPreset(id: "lion", label: "Lion", glyph: "🦁", topHex: 0xA16207, bottomHex: 0x3F2305, borderHex: 0xFDE047),
        PokerAvatarPreset(id: "owl", label: "Owl", glyph: "🦉", topHex: 0x4C1D95, bottomHex: 0x1E103C, borderHex: 0xA78BFA),
        PokerAvatarPreset(id: "wolf", label: "Wolf", glyph: "🐺", topHex: 0x334155, bottomHex: 0x0F172A, borderHex: 0x94A3B8),
        PokerAvatarPreset(id: "panda", label: "Panda", glyph: "🐼", topHex: 0x1E3A34, bottomHex: 0x091613, borderHex: 0x6EE7B7),
        PokerAvatarPreset(id: "tiger", label: "Tiger", glyph: "🐯", topHex: 0xC2410C, bottomHex: 0x431407, borderHex: 0xFB923C),
        PokerAvatarPreset(id: "bear", label: "Bear", glyph: "🐻", topHex: 0x78350F, bottomHex: 0x2B1206, borderHex: 0xD97706),
        PokerAvatarPreset(id: "eagle", label: "Eagle", glyph: "🦅", topHex: 0x1D4ED8, bottomHex: 0x0B1F54, borderHex: 0x60A5FA),
        PokerAvatarPreset(id: "dragon", label: "Dragon", glyph: "🐉", topHex: 0x047857, bottomHex: 0x022C22, borderHex: 0x34D399),
        PokerAvatarPreset(id: "maverick", label: "Maverick", glyph: "🤠", topHex: 0x92400E, bottomHex: 0x361804, borderHex: 0xF59E0B),
        PokerAvatarPreset(id: "grinder", label: "Grinder", glyph: "🕶️", topHex: 0x374151, bottomHex: 0x111827, borderHex: 0xD1D5DB),
        PokerAvatarPreset(id: "high_roller", label: "High Roller", glyph: "👑", topHex: 0x854D0E, bottomHex: 0x2D1703, borderHex: 0xEAB308),
        PokerAvatarPreset(id: "gentleman", label: "Gentleman", glyph: "🎩", topHex: 0x312E81, bottomHex: 0x110F36, borderHex: 0x818CF8),
        PokerAvatarPreset(id: "joker", label: "Joker", glyph: "🃏", topHex: 0x9F1239, bottomHex: 0x3B0718, borderHex: 0xFB7185),
        PokerAvatarPreset(id: "gto_bot", label: "GTO Bot", glyph: "🤖", topHex: 0x0F766E, bottomHex: 0x042F2E, borderHex: 0x2DD4BF),
    ]

    private static let byId: [String: PokerAvatarPreset] = Dictionary(
        uniqueKeysWithValues: presets.map { ($0.id, $0) }
    )

    public static func find(_ avatarId: String?) -> PokerAvatarPreset? {
        guard let raw = avatarId else { return nil }
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty else { return nil }
        return byId[key]
    }
}
