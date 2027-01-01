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
        disconnectGraceMs: Int64 = 30_000,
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

public enum WheelDialSensitivity: String, CaseIterable, Sendable, Equatable {
    case precise
    case balanced
    case fast

    public var label: String {
        switch self {
        case .precise: return "Precise"
        case .balanced: return "Balanced"
        case .fast: return "Fast"
        }
    }

    public var speedMultiplier: Float {
        switch self {
        case .precise: return 0.65
        case .balanced: return 1.0
        case .fast: return 1.45
        }
    }

    public var degreesPerTick: Float {
        switch self {
        case .precise: return 13.0
        case .balanced: return 10.0
        case .fast: return 7.5
        }
    }

    public static func fromKey(_ raw: String?) -> WheelDialSensitivity {
        guard let key = raw?.lowercased() else { return .balanced }
        return Self(rawValue: key) ?? .balanced
    }
}

public let defaultPreflopPresets: [Float] = [2.2, 2.5, 3.0]
public let defaultPostflopPresets: [Int] = [33, 50, 75]

public struct GameplayDisplayPrefs: Sendable, Equatable {
    public var fourColorDeck: Bool
    public var displayInBigBlinds: Bool
    public var hapticsEnabled: Bool
    public var soundEffectsEnabled: Bool
    public var hideHoleCardsByDefault: Bool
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
    public var showTableHud: Bool
    public var showHandStrength: Bool
    public var tableScreenPrivacy: Bool
    public var showLiveActivityCards: Bool
    public var wheelDialSensitivity: WheelDialSensitivity
    public var customPreflopPresets: [Float]
    public var customPostflopPresets: [Int]

    public init(
        fourColorDeck: Bool = true,
        displayInBigBlinds: Bool = false,
        hapticsEnabled: Bool = true,
        soundEffectsEnabled: Bool = true,
        hideHoleCardsByDefault: Bool = false,
        radialWheelPosX: Float = 0.04,
        radialWheelPosY: Float = 0.08,
        chatFabOnLeft: Bool = false,
        chatMuted: Bool = false,
        chatFloatingEnabled: Bool = false,
        chatFloatingPosX: Float = 0.98,
        chatFloatingPosY: Float = 0.02,
        chatFloatingWidth: Float = 0,
        chatFloatingHeight: Float = 0,
        hasSeenRealFeltGuide: Bool = false,
        showTableHud: Bool = true,
        showHandStrength: Bool = true,
        tableScreenPrivacy: Bool = false,
        showLiveActivityCards: Bool = true,
        wheelDialSensitivity: WheelDialSensitivity = .balanced,
        customPreflopPresets: [Float] = defaultPreflopPresets,
        customPostflopPresets: [Int] = defaultPostflopPresets
    ) {
        self.fourColorDeck = fourColorDeck
        self.displayInBigBlinds = displayInBigBlinds
        self.hapticsEnabled = hapticsEnabled
        self.soundEffectsEnabled = soundEffectsEnabled
        self.hideHoleCardsByDefault = hideHoleCardsByDefault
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
        self.showTableHud = showTableHud
        self.showHandStrength = showHandStrength
        self.tableScreenPrivacy = tableScreenPrivacy
        self.showLiveActivityCards = showLiveActivityCards
        self.wheelDialSensitivity = wheelDialSensitivity
        self.customPreflopPresets = customPreflopPresets
        self.customPostflopPresets = customPostflopPresets
    }
}

/// Returns `true` when hero hole cards should be masked because screen capture/recording
/// is active and the player enabled the Screen Privacy guard.
public func shouldMaskHoleCardsForScreenCapture(isCaptured: Bool, privacyEnabled: Bool) -> Bool {
    isCaptured && privacyEnabled
}

