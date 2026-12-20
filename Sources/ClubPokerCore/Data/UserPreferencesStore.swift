import Foundation

public enum BuyInPreference: String, CaseIterable, Sendable, Equatable {
    case min = "min"
    case half = "half"
    case max = "max"

    public var key: String { rawValue }

    public static func fromKey(_ raw: String?) -> BuyInPreference {
        guard let raw else { return .max }
        return allCases.first { $0.rawValue.caseInsensitiveCompare(raw) == .orderedSame } ?? .max
    }
}

public struct TableCreationDefaults: Sendable, Equatable {
    public var variant: TableLaunchVariant
    public var maxSeats: Int
    public var smallBlind: Int64
    public var bigBlind: Int64
    public var minBuyin: Int64
    public var maxBuyin: Int64
    public var actionClockMs: Int64?
    public var timebankInitialMs: Int64
    public var timebankMaxChips: Int
    public var disconnectGraceMs: Int64
    public var allowRunItTwice: Bool
    public var allowRabbitHunt: Bool
    public var allowUtgStraddle: Bool
    public var allowMississippiStraddle: Bool
    public var requireBuyinApproval: Bool

    public init(
        variant: TableLaunchVariant = .nlh,
        maxSeats: Int = 6,
        smallBlind: Int64 = 10,
        bigBlind: Int64 = 20,
        minBuyin: Int64 = 400,
        maxBuyin: Int64 = 2000,
        actionClockMs: Int64? = 20_000,
        timebankInitialMs: Int64 = 30_000,
        timebankMaxChips: Int = 3,
        disconnectGraceMs: Int64 = 60_000,
        allowRunItTwice: Bool = true,
        allowRabbitHunt: Bool = true,
        allowUtgStraddle: Bool = false,
        allowMississippiStraddle: Bool = false,
        requireBuyinApproval: Bool = false
    ) {
        self.variant = variant
        self.maxSeats = maxSeats
        self.smallBlind = smallBlind
        self.bigBlind = bigBlind
        self.minBuyin = minBuyin
        self.maxBuyin = maxBuyin
        self.actionClockMs = actionClockMs
        self.timebankInitialMs = timebankInitialMs
        self.timebankMaxChips = timebankMaxChips
        self.disconnectGraceMs = disconnectGraceMs
        self.allowRunItTwice = allowRunItTwice
        self.allowRabbitHunt = allowRabbitHunt
        self.allowUtgStraddle = allowUtgStraddle
        self.allowMississippiStraddle = allowMississippiStraddle
        self.requireBuyinApproval = requireBuyinApproval
    }
}

public enum TableControlMode: String, CaseIterable, Sendable, Equatable {
    case realWorld = "real_world"
    case mobileButtons = "mobile_buttons"

    public var key: String { rawValue }

    public static func fromKey(_ key: String?) -> TableControlMode {
        guard let key else { return .realWorld }
        return allCases.first { $0.rawValue.caseInsensitiveCompare(key) == .orderedSame } ?? .realWorld
    }
}

public struct GameplayDisplayPrefs: Sendable, Equatable {
    public var fourColorDeck: Bool
    public var displayInBigBlinds: Bool
    public var hapticsEnabled: Bool
    public var soundEffectsEnabled: Bool
    public var hideHoleCardsByDefault: Bool
    public var controlMode: TableControlMode
    public var radialWheelPosX: Float
    public var radialWheelPosY: Float
    public var chatFabOnLeft: Bool
    public var chatMuted: Bool
    public var chatFloatingEnabled: Bool
    public var chatFloatingPosX: Float
    public var chatFloatingPosY: Float
    public var chatFloatingWidth: Float
    public var chatFloatingHeight: Float
    public var hasSeenRealFeltGuide: Bool

    public init(
        fourColorDeck: Bool = true,
        displayInBigBlinds: Bool = false,
        hapticsEnabled: Bool = true,
        soundEffectsEnabled: Bool = true,
        hideHoleCardsByDefault: Bool = false,
        controlMode: TableControlMode = .realWorld,
        radialWheelPosX: Float = 0.04,
        radialWheelPosY: Float = 0.08,
        chatFabOnLeft: Bool = false,
        chatMuted: Bool = false,
        chatFloatingEnabled: Bool = false,
        chatFloatingPosX: Float = 0.98,
        chatFloatingPosY: Float = 0.02,
        chatFloatingWidth: Float = 0,
        chatFloatingHeight: Float = 0,
        hasSeenRealFeltGuide: Bool = false
    ) {
        self.fourColorDeck = fourColorDeck
        self.displayInBigBlinds = displayInBigBlinds
        self.hapticsEnabled = hapticsEnabled
        self.soundEffectsEnabled = soundEffectsEnabled
        self.hideHoleCardsByDefault = hideHoleCardsByDefault
        self.controlMode = controlMode
        self.radialWheelPosX = radialWheelPosX
        self.radialWheelPosY = radialWheelPosY
        self.chatFabOnLeft = chatFabOnLeft
        self.chatMuted = chatMuted
        self.chatFloatingEnabled = chatFloatingEnabled
        self.chatFloatingPosX = chatFloatingPosX
        self.chatFloatingPosY = chatFloatingPosY
        self.chatFloatingWidth = chatFloatingWidth
        self.chatFloatingHeight = chatFloatingHeight
        self.hasSeenRealFeltGuide = hasSeenRealFeltGuide
    }
}