public final class UserPreferencesStore {
    private enum Keys {
        static let fourColorDeck = "club_poker.prefs.four_color_deck"
        static let displayInBb = "club_poker.prefs.display_in_bb"
        static let hapticsEnabled = "club_poker.prefs.haptics_enabled"
        static let soundEnabled = "club_poker.prefs.sound_effects_enabled"
        static let hideHoleCards = "club_poker.prefs.hide_hole_cards"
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
        static let showTableHud = "club_poker.prefs.show_table_hud"
        static let showHandStrength = "club_poker.prefs.show_hand_strength"
        static let tableScreenPrivacy = "club_poker.prefs.table_screen_privacy"
        static let showLiveActivityCards = "club_poker.prefs.show_live_activity_cards"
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
        static let biometricAppLockEnabled = "biometric_app_lock_enabled"
        static let wheelDialSensitivity = "club_poker.prefs.wheel_dial_sensitivity"
        static let customPreflopPresets = "club_poker.prefs.custom_preflop_presets"
        static let customPostflopPresets = "club_poker.prefs.custom_postflop_presets"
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
            radialWheelPosX: min(1, max(0, floatOrDefault(Keys.radialWheelX, defaultValue: 0.04))),
            radialWheelPosY: min(1, max(0, floatOrDefault(Keys.radialWheelY, defaultValue: 0.08))),
            chatFabOnLeft: boolOrDefault(Keys.chatFabOnLeft, defaultValue: false),
            chatMuted: boolOrDefault(Keys.chatMuted, defaultValue: false),
            chatFloatingEnabled: boolOrDefault(Keys.chatFloatingEnabled, defaultValue: false),
            chatFloatingPosX: min(1, max(0, floatOrDefault(Keys.chatFloatingPosX, defaultValue: 0.98))),
            chatFloatingPosY: min(1, max(0, floatOrDefault(Keys.chatFloatingPosY, defaultValue: 0.02))),
            chatFloatingWidth: max(0, floatOrDefault(Keys.chatFloatingWidth, defaultValue: 0)),
            chatFloatingHeight: max(0, floatOrDefault(Keys.chatFloatingHeight, defaultValue: 0)),
            hasSeenRealFeltGuide: boolOrDefault(Keys.hasSeenRealFeltGuide, defaultValue: false),
            showTableHud: boolOrDefault(Keys.showTableHud, defaultValue: true),
            showHandStrength: boolOrDefault(Keys.showHandStrength, defaultValue: true),
            tableScreenPrivacy: boolOrDefault(Keys.tableScreenPrivacy, defaultValue: false),
            showLiveActivityCards: boolOrDefault(Keys.showLiveActivityCards, defaultValue: true),
            wheelDialSensitivity: WheelDialSensitivity.fromKey(defaults.string(forKey: Keys.wheelDialSensitivity)),
            customPreflopPresets: parsePreflopPresets(defaults.string(forKey: Keys.customPreflopPresets)),
            customPostflopPresets: parsePostflopPresets(defaults.string(forKey: Keys.customPostflopPresets))
        )
    }

    private func parsePreflopPresets(_ raw: String?) -> [Float] {
        guard let parts = raw?.split(separator: ",") else { return defaultPreflopPresets }
        let vals = parts.compactMap { Float($0.trimmingCharacters(in: .whitespaces)) }.filter { $0 > 0 }
        return vals.count == 3 ? vals.sorted() : defaultPreflopPresets
    }

    private func parsePostflopPresets(_ raw: String?) -> [Int] {
        guard let parts = raw?.split(separator: ",") else { return defaultPostflopPresets }
        let vals = parts.compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }.filter { $0 > 0 }
        return vals.count == 3 ? vals.sorted() : defaultPostflopPresets
    }

    public func setWheelDialSensitivity(_ sensitivity: WheelDialSensitivity) {
        defaults.set(sensitivity.rawValue, forKey: Keys.wheelDialSensitivity)
    }

    public func setCustomPreflopPresets(_ presets: [Float]) {
        let clean = presets.count == 3 ? presets.sorted() : defaultPreflopPresets
        defaults.set(clean.map { String($0) }.joined(separator: ","), forKey: Keys.customPreflopPresets)
    }

    public func setCustomPostflopPresets(_ presets: [Int]) {
        let clean = presets.count == 3 ? presets.sorted() : defaultPostflopPresets
        defaults.set(clean.map { String($0) }.joined(separator: ","), forKey: Keys.customPostflopPresets)
    }

    public func resetBettingWheelPrefs() {
        defaults.set(WheelDialSensitivity.balanced.rawValue, forKey: Keys.wheelDialSensitivity)
        defaults.set(defaultPreflopPresets.map { String($0) }.joined(separator: ","), forKey: Keys.customPreflopPresets)
        defaults.set(defaultPostflopPresets.map { String($0) }.joined(separator: ","), forKey: Keys.customPostflopPresets)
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

    public func setShowTableHud(_ enabled: Bool) {
        defaults.set(enabled, forKey: Keys.showTableHud)
    }

    public func setShowHandStrength(_ enabled: Bool) {
        defaults.set(enabled, forKey: Keys.showHandStrength)
    }

    public func setTableScreenPrivacy(_ enabled: Bool) {
        defaults.set(enabled, forKey: Keys.tableScreenPrivacy)
    }

    public func setShowLiveActivityCards(_ enabled: Bool) {
        defaults.set(enabled, forKey: Keys.showLiveActivityCards)
    }

    public func loadBuyInPreference() -> BuyInPreference {
        BuyInPreference.fromKey(defaults.string(forKey: Keys.buyInPref))
    }

    public func saveBuyInPreference(_ pref: BuyInPreference) {
        defaults.set(pref.key, forKey: Keys.buyInPref)
    }

    public func saveTableLastBuyIn(tableKey: String, amount: Int64) {
        let clean = tableKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, amount > 0 else { return }
        defaults.set(amount, forKey: "last_buyin_\(clean)")
    }

    public func loadTableLastBuyIn(tableKey: String) -> Int64? {
        let clean = tableKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, defaults.object(forKey: "last_buyin_\(clean)") != nil else { return nil }
        let value = Int64(defaults.integer(forKey: "last_buyin_\(clean)"))
        return value > 0 ? value : nil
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

    public func isBiometricAppLockEnabled() -> Bool {
        boolOrDefault(Keys.biometricAppLockEnabled, defaultValue: false)
    }

    public func setBiometricAppLockEnabled(_ enabled: Bool) {
        defaults.set(enabled, forKey: Keys.biometricAppLockEnabled)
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
            disconnectGraceMs: min(180_000, max(15_000, int64OrDefault(Keys.tblGraceMs, defaultValue: 30_000))),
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


// MARK: - Remote Configuration (Backend-Controlled)

public struct RemoteMaintenanceConfig: Sendable, Equatable, Codable {
    public var enabled: Bool
    public var title: String
    public var message: String
    public var allowActiveTables: Bool

    public init(
        enabled: Bool = false,
        title: String = "Scheduled Maintenance",
        message: String = "Ace Kicker is undergoing a brief upgrade. Please check back in a few minutes.",
        allowActiveTables: Bool = true
    ) {
        self.enabled = enabled
        self.title = title
        self.message = message
        self.allowActiveTables = allowActiveTables
    }

    enum CodingKeys: String, CodingKey {
        case enabled, title, message
        case allowActiveTables = "allow_active_tables"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = RemoteMaintenanceConfig()
        enabled = (try? c.decodeIfPresent(Bool.self, forKey: .enabled)) ?? d.enabled
        let t = (try? c.decodeIfPresent(String.self, forKey: .title))?.trimmingCharacters(in: .whitespacesAndNewlines)
        title = (t?.isEmpty == false) ? t! : d.title
        let m = (try? c.decodeIfPresent(String.self, forKey: .message))?.trimmingCharacters(in: .whitespacesAndNewlines)
        message = (m?.isEmpty == false) ? m! : d.message
        allowActiveTables = (try? c.decodeIfPresent(Bool.self, forKey: .allowActiveTables)) ?? d.allowActiveTables
    }
}

public struct RemotePlatformConfig: Sendable, Equatable, Codable {
    public var minSupportedBuild: Int
    public var recommendedBuild: Int
    public var minSupportedVersion: String
    public var latestVersion: String
    public var forceUpdateTitle: String
    public var forceUpdateMessage: String
    public var softUpdateMessage: String
    public var storeUrl: String

    public init(
        minSupportedBuild: Int = 1,
        recommendedBuild: Int = 1,
        minSupportedVersion: String = "1.0",
        latestVersion: String = "1.0",
        forceUpdateTitle: String = "Update Required",
        forceUpdateMessage: String = "Please update Ace Kicker from the App Store to continue playing.",
        softUpdateMessage: String = "A newer version of Ace Kicker is available.",
        storeUrl: String = "https://apps.apple.com/app/id6846965652"
    ) {
        self.minSupportedBuild = minSupportedBuild
        self.recommendedBuild = recommendedBuild
        self.minSupportedVersion = minSupportedVersion
        self.latestVersion = latestVersion
        self.forceUpdateTitle = forceUpdateTitle
        self.forceUpdateMessage = forceUpdateMessage
        self.softUpdateMessage = softUpdateMessage
        self.storeUrl = storeUrl
    }

    enum CodingKeys: String, CodingKey {
        case minSupportedBuild = "min_supported_build"
        case recommendedBuild = "recommended_build"
        case minSupportedVersion = "min_supported_version"
        case latestVersion = "latest_version"
        case forceUpdateTitle = "force_update_title"
        case forceUpdateMessage = "force_update_message"
        case softUpdateMessage = "soft_update_message"
        case storeUrl = "store_url"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = RemotePlatformConfig()
        minSupportedBuild = max(1, (try? c.decodeIfPresent(Int.self, forKey: .minSupportedBuild)) ?? d.minSupportedBuild)
        recommendedBuild = max(1, (try? c.decodeIfPresent(Int.self, forKey: .recommendedBuild)) ?? d.recommendedBuild)
        minSupportedVersion = nonEmptyOr(try? c.decodeIfPresent(String.self, forKey: .minSupportedVersion), fallback: d.minSupportedVersion)
        latestVersion = nonEmptyOr(try? c.decodeIfPresent(String.self, forKey: .latestVersion), fallback: d.latestVersion)
        forceUpdateTitle = nonEmptyOr(try? c.decodeIfPresent(String.self, forKey: .forceUpdateTitle), fallback: d.forceUpdateTitle)
        forceUpdateMessage = nonEmptyOr(try? c.decodeIfPresent(String.self, forKey: .forceUpdateMessage), fallback: d.forceUpdateMessage)
        softUpdateMessage = nonEmptyOr(try? c.decodeIfPresent(String.self, forKey: .softUpdateMessage), fallback: d.softUpdateMessage)
        storeUrl = sanitizeRemoteUrl(try? c.decodeIfPresent(String.self, forKey: .storeUrl), fallback: d.storeUrl)
    }
}

public struct RemoteUrlsConfig: Sendable, Equatable, Codable {
    public var termsUrl: String
    public var privacyUrl: String
    public var dataDeletionUrl: String
    public var supportUrl: String
    public var supportEmail: String
    public var shareWebBaseUrl: String
    public var connectivityProbeUrl: String

    public init(
        termsUrl: String = "https://acekicker.app/terms",
        privacyUrl: String = "https://acekicker.app/privacy",
        dataDeletionUrl: String = "https://acekicker.app/data-deletion",
        supportUrl: String = "mailto:support@acekicker.app",
        supportEmail: String = "support@acekicker.app",
        shareWebBaseUrl: String = "https://acekicker.app",
        connectivityProbeUrl: String = "https://cp.cloudflare.com/generate_204"
    ) {
        self.termsUrl = termsUrl
        self.privacyUrl = privacyUrl
        self.dataDeletionUrl = dataDeletionUrl
        self.supportUrl = supportUrl
        self.supportEmail = supportEmail
        self.shareWebBaseUrl = shareWebBaseUrl
        self.connectivityProbeUrl = connectivityProbeUrl
    }

    enum CodingKeys: String, CodingKey {
        case termsUrl = "terms_url"
        case privacyUrl = "privacy_url"
        case dataDeletionUrl = "data_deletion_url"
        case supportUrl = "support_url"
        case supportEmail = "support_email"
        case shareWebBaseUrl = "share_web_base_url"
        case connectivityProbeUrl = "connectivity_probe_url"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = RemoteUrlsConfig()
        termsUrl = sanitizeRemoteUrl(try? c.decodeIfPresent(String.self, forKey: .termsUrl), fallback: d.termsUrl)
        privacyUrl = sanitizeRemoteUrl(try? c.decodeIfPresent(String.self, forKey: .privacyUrl), fallback: d.privacyUrl)
        dataDeletionUrl = sanitizeRemoteUrl(try? c.decodeIfPresent(String.self, forKey: .dataDeletionUrl), fallback: d.dataDeletionUrl)
        supportUrl = sanitizeRemoteUrl(try? c.decodeIfPresent(String.self, forKey: .supportUrl), fallback: d.supportUrl)
        supportEmail = nonEmptyOr(try? c.decodeIfPresent(String.self, forKey: .supportEmail), fallback: d.supportEmail)
        var web = sanitizeRemoteUrl(try? c.decodeIfPresent(String.self, forKey: .shareWebBaseUrl), fallback: d.shareWebBaseUrl)
        while web.hasSuffix("/") { web.removeLast() }
        shareWebBaseUrl = web
        connectivityProbeUrl = sanitizeRemoteUrl(try? c.decodeIfPresent(String.self, forKey: .connectivityProbeUrl), fallback: d.connectivityProbeUrl)
    }
}

public struct RemoteAuthConfig: Sendable, Equatable, Codable {
    public var devLoginEnabled: Bool
    public var ageGateCopy: String
    public var googleEnabled: Bool
    public var appleEnabled: Bool
    public var facebookEnabled: Bool
    public var facebookOauthDialogUrl: String
    public var phoneEnabled: Bool

    public init(
        devLoginEnabled: Bool = false,
        ageGateCopy: String = "Ace Kicker hosts private play-chip poker games with zero real-world cash value. By continuing, you confirm you are at least 18 years old and agree to our Terms of Service and Privacy Policy, including zero tolerance for objectionable content or abusive behavior.",
        googleEnabled: Bool = true,
        appleEnabled: Bool = true,
        facebookEnabled: Bool = false,
        facebookOauthDialogUrl: String = "https://www.facebook.com/v21.0/dialog/oauth",
        phoneEnabled: Bool = true
    ) {
        self.devLoginEnabled = devLoginEnabled
        self.ageGateCopy = ageGateCopy
        self.googleEnabled = googleEnabled
        self.appleEnabled = appleEnabled
        self.facebookEnabled = facebookEnabled
        self.facebookOauthDialogUrl = facebookOauthDialogUrl
        self.phoneEnabled = phoneEnabled
    }

    enum CodingKeys: String, CodingKey {
        case devLoginEnabled = "dev_login_enabled"
        case ageGateCopy = "age_gate_copy"
        case providers
    }
    private struct ProviderNode: Codable {
        var enabled: Bool?
        var oauthDialogUrl: String?
        enum CodingKeys: String, CodingKey {
            case enabled
            case oauthDialogUrl = "oauth_dialog_url"
        }
    }
    private struct ProvidersContainer: Codable {
        var google: ProviderNode?
        var apple: ProviderNode?
        var facebook: ProviderNode?
        var phone: ProviderNode?
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = RemoteAuthConfig()
        devLoginEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .devLoginEnabled)) ?? d.devLoginEnabled
        ageGateCopy = nonEmptyOr(try? c.decodeIfPresent(String.self, forKey: .ageGateCopy), fallback: d.ageGateCopy)
        let prov = try? c.decodeIfPresent(ProvidersContainer.self, forKey: .providers)
        googleEnabled = prov?.google?.enabled ?? d.googleEnabled
        appleEnabled = prov?.apple?.enabled ?? d.appleEnabled
        facebookEnabled = prov?.facebook?.enabled ?? d.facebookEnabled
        facebookOauthDialogUrl = sanitizeRemoteUrl(prov?.facebook?.oauthDialogUrl, fallback: d.facebookOauthDialogUrl)
        phoneEnabled = prov?.phone?.enabled ?? d.phoneEnabled
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(devLoginEnabled, forKey: .devLoginEnabled)
        try c.encode(ageGateCopy, forKey: .ageGateCopy)
        try c.encode(
            ProvidersContainer(
                google: ProviderNode(enabled: googleEnabled),
                apple: ProviderNode(enabled: appleEnabled),
                facebook: ProviderNode(enabled: facebookEnabled, oauthDialogUrl: facebookOauthDialogUrl),
                phone: ProviderNode(enabled: phoneEnabled)
            ),
            forKey: .providers
        )
    }
}

public struct PlatformBoolToggle: Sendable, Equatable, Codable {
    public var ios: Bool
    public var android: Bool
    public init(ios: Bool = false, android: Bool = false) {
        self.ios = ios
        self.android = android
    }
}

public struct PlatformStringCopy: Sendable, Equatable, Codable {
    public var ios: String
    public var android: String
    public init(
        ios: String = "App Store in-app purchases are temporarily unavailable. Please check your connection and pull to refresh.",
        android: String = "Google Play Billing is temporarily unavailable on this device."
    ) {
        self.ios = ios
        self.android = android
    }
}

public struct RemoteBillingRates: Sendable, Equatable, Codable {
    public var hourlyRateCentiCredits: Int64
    public var tickCostCentiCredits: Int64
    public var tickDurationSecs: Int64
    public var starterGrantCentiCredits: Int64
    public var preflightMinCentiCredits: Int64

    public init(
        hourlyRateCentiCredits: Int64 = 100,
        tickCostCentiCredits: Int64 = 25,
        tickDurationSecs: Int64 = 900,
        starterGrantCentiCredits: Int64 = 400,
        preflightMinCentiCredits: Int64 = 100
    ) {
        self.hourlyRateCentiCredits = hourlyRateCentiCredits
        self.tickCostCentiCredits = tickCostCentiCredits
        self.tickDurationSecs = tickDurationSecs
        self.starterGrantCentiCredits = starterGrantCentiCredits
        self.preflightMinCentiCredits = preflightMinCentiCredits
    }

    enum CodingKeys: String, CodingKey {
        case hourlyRateCentiCredits = "hourly_rate_centi_credits"
        case tickCostCentiCredits = "tick_cost_centi_credits"
        case tickDurationSecs = "tick_duration_secs"
        case starterGrantCentiCredits = "starter_grant_centi_credits"
        case preflightMinCentiCredits = "preflight_min_centi_credits"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = RemoteBillingRates()
        hourlyRateCentiCredits = max(1, (try? c.decodeIfPresent(Int64.self, forKey: .hourlyRateCentiCredits)) ?? d.hourlyRateCentiCredits)
        tickCostCentiCredits = max(1, (try? c.decodeIfPresent(Int64.self, forKey: .tickCostCentiCredits)) ?? d.tickCostCentiCredits)
        tickDurationSecs = max(60, (try? c.decodeIfPresent(Int64.self, forKey: .tickDurationSecs)) ?? d.tickDurationSecs)
        starterGrantCentiCredits = max(0, (try? c.decodeIfPresent(Int64.self, forKey: .starterGrantCentiCredits)) ?? d.starterGrantCentiCredits)
        preflightMinCentiCredits = max(0, (try? c.decodeIfPresent(Int64.self, forKey: .preflightMinCentiCredits)) ?? d.preflightMinCentiCredits)
    }
}

public struct RemoteBillingConfig: Sendable, Equatable, Codable {
    public var iapEnabled: PlatformBoolToggle
    public var betaPurchaseEnabled: Bool
    public var promoRedemptionEnabled: PlatformBoolToggle
    public var promoHints: [String]
    public var promoPlaceholder: String
    public var promoBannerCopy: String
    public var iapUnavailableCopy: PlatformStringCopy
    public var iapUnavailableButtonLabel: String
    public var hostingCreditsDisclosure: String
    public var rates: RemoteBillingRates
    public var packSkus: [String]
    public var historyPageSize: Int

    public init(
        iapEnabled: PlatformBoolToggle = PlatformBoolToggle(ios: true, android: true),
        betaPurchaseEnabled: Bool = false,
        promoRedemptionEnabled: PlatformBoolToggle = PlatformBoolToggle(ios: false, android: false),
        promoHints: [String] = [],
        promoPlaceholder: String = "Enter promo code",
        promoBannerCopy: String = "Have a promo or voucher code? Redeem it below to add Hosting Credits.",
        iapUnavailableCopy: PlatformStringCopy = PlatformStringCopy(),
        iapUnavailableButtonLabel: String = "Unavailable",
        hostingCreditsDisclosure: String = HOSTING_CREDITS_DISCLOSURE_COPY,
        rates: RemoteBillingRates = RemoteBillingRates(),
        packSkus: [String] = [],
        historyPageSize: Int = 30
    ) {
        self.iapEnabled = iapEnabled
        self.betaPurchaseEnabled = betaPurchaseEnabled
        self.promoRedemptionEnabled = promoRedemptionEnabled
        self.promoHints = promoHints
        self.promoPlaceholder = promoPlaceholder
        self.promoBannerCopy = promoBannerCopy
        self.iapUnavailableCopy = iapUnavailableCopy
        self.iapUnavailableButtonLabel = iapUnavailableButtonLabel
        self.hostingCreditsDisclosure = hostingCreditsDisclosure
        self.rates = rates
        self.packSkus = packSkus
        self.historyPageSize = historyPageSize
    }

    private struct PackSkuNode: Decodable { let sku: String? }
    enum CodingKeys: String, CodingKey {
        case iapEnabled = "iap_enabled"
        case betaPurchaseEnabled = "beta_purchase_enabled"
        case promoRedemptionEnabled = "promo_redemption_enabled"
        case promoHints = "promo_hints"
        case promoPlaceholder = "promo_placeholder"
        case promoBannerCopy = "promo_banner_copy"
        case iapUnavailableCopy = "iap_unavailable_copy"
        case iapUnavailableButtonLabel = "iap_unavailable_button_label"
        case hostingCreditsDisclosure = "hosting_credits_disclosure"
        case rates
        case packs
        case historyPageSize = "history_page_size"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = RemoteBillingConfig()
        iapEnabled = (try? c.decodeIfPresent(PlatformBoolToggle.self, forKey: .iapEnabled)) ?? d.iapEnabled
        betaPurchaseEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .betaPurchaseEnabled)) ?? d.betaPurchaseEnabled
        promoRedemptionEnabled = (try? c.decodeIfPresent(PlatformBoolToggle.self, forKey: .promoRedemptionEnabled)) ?? d.promoRedemptionEnabled
        promoHints = ((try? c.decodeIfPresent([String].self, forKey: .promoHints)) ?? d.promoHints)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
            .filter { !$0.isEmpty }
        promoPlaceholder = nonEmptyOr(try? c.decodeIfPresent(String.self, forKey: .promoPlaceholder), fallback: d.promoPlaceholder)
        promoBannerCopy = nonEmptyOr(try? c.decodeIfPresent(String.self, forKey: .promoBannerCopy), fallback: d.promoBannerCopy)
        iapUnavailableCopy = (try? c.decodeIfPresent(PlatformStringCopy.self, forKey: .iapUnavailableCopy)) ?? d.iapUnavailableCopy
        iapUnavailableButtonLabel = nonEmptyOr(try? c.decodeIfPresent(String.self, forKey: .iapUnavailableButtonLabel), fallback: d.iapUnavailableButtonLabel)
        hostingCreditsDisclosure = nonEmptyOr(try? c.decodeIfPresent(String.self, forKey: .hostingCreditsDisclosure), fallback: d.hostingCreditsDisclosure)
        rates = (try? c.decodeIfPresent(RemoteBillingRates.self, forKey: .rates)) ?? d.rates
        let rawPacks = (try? c.decodeIfPresent([PackSkuNode].self, forKey: .packs)) ?? []
        packSkus = rawPacks.compactMap { $0.sku?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        historyPageSize = min(100, max(10, (try? c.decodeIfPresent(Int.self, forKey: .historyPageSize)) ?? d.historyPageSize))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(iapEnabled, forKey: .iapEnabled)
        try c.encode(betaPurchaseEnabled, forKey: .betaPurchaseEnabled)
        try c.encode(promoRedemptionEnabled, forKey: .promoRedemptionEnabled)
        try c.encode(promoHints, forKey: .promoHints)
        try c.encode(promoPlaceholder, forKey: .promoPlaceholder)
        try c.encode(promoBannerCopy, forKey: .promoBannerCopy)
        try c.encode(iapUnavailableCopy, forKey: .iapUnavailableCopy)
        try c.encode(iapUnavailableButtonLabel, forKey: .iapUnavailableButtonLabel)
        try c.encode(hostingCreditsDisclosure, forKey: .hostingCreditsDisclosure)
        try c.encode(rates, forKey: .rates)
        try c.encode(historyPageSize, forKey: .historyPageSize)
    }
}

public struct RemoteQuickSeatConfig: Sendable, Equatable, Codable {
    public var enabled: Bool
    public var variants: [String]
    public var defaultVariant: String
    public var allowedSeatCounts: [Int]
    public var defaultMaxSeats: Int
    public var smallBlind: Int64
    public var bigBlind: Int64
    public var reloadAmount: Int64
    public var subtitleCopy: String
    public var lookupMinMs: Int
    public var lookupMaxMs: Int

    public init(
        enabled: Bool = true,
        variants: [String] = ["NLH", "PLO4", "PLO5", "ROE"],
        defaultVariant: String = "NLH",
        allowedSeatCounts: [Int] = [9],
        defaultMaxSeats: Int = 9,
        smallBlind: Int64 = 10,
        bigBlind: Int64 = 20,
        reloadAmount: Int64 = 2000,
        subtitleCopy: String = "Jump straight into a 10/20 table — no invite needed",
        lookupMinMs: Int = 4000,
        lookupMaxMs: Int = 6800
    ) {
        self.enabled = enabled
        self.variants = variants
        self.defaultVariant = defaultVariant
        self.allowedSeatCounts = allowedSeatCounts
        self.defaultMaxSeats = defaultMaxSeats
        self.smallBlind = smallBlind
        self.bigBlind = bigBlind
        self.reloadAmount = reloadAmount
        self.subtitleCopy = subtitleCopy
        self.lookupMinMs = lookupMinMs
        self.lookupMaxMs = lookupMaxMs
    }