public final class UserPreferencesStore {
    private enum Keys {
        static let fourColorDeck = "club_poker.prefs.four_color_deck"
        static let displayInBb = "club_poker.prefs.display_in_bb"
        static let hapticsEnabled = "club_poker.prefs.haptics_enabled"
        static let soundEnabled = "club_poker.prefs.sound_effects_enabled"
        static let hideHoleCards = "club_poker.prefs.hide_hole_cards"
        static let tableControlMode = "club_poker.prefs.table_control_mode"
        static let radialWheelX = "club_poker.prefs.radial_wheel_pos_x"
        static let radialWheelY = "club_poker.prefs.radial_wheel_pos_y"
        static let chatFabOnLeft = "club_poker.prefs.chat_fab_on_left"
        static let chatMuted = "club_poker.prefs.chat_muted"
        static let chatFloatingEnabled = "club_poker.prefs.chat_floating_enabled_v3"
        static let chatFloatingPosX = "club_poker.prefs.chat_floating_pos_x_v2"
        static let chatFloatingPosY = "club_poker.prefs.chat_floating_pos_y_v2"
        static let chatFloatingWidth = "club_poker.prefs.chat_floating_width"
        static let chatFloatingHeight = "club_poker.prefs.chat_floating_height"
        static let recentChatEmojis = "club_poker.prefs.recent_chat_emojis"
        static let hasSeenRealFeltGuide = "has_seen_real_felt_guide"
        static let buyInPref = "club_poker.prefs.buyin_pref"

        static let tblVariant = "club_poker.prefs.tbl_variant"
        static let tblMaxSeats = "club_poker.prefs.tbl_max_seats"
        static let tblSb = "club_poker.prefs.tbl_sb"
        static let tblBb = "club_poker.prefs.tbl_bb"
        static let tblMinBuyin = "club_poker.prefs.tbl_min_buyin"
        static let tblMaxBuyin = "club_poker.prefs.tbl_max_buyin"
        static let tblActionClockMs = "club_poker.prefs.tbl_action_clock_ms"
        static let tblTimebankMs = "club_poker.prefs.tbl_timebank_ms"
        static let tblTimebankMaxChips = "club_poker.prefs.tbl_timebank_max_chips"
        static let tblGraceMs = "club_poker.prefs.tbl_grace_ms"
        static let tblRit = "club_poker.prefs.tbl_rit"
        static let tblRabbit = "club_poker.prefs.tbl_rabbit"
        static let tblUtgStraddle = "club_poker.prefs.tbl_utg_straddle"
        static let tblMissStraddle = "club_poker.prefs.tbl_miss_straddle"
        static let tblRequireBuyinApproval = "club_poker.prefs.tbl_require_buyin_approval"
    }

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    private func boolOrDefault(_ key: String, defaultValue: Bool) -> Bool {
        defaults.object(forKey: key) != nil ? defaults.bool(forKey: key) : defaultValue
    }

    private func floatOrDefault(_ key: String, defaultValue: Float) -> Float {
        defaults.object(forKey: key) != nil ? defaults.float(forKey: key) : defaultValue
    }

    private func int64OrDefault(_ key: String, defaultValue: Int64) -> Int64 {
        guard let obj = defaults.object(forKey: key) else { return defaultValue }
        if let v = obj as? Int64 { return v }
        if let n = obj as? NSNumber { return n.int64Value }
        return defaultValue
    }