    enum CodingKeys: String, CodingKey {
        case enabled, variants
        case defaultVariant = "default_variant"
        case allowedSeatCounts = "allowed_seat_counts"
        case defaultMaxSeats = "default_max_seats"
        case smallBlind = "small_blind"
        case bigBlind = "big_blind"
        case reloadAmount = "reload_amount"
        case subtitleCopy = "subtitle_copy"
        case lookupMinMs = "lookup_min_ms"
        case lookupMaxMs = "lookup_max_ms"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = RemoteQuickSeatConfig()
        let supportedVariants = Set(["NLH", "PLO4", "PLO5", "ROE"])
        enabled = (try? c.decodeIfPresent(Bool.self, forKey: .enabled)) ?? d.enabled
        let v = ((try? c.decodeIfPresent([String].self, forKey: .variants)) ?? d.variants)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
            .filter { supportedVariants.contains($0) }
        variants = v.isEmpty ? d.variants : v
        let rawDefault = (try? c.decodeIfPresent(String.self, forKey: .defaultVariant))?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
        if let rawDefault, variants.contains(rawDefault) {
            defaultVariant = rawDefault
        } else {
            defaultVariant = variants[0]
        }
        let sc = ((try? c.decodeIfPresent([Int].self, forKey: .allowedSeatCounts)) ?? d.allowedSeatCounts).filter { (2...9).contains($0) }
        allowedSeatCounts = sc.isEmpty ? d.allowedSeatCounts : sc
        defaultMaxSeats = min(9, max(2, (try? c.decodeIfPresent(Int.self, forKey: .defaultMaxSeats)) ?? allowedSeatCounts[0]))
        smallBlind = max(1, (try? c.decodeIfPresent(Int64.self, forKey: .smallBlind)) ?? d.smallBlind)
        bigBlind = max(1, (try? c.decodeIfPresent(Int64.self, forKey: .bigBlind)) ?? d.bigBlind)
        reloadAmount = max(1, (try? c.decodeIfPresent(Int64.self, forKey: .reloadAmount)) ?? d.reloadAmount)
        subtitleCopy = nonEmptyOr(try? c.decodeIfPresent(String.self, forKey: .subtitleCopy), fallback: d.subtitleCopy)
        let minMs = min(15_000, max(0, (try? c.decodeIfPresent(Int.self, forKey: .lookupMinMs)) ?? d.lookupMinMs))
        let maxMs = min(15_000, max(minMs, (try? c.decodeIfPresent(Int.self, forKey: .lookupMaxMs)) ?? d.lookupMaxMs))
        lookupMinMs = minMs
        lookupMaxMs = maxMs
    }
}

public struct RemoteWsConfig: Sendable, Equatable, Codable {
    public var heartbeatIntervalMs: Int
    public var staleTimeoutMs: Int
    public var foregroundStaleMs: Int
    public var reconnectMaxBackoffMs: Int

    public init(
        heartbeatIntervalMs: Int = 5_000,
        staleTimeoutMs: Int = 20_000,
        foregroundStaleMs: Int = 12_000,
        reconnectMaxBackoffMs: Int = 8_000
    ) {
        self.heartbeatIntervalMs = heartbeatIntervalMs
        self.staleTimeoutMs = staleTimeoutMs
        self.foregroundStaleMs = foregroundStaleMs
        self.reconnectMaxBackoffMs = reconnectMaxBackoffMs
    }

    enum CodingKeys: String, CodingKey {
        case heartbeatIntervalMs = "heartbeat_interval_ms"
        case staleTimeoutMs = "stale_timeout_ms"
        case foregroundStaleMs = "foreground_stale_ms"
        case reconnectMaxBackoffMs = "reconnect_max_backoff_ms"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = RemoteWsConfig()
        heartbeatIntervalMs = min(30_000, max(2_000, (try? c.decodeIfPresent(Int.self, forKey: .heartbeatIntervalMs)) ?? d.heartbeatIntervalMs))
        staleTimeoutMs = min(60_000, max(8_000, (try? c.decodeIfPresent(Int.self, forKey: .staleTimeoutMs)) ?? d.staleTimeoutMs))
        foregroundStaleMs = min(60_000, max(5_000, (try? c.decodeIfPresent(Int.self, forKey: .foregroundStaleMs)) ?? d.foregroundStaleMs))
        reconnectMaxBackoffMs = min(30_000, max(2_000, (try? c.decodeIfPresent(Int.self, forKey: .reconnectMaxBackoffMs)) ?? d.reconnectMaxBackoffMs))
    }
}