    public func loadDisplayPrefs() -> GameplayDisplayPrefs {
        GameplayDisplayPrefs(
            fourColorDeck: boolOrDefault(Keys.fourColorDeck, defaultValue: true),
            displayInBigBlinds: boolOrDefault(Keys.displayInBb, defaultValue: false),
            hapticsEnabled: boolOrDefault(Keys.hapticsEnabled, defaultValue: true),
            soundEffectsEnabled: boolOrDefault(Keys.soundEnabled, defaultValue: true),
            hideHoleCardsByDefault: boolOrDefault(Keys.hideHoleCards, defaultValue: false),
            controlMode: TableControlMode.fromKey(defaults.string(forKey: Keys.tableControlMode)),
            radialWheelPosX: min(1, max(0, floatOrDefault(Keys.radialWheelX, defaultValue: 0.04))),
            radialWheelPosY: min(1, max(0, floatOrDefault(Keys.radialWheelY, defaultValue: 0.08))),
            chatFabOnLeft: boolOrDefault(Keys.chatFabOnLeft, defaultValue: false),
            chatMuted: boolOrDefault(Keys.chatMuted, defaultValue: false),
            chatFloatingEnabled: boolOrDefault(Keys.chatFloatingEnabled, defaultValue: false),
            chatFloatingPosX: min(1, max(0, floatOrDefault(Keys.chatFloatingPosX, defaultValue: 0.98))),
            chatFloatingPosY: min(1, max(0, floatOrDefault(Keys.chatFloatingPosY, defaultValue: 0.02))),
            chatFloatingWidth: max(0, floatOrDefault(Keys.chatFloatingWidth, defaultValue: 0)),
            chatFloatingHeight: max(0, floatOrDefault(Keys.chatFloatingHeight, defaultValue: 0)),
            hasSeenRealFeltGuide: boolOrDefault(Keys.hasSeenRealFeltGuide, defaultValue: false)
        )
    }

    public func setFourColorDeck(_ enabled: Bool) {
        defaults.set(enabled, forKey: Keys.fourColorDeck)
    }

    public func setDisplayInBigBlinds(_ enabled: Bool) {
        defaults.set(enabled, forKey: Keys.displayInBb)
    }

    public func setHapticsEnabled(_ enabled: Bool) {
        defaults.set(enabled, forKey: Keys.hapticsEnabled)
    }

    public func setSoundEffectsEnabled(_ enabled: Bool) {
        defaults.set(enabled, forKey: Keys.soundEnabled)
    }

    public func setHideHoleCardsByDefault(_ enabled: Bool) {
        defaults.set(enabled, forKey: Keys.hideHoleCards)
    }

    public func setTableControlMode(_ mode: TableControlMode) {
        defaults.set(mode.key, forKey: Keys.tableControlMode)
    }

    public func setRadialWheelPosition(normX: Float, normY: Float) {
        defaults.set(min(1, max(0, normX)), forKey: Keys.radialWheelX)
        defaults.set(min(1, max(0, normY)), forKey: Keys.radialWheelY)
    }

    public func setChatFabOnLeft(_ onLeft: Bool) {
        defaults.set(onLeft, forKey: Keys.chatFabOnLeft)
    }

    public func setChatMuted(_ muted: Bool) {
        defaults.set(muted, forKey: Keys.chatMuted)
    }

    public func setChatFloatingEnabled(_ enabled: Bool) {
        defaults.set(enabled, forKey: Keys.chatFloatingEnabled)
    }

    public func setChatFloatingPosition(normX: Float, normY: Float) {
        defaults.set(min(1, max(0, normX)), forKey: Keys.chatFloatingPosX)
        defaults.set(min(1, max(0, normY)), forKey: Keys.chatFloatingPosY)
    }

    public func setChatFloatingSize(width: Float, height: Float) {
        defaults.set(max(0, width), forKey: Keys.chatFloatingWidth)
        defaults.set(max(0, height), forKey: Keys.chatFloatingHeight)
    }

    public func loadRecentChatEmojis() -> [String] {
        defaults.stringArray(forKey: Keys.recentChatEmojis) ?? []
    }

    public func recordRecentChatEmoji(_ emoji: String, maxCount: Int = 3) {
        let trimmed = emoji.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var list = loadRecentChatEmojis().filter { $0 != trimmed }
        list.insert(trimmed, at: 0)
        defaults.set(Array(list.prefix(max(1, maxCount))), forKey: Keys.recentChatEmojis)
    }

    public func markRealFeltGuideSeen() {
        defaults.set(true, forKey: Keys.hasSeenRealFeltGuide)
    }

    public func setHasSeenRealFeltGuide(_ seen: Bool) {
        defaults.set(seen, forKey: Keys.hasSeenRealFeltGuide)
    }

    public func loadBuyInPreference() -> BuyInPreference {
        BuyInPreference.fromKey(defaults.string(forKey: Keys.buyInPref))
    }

    public func saveBuyInPreference(_ pref: BuyInPreference) {
        defaults.set(pref.key, forKey: Keys.buyInPref)
    }

    public func getBuyInPreference() -> BuyInPreference {
        loadBuyInPreference()
    }

    public func setBuyInPreference(_ pref: BuyInPreference) {
        saveBuyInPreference(pref)
    }

    public func computeDefaultBuyIn(minBuyin: Int64, maxBuyin: Int64) -> Int64 {
        let safeMin = max(1, minBuyin)
        let safeMax = max(safeMin, maxBuyin)
        switch loadBuyInPreference() {
        case .min: return safeMin
        case .half: return safeMin + (safeMax - safeMin) / 2
        case .max: return safeMax
        }
    }

    public func loadTableCreationDefaults() -> TableCreationDefaults {
        let variant = TableLaunchVariant.fromWire(defaults.string(forKey: Keys.tblVariant))
        let clockRaw = int64OrDefault(Keys.tblActionClockMs, defaultValue: 20_000)
        let actionClockMs: Int64? = clockRaw <= 0 ? nil : clockRaw
        let timebankMs = min(120_000, max(0, int64OrDefault(Keys.tblTimebankMs, defaultValue: 30_000)))
        let maxChipsRaw = defaults.object(forKey: Keys.tblTimebankMaxChips) != nil ? defaults.integer(forKey: Keys.tblTimebankMaxChips) : 3
        let timebankMaxChips = min(10, max(1, maxChipsRaw))
        let maxSeatsRaw = defaults.object(forKey: Keys.tblMaxSeats) != nil ? defaults.integer(forKey: Keys.tblMaxSeats) : 6

        return TableCreationDefaults(
            variant: variant,
            maxSeats: min(9, max(2, maxSeatsRaw)),
            smallBlind: max(1, int64OrDefault(Keys.tblSb, defaultValue: 10)),
            bigBlind: max(2, int64OrDefault(Keys.tblBb, defaultValue: 20)),
            minBuyin: max(20, int64OrDefault(Keys.tblMinBuyin, defaultValue: 400)),
            maxBuyin: max(40, int64OrDefault(Keys.tblMaxBuyin, defaultValue: 2000)),
            actionClockMs: actionClockMs,
            timebankInitialMs: timebankMs,
            timebankMaxChips: timebankMaxChips,
            disconnectGraceMs: min(180_000, max(15_000, int64OrDefault(Keys.tblGraceMs, defaultValue: 60_000))),
            allowRunItTwice: boolOrDefault(Keys.tblRit, defaultValue: true),
            allowRabbitHunt: boolOrDefault(Keys.tblRabbit, defaultValue: true),
            allowUtgStraddle: boolOrDefault(Keys.tblUtgStraddle, defaultValue: false),
            allowMississippiStraddle: boolOrDefault(Keys.tblMissStraddle, defaultValue: false),
            requireBuyinApproval: boolOrDefault(Keys.tblRequireBuyinApproval, defaultValue: false)
        )
    }

    public func saveTableCreationDefaults(_ tblDefaults: TableCreationDefaults) {
        defaults.set(tblDefaults.variant.rawValue, forKey: Keys.tblVariant)
        defaults.set(tblDefaults.maxSeats, forKey: Keys.tblMaxSeats)
        defaults.set(tblDefaults.smallBlind, forKey: Keys.tblSb)
        defaults.set(tblDefaults.bigBlind, forKey: Keys.tblBb)
        defaults.set(tblDefaults.minBuyin, forKey: Keys.tblMinBuyin)
        defaults.set(tblDefaults.maxBuyin, forKey: Keys.tblMaxBuyin)
        defaults.set(tblDefaults.actionClockMs ?? 0, forKey: Keys.tblActionClockMs)
        defaults.set(min(120_000, max(0, tblDefaults.timebankInitialMs)), forKey: Keys.tblTimebankMs)
        defaults.set(min(10, max(0, tblDefaults.timebankMaxChips)), forKey: Keys.tblTimebankMaxChips)
        defaults.set(tblDefaults.disconnectGraceMs, forKey: Keys.tblGraceMs)
        defaults.set(tblDefaults.allowRunItTwice, forKey: Keys.tblRit)
        defaults.set(tblDefaults.allowRabbitHunt, forKey: Keys.tblRabbit)
        defaults.set(tblDefaults.allowUtgStraddle, forKey: Keys.tblUtgStraddle)
        defaults.set(tblDefaults.allowMississippiStraddle, forKey: Keys.tblMissStraddle)
        defaults.set(tblDefaults.requireBuyinApproval, forKey: Keys.tblRequireBuyinApproval)
    }
}