public struct RemoteGrievanceCategory: Sendable, Equatable, Codable, Identifiable {
    public var id: String
    public var label: String
    public init(id: String, label: String) {
        self.id = id
        self.label = label
    }
}

public struct RemoteLimitsConfig: Sendable, Equatable, Codable {
    public var handHistoryPageSize: Int
    public var notificationsPageSize: Int
    public var clubTablesPageSize: Int
    public var chatMaxLength: Int
    public var grievanceCategories: [RemoteGrievanceCategory]
    public var grievanceSubjectMaxLen: Int
    public var grievanceDescriptionMaxLen: Int
    public var ws: RemoteWsConfig

    public init(
        handHistoryPageSize: Int = 50,
        notificationsPageSize: Int = 40,
        clubTablesPageSize: Int = 150,
        chatMaxLength: Int = 120,
        grievanceCategories: [RemoteGrievanceCategory] = [
            RemoteGrievanceCategory(id: "Gameplay", label: "Gameplay"),
            RemoteGrievanceCategory(id: "Billing", label: "Billing"),
            RemoteGrievanceCategory(id: "Moderation", label: "Moderation"),
            RemoteGrievanceCategory(id: "Account", label: "Account"),
            RemoteGrievanceCategory(id: "Other", label: "Other"),
        ],
        grievanceSubjectMaxLen: Int = 120,
        grievanceDescriptionMaxLen: Int = 2000,
        ws: RemoteWsConfig = RemoteWsConfig()
    ) {
        self.handHistoryPageSize = handHistoryPageSize
        self.notificationsPageSize = notificationsPageSize
        self.clubTablesPageSize = clubTablesPageSize
        self.chatMaxLength = chatMaxLength
        self.grievanceCategories = grievanceCategories
        self.grievanceSubjectMaxLen = grievanceSubjectMaxLen
        self.grievanceDescriptionMaxLen = grievanceDescriptionMaxLen
        self.ws = ws
    }

    enum CodingKeys: String, CodingKey {
        case handHistoryPageSize = "hand_history_page_size"
        case notificationsPageSize = "notifications_page_size"
        case clubTablesPageSize = "club_tables_page_size"
        case chatMaxLength = "chat_max_length"
        case grievanceCategories = "grievance_categories"
        case grievanceSubjectMaxLen = "grievance_subject_max_len"
        case grievanceDescriptionMaxLen = "grievance_description_max_len"
        case ws
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = RemoteLimitsConfig()
        handHistoryPageSize = min(100, max(10, (try? c.decodeIfPresent(Int.self, forKey: .handHistoryPageSize)) ?? d.handHistoryPageSize))
        notificationsPageSize = min(100, max(10, (try? c.decodeIfPresent(Int.self, forKey: .notificationsPageSize)) ?? d.notificationsPageSize))
        clubTablesPageSize = min(300, max(20, (try? c.decodeIfPresent(Int.self, forKey: .clubTablesPageSize)) ?? d.clubTablesPageSize))
        chatMaxLength = min(500, max(40, (try? c.decodeIfPresent(Int.self, forKey: .chatMaxLength)) ?? d.chatMaxLength))
        let cats = ((try? c.decodeIfPresent([RemoteGrievanceCategory].self, forKey: .grievanceCategories)) ?? d.grievanceCategories)
            .filter { !$0.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        grievanceCategories = cats.isEmpty ? d.grievanceCategories : cats
        grievanceSubjectMaxLen = min(300, max(32, (try? c.decodeIfPresent(Int.self, forKey: .grievanceSubjectMaxLen)) ?? d.grievanceSubjectMaxLen))
        grievanceDescriptionMaxLen = min(10_000, max(200, (try? c.decodeIfPresent(Int.self, forKey: .grievanceDescriptionMaxLen)) ?? d.grievanceDescriptionMaxLen))
        ws = (try? c.decodeIfPresent(RemoteWsConfig.self, forKey: .ws)) ?? d.ws
    }
}

public enum AppGateState: Sendable, Equatable {
    case none
    case softUpdate(recommendedBuild: Int, message: String, storeUrl: String)
    case forceUpdate(title: String, message: String, storeUrl: String, supportUrl: String)
    case maintenance(title: String, message: String, supportUrl: String)
}

public struct RemoteTableLimitsConfig: Sendable, Equatable, Codable {
    public var clubPoolMaxBps: Int

    public init(clubPoolMaxBps: Int = 1000) {
        self.clubPoolMaxBps = clubPoolMaxBps
    }

    enum CodingKeys: String, CodingKey {
        case clubPoolMaxBps = "club_pool_max_bps"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        clubPoolMaxBps = min(1000, max(0, (try? c.decodeIfPresent(Int.self, forKey: .clubPoolMaxBps)) ?? 1000))
    }
}

public struct RemoteTablesConfig: Sendable, Equatable, Codable {
    public var clubPoolEnabled: Bool
    public var limits: RemoteTableLimitsConfig

    public var clubPoolMaxBps: Int { limits.clubPoolMaxBps }

    public init(
        clubPoolEnabled: Bool = false,
        limits: RemoteTableLimitsConfig = RemoteTableLimitsConfig()
    ) {
        self.clubPoolEnabled = clubPoolEnabled
        self.limits = limits
    }

    enum CodingKeys: String, CodingKey {
        case clubPoolEnabled = "club_pool_enabled"
        case limits
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        clubPoolEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .clubPoolEnabled)) ?? false
        limits = (try? c.decodeIfPresent(RemoteTableLimitsConfig.self, forKey: .limits)) ?? RemoteTableLimitsConfig()
    }
}

public struct RemoteTournamentsConfig: Sendable, Equatable, Codable {
    public var enabled: Bool
    public var maxPlayers: Int
    public var maxTablesPerTournament: Int

    public init(
        enabled: Bool = false,
        maxPlayers: Int = 90,
        maxTablesPerTournament: Int = 10
    ) {
        self.enabled = enabled
        self.maxPlayers = maxPlayers
        self.maxTablesPerTournament = maxTablesPerTournament
    }

    enum CodingKeys: String, CodingKey {
        case enabled
        case maxPlayers = "max_players"
        case maxTablesPerTournament = "max_tables_per_tournament"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = RemoteTournamentsConfig()
        enabled = (try? c.decodeIfPresent(Bool.self, forKey: .enabled)) ?? d.enabled
        maxPlayers = min(500, max(2, (try? c.decodeIfPresent(Int.self, forKey: .maxPlayers)) ?? d.maxPlayers))
        maxTablesPerTournament = min(100, max(1, (try? c.decodeIfPresent(Int.self, forKey: .maxTablesPerTournament)) ?? d.maxTablesPerTournament))
    }
}

public struct RemoteStatsConfig: Sendable, Equatable, Codable {
    public var enabled: Bool
    public var opponentHudEnabled: Bool
    public var minHandsForArchetype: Int
    public var minHandsForReliable: Int
    public var proTrialDays: Int
    public var creditPass24hCostCenti: Int64
    public var creditPass7dCostCenti: Int64
    public var creditPass30dCostCenti: Int64
    public var proMonthlySku: String
    public var proAnnualSku: String

    public init(
        enabled: Bool = false,
        opponentHudEnabled: Bool = true,
        minHandsForArchetype: Int = 30,
        minHandsForReliable: Int = 100,
        proTrialDays: Int = 7,
        creditPass24hCostCenti: Int64 = 200,
        creditPass7dCostCenti: Int64 = 500,
        creditPass30dCostCenti: Int64 = 1500,
        proMonthlySku: String = "",
        proAnnualSku: String = ""
    ) {
        self.enabled = enabled
        self.opponentHudEnabled = opponentHudEnabled
        self.minHandsForArchetype = minHandsForArchetype
        self.minHandsForReliable = minHandsForReliable
        self.proTrialDays = proTrialDays
        self.creditPass24hCostCenti = creditPass24hCostCenti
        self.creditPass7dCostCenti = creditPass7dCostCenti
        self.creditPass30dCostCenti = creditPass30dCostCenti
        self.proMonthlySku = proMonthlySku
        self.proAnnualSku = proAnnualSku
    }

    enum CodingKeys: String, CodingKey {
        case enabled
        case opponentHudEnabled = "opponent_hud_enabled"
        case minHandsForArchetype = "min_hands_for_archetype"
        case minHandsForReliable = "min_hands_for_reliable"
        case proTrialDays = "pro_trial_days"
        case creditPass24hCostCenti = "credit_pass_24h_cost_centi"
        case creditPass7dCostCenti = "credit_pass_7d_cost_centi"
        case creditPass30dCostCenti = "credit_pass_30d_cost_centi"
        case proMonthlySku = "pro_monthly_sku"
        case proAnnualSku = "pro_annual_sku"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = RemoteStatsConfig()
        enabled = (try? c.decodeIfPresent(Bool.self, forKey: .enabled)) ?? d.enabled
        opponentHudEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .opponentHudEnabled)) ?? d.opponentHudEnabled
        minHandsForArchetype = max(1, (try? c.decodeIfPresent(Int.self, forKey: .minHandsForArchetype)) ?? d.minHandsForArchetype)
        minHandsForReliable = max(minHandsForArchetype, (try? c.decodeIfPresent(Int.self, forKey: .minHandsForReliable)) ?? d.minHandsForReliable)
        proTrialDays = max(1, (try? c.decodeIfPresent(Int.self, forKey: .proTrialDays)) ?? d.proTrialDays)
        creditPass24hCostCenti = max(0, (try? c.decodeIfPresent(Int64.self, forKey: .creditPass24hCostCenti)) ?? d.creditPass24hCostCenti)
        creditPass7dCostCenti = max(0, (try? c.decodeIfPresent(Int64.self, forKey: .creditPass7dCostCenti)) ?? d.creditPass7dCostCenti)
        creditPass30dCostCenti = max(0, (try? c.decodeIfPresent(Int64.self, forKey: .creditPass30dCostCenti)) ?? d.creditPass30dCostCenti)
        proMonthlySku = ((try? c.decodeIfPresent(String.self, forKey: .proMonthlySku)) ?? d.proMonthlySku).trimmingCharacters(in: .whitespacesAndNewlines)
        proAnnualSku = ((try? c.decodeIfPresent(String.self, forKey: .proAnnualSku)) ?? d.proAnnualSku).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public struct RemoteClubBookConfig: Sendable, Equatable, Codable {
    public var enabled: Bool

    public init(enabled: Bool = false) {
        self.enabled = enabled
    }

    enum CodingKeys: String, CodingKey {
        case enabled
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = (try? c.decodeIfPresent(Bool.self, forKey: .enabled)) ?? false
    }
}

public struct RemoteConfig: Sendable, Equatable, Codable {
    public static let `default` = RemoteConfig()

    public var schemaVersion: Int
    public var configVersion: Int64
    public var ttlSecs: Int64
    public var maintenance: RemoteMaintenanceConfig
    public var ios: RemotePlatformConfig
    public var urls: RemoteUrlsConfig
    public var auth: RemoteAuthConfig
    public var billing: RemoteBillingConfig
    public var quickSeat: RemoteQuickSeatConfig
    public var tables: RemoteTablesConfig
    public var tournaments: RemoteTournamentsConfig
    public var clubBook: RemoteClubBookConfig
    public var stats: RemoteStatsConfig
    public var limits: RemoteLimitsConfig

    public init(
        schemaVersion: Int = 1,
        configVersion: Int64 = 1,
        ttlSecs: Int64 = 60,
        maintenance: RemoteMaintenanceConfig = RemoteMaintenanceConfig(),
        ios: RemotePlatformConfig = RemotePlatformConfig(),
        urls: RemoteUrlsConfig = RemoteUrlsConfig(),
        auth: RemoteAuthConfig = RemoteAuthConfig(),
        billing: RemoteBillingConfig = RemoteBillingConfig(),
        quickSeat: RemoteQuickSeatConfig = RemoteQuickSeatConfig(),
        tables: RemoteTablesConfig = RemoteTablesConfig(),
        tournaments: RemoteTournamentsConfig = RemoteTournamentsConfig(),
        clubBook: RemoteClubBookConfig = RemoteClubBookConfig(),
        stats: RemoteStatsConfig = RemoteStatsConfig(),
        limits: RemoteLimitsConfig = RemoteLimitsConfig()
    ) {
        self.schemaVersion = schemaVersion
        self.configVersion = configVersion
        self.ttlSecs = ttlSecs
        self.maintenance = maintenance
        self.ios = ios
        self.urls = urls
        self.auth = auth
        self.billing = billing
        self.quickSeat = quickSeat
        self.tables = tables
        self.tournaments = tournaments
        self.clubBook = clubBook
        self.stats = stats
        self.limits = limits
    }

    private struct PlatformsNode: Codable { var ios: RemotePlatformConfig? }
    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case configVersion = "config_version"
        case ttlSecs = "ttl_secs"
        case maintenance, platforms, urls, auth, billing
        case quickSeat = "quick_seat"
        case tables
        case tournaments
        case clubBook = "club_book"
        case stats
        case limits
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = RemoteConfig.default
        schemaVersion = (try? c.decodeIfPresent(Int.self, forKey: .schemaVersion)) ?? d.schemaVersion
        configVersion = (try? c.decodeIfPresent(Int64.self, forKey: .configVersion)) ?? d.configVersion
        ttlSecs = min(3600, max(15, (try? c.decodeIfPresent(Int64.self, forKey: .ttlSecs)) ?? d.ttlSecs))
        maintenance = (try? c.decodeIfPresent(RemoteMaintenanceConfig.self, forKey: .maintenance)) ?? d.maintenance
        ios = (try? c.decodeIfPresent(PlatformsNode.self, forKey: .platforms))?.ios ?? d.ios
        urls = (try? c.decodeIfPresent(RemoteUrlsConfig.self, forKey: .urls)) ?? d.urls
        auth = (try? c.decodeIfPresent(RemoteAuthConfig.self, forKey: .auth)) ?? d.auth
        billing = (try? c.decodeIfPresent(RemoteBillingConfig.self, forKey: .billing)) ?? d.billing
        quickSeat = (try? c.decodeIfPresent(RemoteQuickSeatConfig.self, forKey: .quickSeat)) ?? d.quickSeat
        tables = (try? c.decodeIfPresent(RemoteTablesConfig.self, forKey: .tables)) ?? d.tables
        tournaments = (try? c.decodeIfPresent(RemoteTournamentsConfig.self, forKey: .tournaments)) ?? d.tournaments
        clubBook = (try? c.decodeIfPresent(RemoteClubBookConfig.self, forKey: .clubBook)) ?? d.clubBook
        stats = (try? c.decodeIfPresent(RemoteStatsConfig.self, forKey: .stats)) ?? d.stats
        limits = (try? c.decodeIfPresent(RemoteLimitsConfig.self, forKey: .limits)) ?? d.limits
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(schemaVersion, forKey: .schemaVersion)
        try c.encode(configVersion, forKey: .configVersion)
        try c.encode(ttlSecs, forKey: .ttlSecs)
        try c.encode(maintenance, forKey: .maintenance)
        try c.encode(PlatformsNode(ios: ios), forKey: .platforms)
        try c.encode(urls, forKey: .urls)
        try c.encode(auth, forKey: .auth)
        try c.encode(billing, forKey: .billing)
        try c.encode(quickSeat, forKey: .quickSeat)
        try c.encode(tables, forKey: .tables)
        try c.encode(tournaments, forKey: .tournaments)
        try c.encode(clubBook, forKey: .clubBook)
        try c.encode(stats, forKey: .stats)
        try c.encode(limits, forKey: .limits)
    }

    public func evaluateAppGate(currentBuild: Int, isInActiveTable: Bool) -> AppGateState {
        if maintenance.enabled && !(maintenance.allowActiveTables && isInActiveTable) {
            return .maintenance(
                title: maintenance.title,
                message: maintenance.message,
                supportUrl: urls.supportUrl
            )
        }
        if currentBuild < ios.minSupportedBuild {
            return .forceUpdate(
                title: ios.forceUpdateTitle,
                message: ios.forceUpdateMessage,
                storeUrl: ios.storeUrl,
                supportUrl: urls.supportUrl
            )
        }
        if currentBuild < ios.recommendedBuild {
            return .softUpdate(
                recommendedBuild: ios.recommendedBuild,
                message: ios.softUpdateMessage,
                storeUrl: ios.storeUrl
            )
        }
        return .none
    }
}

public enum RemoteConfigFetchResult: Sendable {
    case updated(rawJson: String, config: RemoteConfig, etag: String?)
    case notModified
    case failure(String)
}

private func nonEmptyOr(_ raw: String?, fallback: String) -> String {
    let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return trimmed.isEmpty ? fallback : trimmed
}

private func sanitizeRemoteUrl(_ raw: String?, fallback: String) -> String {
    let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    if trimmed.isEmpty { return fallback }
    let lower = trimmed.lowercased()
    return (lower.hasPrefix("https://") || lower.hasPrefix("mailto:")) ? trimmed : fallback
}

@MainActor
public final class RemoteConfigStore: ObservableObject {
    @Published public private(set) var config: RemoteConfig = .default

    private let defaults: UserDefaults
    private var loadedKey: String = ""
    private var cachedEtag: String?
    private var lastFetchedAtMs: Double = 0
    private static let dismissedSoftKey = "club_poker.remote_config.dismissed_soft_build"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    private func keyForServer(_ serverUrl: String) -> String {
        let normalized = ServerEnvironment.normalizeKey(serverUrl)
        var hash: UInt64 = 14695981039346656037
        for byte in normalized.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1099511628211
        }
        return String(format: "club_poker.remote_config.%016llx", hash)
    }

    @discardableResult
    public func loadForServer(_ serverUrl: String) -> RemoteConfig {
        let key = keyForServer(serverUrl)
        if key == loadedKey { return config }
        loadedKey = key
        cachedEtag = defaults.string(forKey: "\(key).etag")
        lastFetchedAtMs = defaults.double(forKey: "\(key).ts")
        if let raw = defaults.string(forKey: "\(key).json"),
           let data = raw.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(RemoteConfig.self, from: data)
        {
            config = decoded
        } else {
            config = .default
        }
        return config
    }

    public func isSoftUpdateDismissed(_ recommendedBuild: Int) -> Bool {
        defaults.integer(forKey: Self.dismissedSoftKey) >= recommendedBuild
    }

    public func dismissSoftUpdate(_ recommendedBuild: Int) {
        defaults.set(recommendedBuild, forKey: Self.dismissedSoftKey)
    }

    @discardableResult
    public func refresh(
        api: PokerApiClient,
        serverUrl: String,
        force: Bool = false
    ) async -> RemoteConfig {
        loadForServer(serverUrl)
        let nowMs = Date().timeIntervalSince1970 * 1000
        let ttlMs = Double(config.ttlSecs) * 1000
        if !force && lastFetchedAtMs > 0 && (nowMs - lastFetchedAtMs) < ttlMs {
            return config
        }
        let key = keyForServer(serverUrl)
        let result = await api.fetchRemoteConfig(serverUrl: serverUrl, etag: cachedEtag)
        switch result {
        case let .updated(rawJson, updatedConfig, etag):
            cachedEtag = etag
            lastFetchedAtMs = nowMs
            config = updatedConfig
            defaults.set(rawJson, forKey: "\(key).json")
            if let etag { defaults.set(etag, forKey: "\(key).etag") }
            defaults.set(nowMs, forKey: "\(key).ts")
        case .notModified:
            lastFetchedAtMs = nowMs
            defaults.set(nowMs, forKey: "\(key).ts")
        case .failure:
            break
        }
        return config
    }
}

public let statsVariantFilterOptions: [(id: String, label: String)] = [
    ("all", "All"),
    ("Nlh", "NLH"),
    ("Plo4", "PLO4"),
    ("Plo5", "PLO5"),
]

public extension UserPreferencesStore {
    private static let clubScheduleTimezonePrefix = "club_schedule_tz_"

    func clubScheduleTimezone(clubId: Int64) -> String? {
        guard clubId > 0 else { return nil }
        let raw = UserDefaults.standard.string(forKey: "\(Self.clubScheduleTimezonePrefix)\(clubId)")?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let raw, !raw.isEmpty, TimeZone(identifier: raw) != nil else { return nil }
        return raw
    }

    func setClubScheduleTimezone(clubId: Int64, timezoneId: String) {
        guard clubId > 0 else { return }
        let trimmed = timezoneId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, TimeZone(identifier: trimmed) != nil else { return }
        UserDefaults.standard.set(trimmed, forKey: "\(Self.clubScheduleTimezonePrefix)\(clubId)")
    }
}
