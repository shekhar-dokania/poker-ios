import CryptoKit
import Foundation

// MARK: - Auth & Profile DTOs

public struct GoogleProviderConfig: Sendable, Equatable {
    public var enabled: Bool
    public var clientId: String?
    public var iosClientId: String?
    public var androidClientId: String?
    public var redirectUri: String?
    public var scopes: [String]

    public init(
        enabled: Bool = false,
        clientId: String? = nil,
        iosClientId: String? = nil,
        androidClientId: String? = nil,
        redirectUri: String? = nil,
        scopes: [String] = ["openid", "email", "profile"]
    ) {
        self.enabled = enabled
        self.clientId = clientId
        self.iosClientId = iosClientId
        self.androidClientId = androidClientId
        self.redirectUri = redirectUri
        self.scopes = scopes
    }
}

public struct AppleProviderConfig: Sendable, Equatable {
    public var enabled: Bool
    public var serviceId: String?
    public var bundleId: String?
    public var redirectUri: String?
    public var scopes: [String]

    public init(
        enabled: Bool = false,
        serviceId: String? = nil,
        bundleId: String? = nil,
        redirectUri: String? = nil,
        scopes: [String] = ["name", "email"]
    ) {
        self.enabled = enabled
        self.serviceId = serviceId
        self.bundleId = bundleId
        self.redirectUri = redirectUri
        self.scopes = scopes
    }
}

public struct FacebookProviderConfig: Sendable, Equatable {
    public var enabled: Bool
    public var appId: String?
    public var redirectUri: String?
    public var oauthSupported: Bool
    public var limitedLoginSupported: Bool
    public var scopes: [String]

    public init(
        enabled: Bool = false,
        appId: String? = nil,
        redirectUri: String? = nil,
        oauthSupported: Bool = false,
        limitedLoginSupported: Bool = false,
        scopes: [String] = ["public_profile", "email"]
    ) {
        self.enabled = enabled
        self.appId = appId
        self.redirectUri = redirectUri
        self.oauthSupported = oauthSupported
        self.limitedLoginSupported = limitedLoginSupported
        self.scopes = scopes
    }
}

public struct PhoneProviderConfig: Sendable, Equatable {
    public var enabled: Bool
    public var otpLength: Int
    public var resendCooldownSecs: Int
    public var allowedCountryCodes: [String]
    public var indiaDltEnabled: Bool
    public var defaultCountryCode: String

    public init(
        enabled: Bool = false,
        otpLength: Int = 6,
        resendCooldownSecs: Int = 60,
        allowedCountryCodes: [String] = [],
        indiaDltEnabled: Bool = false,
        defaultCountryCode: String = "1"
    ) {
        self.enabled = enabled
        self.otpLength = otpLength
        self.resendCooldownSecs = resendCooldownSecs
        self.allowedCountryCodes = allowedCountryCodes
        self.indiaDltEnabled = indiaDltEnabled
        self.defaultCountryCode = defaultCountryCode
    }
}

public struct PhoneOtpDispatchResponse: Sendable, Equatable {
    public var sent: Bool
    public var phoneMasked: String
    public var expiresInSecs: Int
    public var resendCooldownSecs: Int

    public init(
        sent: Bool = true,
        phoneMasked: String,
        expiresInSecs: Int = 300,
        resendCooldownSecs: Int = 60
    ) {
        self.sent = sent
        self.phoneMasked = phoneMasked
        self.expiresInSecs = expiresInSecs
        self.resendCooldownSecs = resendCooldownSecs
    }
}

public struct PhoneLinkResponse: Sendable, Equatable {
    public var linked: Bool
    public var userId: Int64
    public var phoneMasked: String

    public init(linked: Bool = true, userId: Int64, phoneMasked: String) {
        self.linked = linked
        self.userId = userId
        self.phoneMasked = phoneMasked
    }
}

public struct AuthProvidersResponse: Sendable, Equatable {
    public var devLoginEnabled: Bool
    public var google: GoogleProviderConfig
    public var apple: AppleProviderConfig
    public var facebook: FacebookProviderConfig
    public var phone: PhoneProviderConfig

    public init(
        devLoginEnabled: Bool = true,
        google: GoogleProviderConfig = GoogleProviderConfig(),
        apple: AppleProviderConfig = AppleProviderConfig(),
        facebook: FacebookProviderConfig = FacebookProviderConfig(),
        phone: PhoneProviderConfig = PhoneProviderConfig()
    ) {
        self.devLoginEnabled = devLoginEnabled
        self.google = google
        self.apple = apple
        self.facebook = facebook
        self.phone = phone
    }
}

public struct LogoutResponse: Sendable, Equatable {
    public var loggedOut: Bool
    public var revokedSessions: Int64

    public init(loggedOut: Bool = true, revokedSessions: Int64 = 0) {
        self.loggedOut = loggedOut
        self.revokedSessions = revokedSessions
    }
}

public struct AuthResponse: Sendable, Equatable {
    public var accessToken: String
    public var userId: Int64
    public var displayName: String
    public var ageVerified: Bool
    public var isNewUser: Bool
    public var avatarId: String?
    public var expiresAtSecs: Int64?
    public var refreshToken: String?
    public var refreshExpiresAtSecs: Int64?
    public var sessionId: String?
    public var provider: String?

    public init(
        accessToken: String,
        userId: Int64,
        displayName: String,
        ageVerified: Bool,
        isNewUser: Bool,
        avatarId: String? = nil,
        expiresAtSecs: Int64? = nil,
        refreshToken: String? = nil,
        refreshExpiresAtSecs: Int64? = nil,
        sessionId: String? = nil,
        provider: String? = nil
    ) {
        self.accessToken = accessToken
        self.userId = userId
        self.displayName = displayName
        self.ageVerified = ageVerified
        self.isNewUser = isNewUser
        self.avatarId = avatarId
        self.expiresAtSecs = expiresAtSecs
        self.refreshToken = refreshToken
        self.refreshExpiresAtSecs = refreshExpiresAtSecs
        self.sessionId = sessionId
        self.provider = provider
    }
}

public struct UserProfileResponse: Sendable, Equatable {
    public var userId: Int64
    public var displayName: String
    public var ageVerified: Bool
    public var avatarId: String?
    public var phoneMasked: String?

    public init(
        userId: Int64,
        displayName: String,
        ageVerified: Bool,
        avatarId: String? = nil,
        phoneMasked: String? = nil
    ) {
        self.userId = userId
        self.displayName = displayName
        self.ageVerified = ageVerified
        self.avatarId = avatarId
        self.phoneMasked = phoneMasked
    }
}

public struct UserProfileUpdateResult: Sendable, Equatable {
    public var displayName: String
    public var avatarId: String?

    public init(displayName: String, avatarId: String? = nil) {
        self.displayName = displayName
        self.avatarId = avatarId
    }
}

// MARK: - Club DTOs

public struct ClubSummary: Sendable, Equatable {
    public var clubId: Int64
    public var name: String
    public var ownerId: Int64
    public var role: String
    public var nickname: String
    public var status: String
    public var allowMembersToHost: Bool
    public var showLedgerToAll: Bool

    public init(
        clubId: Int64,
        name: String,
        ownerId: Int64 = 0,
        role: String = "Member",
        nickname: String = "",
        status: String = "Active",
        allowMembersToHost: Bool = false,
        showLedgerToAll: Bool = false
    ) {
        self.clubId = clubId
        self.name = name
        self.ownerId = ownerId
        self.role = role
        self.nickname = nickname
        self.status = status
        self.allowMembersToHost = allowMembersToHost
        self.showLedgerToAll = showLedgerToAll
    }
}

public struct ClubSettings: Sendable, Equatable {
    public var clubId: Int64
    public var name: String?
    public var allowMembersToHost: Bool
    public var showLedgerToAll: Bool
    public var showMembersToAll: Bool
    public var autoApproveJoinRequests: Bool
    public var allowStraddles: Bool
    public var allowRunItTwice: Bool
    public var allowRabbitHunt: Bool
    public var allowBombPots: Bool
    public var defaultClubPoolBps: Int
    public var defaultClubPoolCapChips: Int64
    public var defaultClubPoolNoFlopNoDrop: Bool
    public var allowOpponentHud: Bool
    public var clubBankrollEnabled: Bool

    public init(
        clubId: Int64 = 0,
        name: String? = nil,
        allowMembersToHost: Bool = false,
        showLedgerToAll: Bool = false,
        showMembersToAll: Bool = false,
        autoApproveJoinRequests: Bool = false,
        allowStraddles: Bool = true,
        allowRunItTwice: Bool = true,
        allowRabbitHunt: Bool = true,
        allowBombPots: Bool = true,
        defaultClubPoolBps: Int = 0,
        defaultClubPoolCapChips: Int64 = 0,
        defaultClubPoolNoFlopNoDrop: Bool = true,
        allowOpponentHud: Bool = true,
        clubBankrollEnabled: Bool = false
    ) {
        self.clubId = clubId
        self.name = name
        self.allowMembersToHost = allowMembersToHost
        self.showLedgerToAll = showLedgerToAll
        self.showMembersToAll = showMembersToAll
        self.autoApproveJoinRequests = autoApproveJoinRequests
        self.allowStraddles = allowStraddles
        self.allowRunItTwice = allowRunItTwice
        self.allowRabbitHunt = allowRabbitHunt
        self.allowBombPots = allowBombPots
        self.defaultClubPoolBps = defaultClubPoolBps
        self.defaultClubPoolCapChips = defaultClubPoolCapChips
        self.defaultClubPoolNoFlopNoDrop = defaultClubPoolNoFlopNoDrop
        self.allowOpponentHud = allowOpponentHud
        self.clubBankrollEnabled = clubBankrollEnabled
    }
}

public func formatPlayerDisplayName(_ raw: String) -> String {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty { return "Player" }
    if trimmed == "Deleted User" || trimmed.hasPrefix("Player #") { return trimmed }
    let separators = CharacterSet(charactersIn: ".,_-+/\\")
    var replaced = ""
    for scalar in trimmed.unicodeScalars {
        if separators.contains(scalar) {
            replaced.append(" ")
        } else if CharacterSet.alphanumerics.contains(scalar) || CharacterSet.whitespaces.contains(scalar) {
            replaced.append(Character(scalar))
        } else {
            replaced.append(" ")
        }
    }
    let words = replaced.split(whereSeparator: { $0.isWhitespace }).map { word -> String in
        let s = String(word)
        guard let first = s.first else { return "" }
        let rest = String(s.dropFirst())
        let hasLower = rest.contains(where: { $0.isLowercase })
        let hasUpper = rest.contains(where: { $0.isUppercase })
        let tail = (hasLower && hasUpper) ? rest : rest.lowercased()
        return String(first).uppercased() + tail
    }
    if words.isEmpty { return trimmed }
    return String(words.joined(separator: " ").prefix(32)).trimmingCharacters(in: .whitespaces)
}

public struct CreatedClub: Sendable, Equatable {
    public var clubId: Int64
    public var name: String

    public init(clubId: Int64, name: String) {
        self.clubId = clubId
        self.name = name
    }
}

public struct ClubInviteResponse: Sendable, Equatable {
    public var inviteId: Int64
    public var clubId: Int64
    public var clubCode: String
    public var inviteUrl: String
    public var deepLink: String
    public var usesCount: Int

    public init(
        inviteId: Int64,
        clubId: Int64,
        clubCode: String,
        inviteUrl: String,
        deepLink: String,
        usesCount: Int = 0
    ) {
        self.inviteId = inviteId
        self.clubId = clubId
        self.clubCode = clubCode
        self.inviteUrl = inviteUrl
        self.deepLink = deepLink
        self.usesCount = usesCount
    }
}

public struct ClubMemberView: Sendable, Equatable {
    public var userId: Int64
    public var nickname: String
    public var role: String
    public var status: String
    public var joinedAtSecs: Int64
    public var avatarId: String?
    public var nicknameLocked: Bool

    public init(
        userId: Int64,
        nickname: String,
        role: String,
        status: String,
        joinedAtSecs: Int64 = 0,
        avatarId: String? = nil,
        nicknameLocked: Bool = false
    ) {
        self.userId = userId
        self.nickname = nickname
        self.role = role
        self.status = status
        self.joinedAtSecs = joinedAtSecs
        self.avatarId = avatarId
        self.nicknameLocked = nicknameLocked
    }
}

public struct ClubNicknameUpdateResult: Sendable, Equatable {
    public var clubId: Int64
    public var userId: Int64
    public var nickname: String
    public var nicknameLocked: Bool

    public init(
        clubId: Int64,
        userId: Int64,
        nickname: String,
        nicknameLocked: Bool = false
    ) {
        self.clubId = clubId
        self.userId = userId
        self.nickname = nickname
        self.nicknameLocked = nicknameLocked
    }
}

public typealias ClubMemberItem = ClubMemberView

public struct ClubMembersResponse: Sendable, Equatable {
    public var clubId: Int64
    public var members: [ClubMemberView]
    public var pendingRequests: [ClubMemberView]

    public init(clubId: Int64, members: [ClubMemberView], pendingRequests: [ClubMemberView]) {
        self.clubId = clubId
        self.members = members
        self.pendingRequests = pendingRequests
    }
}

// MARK: - Notifications & Push DTOs

public struct NotificationItem: Sendable, Equatable, Identifiable {
    public let notificationId: Int64
    public let kind: String
    public let clubId: Int64?
    public let tableId: Int64?
    public let tournamentId: Int64?
    public let title: String
    public let body: String
    public var isRead: Bool
    public let createdAtSecs: Int64
    public var actionRequired: Bool
    public var resolvedAtSecs: Int64?
    public var resolutionLabel: String?
    public let applicantUserId: Int64?

    public var id: Int64 { notificationId }
    public var isActionablePending: Bool {
        actionRequired && !isRead && resolvedAtSecs == nil
    }

    public init(
        notificationId: Int64,
        kind: String,
        clubId: Int64? = nil,
        tableId: Int64? = nil,
        tournamentId: Int64? = nil,
        title: String,
        body: String,
        isRead: Bool = false,
        createdAtSecs: Int64 = 0,
        actionRequired: Bool = false,
        resolvedAtSecs: Int64? = nil,
        resolutionLabel: String? = nil,
        applicantUserId: Int64? = nil
    ) {
        self.notificationId = notificationId
        self.kind = kind
        self.clubId = clubId
        self.tableId = tableId
        self.tournamentId = tournamentId
        self.title = title
        self.body = body
        self.isRead = isRead
        self.createdAtSecs = createdAtSecs
        self.actionRequired = actionRequired
        self.resolvedAtSecs = resolvedAtSecs
        self.resolutionLabel = resolutionLabel
        self.applicantUserId = applicantUserId
    }
}

public struct NotificationsResponse: Sendable, Equatable {
    public var unreadCount: Int
    public var actionRequiredCount: Int
    public var notifications: [NotificationItem]

    public init(
        unreadCount: Int = 0,
        actionRequiredCount: Int = 0,
        notifications: [NotificationItem] = []
    ) {
        self.unreadCount = unreadCount
        self.actionRequiredCount = actionRequiredCount
        self.notifications = notifications
    }
}

public struct NotificationPreferences: Sendable, Equatable {
    public var clubTableStarted: Bool
    public var clubJoinRequests: Bool
    public var membershipUpdates: Bool
    public var ledgerUpdates: Bool
    public var tableAlerts: Bool
    public var mutedClubIds: [Int64]

    public init(
        clubTableStarted: Bool = true,
        clubJoinRequests: Bool = true,
        membershipUpdates: Bool = true,
        ledgerUpdates: Bool = true,
        tableAlerts: Bool = true,
        mutedClubIds: [Int64] = []
    ) {
        self.clubTableStarted = clubTableStarted
        self.clubJoinRequests = clubJoinRequests
        self.membershipUpdates = membershipUpdates
        self.ledgerUpdates = ledgerUpdates
        self.tableAlerts = tableAlerts
        self.mutedClubIds = mutedClubIds
    }
}

public struct PushTokenRequest: Sendable, Equatable {
    public var platform: String
    public var token: String
    public var apnsEnvironment: String?

    public init(platform: String, token: String, apnsEnvironment: String? = nil) {
        self.platform = platform
        self.token = token
        self.apnsEnvironment = apnsEnvironment
    }
}

public enum NotificationDeepLinkTarget: Sendable, Equatable {
    case openTable(tableId: Int64)
    case openTournament(clubId: Int64, tournamentId: Int64, openPlayers: Bool = false)
    case openClubMembers(clubId: Int64)
    case openClubDetail(clubId: Int64)
    case openClubLedger(clubId: Int64)
    case openBilling
    case openClubs
    case openLobby
}

public func resolveNotificationDeepLink(
    kind: String,
    clubId: Int64?,
    tableId: Int64?,
    tournamentId: Int64? = nil
) -> NotificationDeepLinkTarget {
    switch kind {
    case "TOURNAMENT_STARTED", "TOURNAMENT_RESUMED", "TOURNAMENT_TABLE_MOVED", "TOURNAMENT_FINAL_TABLE":
        if let tableId, tableId > 0 {
            return .openTable(tableId: tableId)
        }
        if let clubId, clubId > 0, let tournamentId, tournamentId > 0 {
            return .openTournament(clubId: clubId, tournamentId: tournamentId)
        }
        if let clubId, clubId > 0 {
            return .openClubDetail(clubId: clubId)
        }
        return .openLobby
    case "TOURNAMENT_ENTRY_REQUEST":
        if let clubId, clubId > 0, let tournamentId, tournamentId > 0 {
            return .openTournament(clubId: clubId, tournamentId: tournamentId, openPlayers: true)
        }
        if let tableId, tableId > 0 {
            return .openTable(tableId: tableId)
        }
        if let clubId, clubId > 0 {
            return .openClubDetail(clubId: clubId)
        }
        return .openClubs
    case "TOURNAMENT_CREATED", "TOURNAMENT_STARTING_SOON",
         "TOURNAMENT_ENTRY_APPROVED", "TOURNAMENT_ENTRY_REJECTED",
         "TOURNAMENT_ENTRY_REMOVED", "TOURNAMENT_ANNOUNCEMENT", "TOURNAMENT_CANCELLED", "TOURNAMENT_FINISHED":
        if let clubId, clubId > 0, let tournamentId, tournamentId > 0 {
            return .openTournament(clubId: clubId, tournamentId: tournamentId)
        }
        if let tableId, tableId > 0 {
            return .openTable(tableId: tableId)
        }
        if let clubId, clubId > 0 {
            return .openClubDetail(clubId: clubId)
        }
        return .openClubs
    case "CLUB_TABLE_STARTED", "TABLE_RESUMED", "TABLE_RECOVERED", "TABLE_BUYIN_REQUEST", "TABLE_BUYIN_DECISION", "YOUR_TURN":
        if let tableId, tableId > 0 {
            return .openTable(tableId: tableId)
        }
        if let clubId, clubId > 0 {
            return .openClubDetail(clubId: clubId)
        }
        return .openLobby
    case "CLUB_JOIN_REQUEST":
        if let clubId, clubId > 0 {
            return .openClubMembers(clubId: clubId)
        }
        return .openClubs
    case "CLUB_JOIN_DECISION", "CLUB_ROLE_CHANGED", "CLUB_GAME_SCHEDULED", "CLUB_GAME_REMINDER":
        if let clubId, clubId > 0 {
            return .openClubDetail(clubId: clubId)
        }
        return .openClubs
    case "CLUB_LEDGER_CLOSED":
        if let clubId, clubId > 0 {
            return .openClubDetail(clubId: clubId)
        }
        return .openClubs
    case "LOW_HOSTING_CREDITS":
        return .openBilling
    case "CLUB_MEMBER_REMOVED":
        return .openClubs
    default:
        return .openLobby
    }
}

// MARK: - Table DTOs

public struct CreatedTable: Sendable, Equatable {
    public var tableId: Int64
    public var roomCode: String

    public init(tableId: Int64, roomCode: String) {
        self.tableId = tableId
        self.roomCode = roomCode
    }
}

public struct CreatedClubTable: Sendable, Equatable {
    public var tableId: Int64
    public var clubId: Int64

    public init(tableId: Int64, clubId: Int64) {
        self.tableId = tableId
        self.clubId = clubId
    }
}

public enum TableLaunchVariant: String, CaseIterable, Sendable, Equatable, Hashable {
    case nlh = "NLH"
    case plo4 = "PLO4"
    case plo5 = "PLO5"
    case roe = "ROE"

    public var label: String { rawValue }

    public var displayName: String {
        switch self {
        case .nlh: return "Texas Hold'em (NLH)"
        case .plo4: return "Omaha (PLO4)"
        case .plo5: return "5-Card Omaha (PLO5)"
        case .roe: return "Round of Each (ROE)"
        }
    }

    public static func fromWire(_ raw: String?) -> TableLaunchVariant {
        guard let raw else { return .nlh }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.caseInsensitiveCompare("PLO5") == .orderedSame { return .plo5 }
        if trimmed.caseInsensitiveCompare("PLO4") == .orderedSame ||
            trimmed.caseInsensitiveCompare("PLO") == .orderedSame { return .plo4 }
        if trimmed.caseInsensitiveCompare("ROE") == .orderedSame { return .roe }
        return .nlh
    }
}

public struct CreateTableParams: Sendable, Equatable {
    public var tableName: String
    public var variant: TableLaunchVariant
    public var maxSeats: Int
    public var smallBlind: Int64
    public var bigBlind: Int64
    public var minBuyin: Int64
    public var maxBuyin: Int64
    public var actionClockMs: Int64?
    public var timebankInitialMs: Int64
    public var timebankMaxChips: Int
    public var timebankReplenishHands: Int
    public var disconnectGraceMs: Int64
    public var allowRunItTwice: Bool
    public var allowRabbitHunt: Bool
    public var allowUtgStraddle: Bool
    public var allowMississippiStraddle: Bool
    public var requireBuyinApproval: Bool

    public init(
        tableName: String,
        variant: TableLaunchVariant = .nlh,
        maxSeats: Int = 6,
        smallBlind: Int64 = 10,
        bigBlind: Int64 = 20,
        minBuyin: Int64 = 400,
        maxBuyin: Int64 = 2000,
        actionClockMs: Int64? = 20_000,
        timebankInitialMs: Int64 = 30_000,
        timebankMaxChips: Int = 3,
        timebankReplenishHands: Int = 10,
        disconnectGraceMs: Int64 = 30_000,
        allowRunItTwice: Bool = true,
        allowRabbitHunt: Bool = true,
        allowUtgStraddle: Bool = false,
        allowMississippiStraddle: Bool = false,
        requireBuyinApproval: Bool = false
    ) {
        self.tableName = tableName
        self.variant = variant
        self.maxSeats = maxSeats
        self.smallBlind = smallBlind
        self.bigBlind = bigBlind
        self.minBuyin = minBuyin
        self.maxBuyin = maxBuyin
        self.actionClockMs = actionClockMs
        self.timebankInitialMs = timebankInitialMs
        self.timebankMaxChips = timebankMaxChips
        self.timebankReplenishHands = timebankReplenishHands
        self.disconnectGraceMs = disconnectGraceMs
        self.allowRunItTwice = allowRunItTwice
        self.allowRabbitHunt = allowRabbitHunt
        self.allowUtgStraddle = allowUtgStraddle
        self.allowMississippiStraddle = allowMississippiStraddle
        self.requireBuyinApproval = requireBuyinApproval
    }
}

public struct ActiveTableView: Sendable, Equatable {
    public var tableId: Int64
    public var roomCode: String?
    public var tableName: String
    public var variant: String
    public var smallBlind: Int64
    public var bigBlind: Int64
    public var minBuyin: Int64
    public var maxBuyin: Int64
    public var maxSeats: Int
    public var seatedPlayers: Int
    public var clubId: Int64?
    public var clubName: String?
    public var canTerminate: Bool
    public var terminating: Bool
    public var isHeroSeated: Bool
    public var isHeroTurn: Bool
    public var isQuickSeat: Bool
    public var tournamentId: Int64?
    public var tournamentName: String?
    public var launchedByUserId: Int64
    public var launchedByName: String?

    public init(
        tableId: Int64,
        roomCode: String?,
        tableName: String,
        variant: String,
        smallBlind: Int64,
        bigBlind: Int64,
        minBuyin: Int64,
        maxBuyin: Int64,
        maxSeats: Int,
        seatedPlayers: Int,
        clubId: Int64? = nil,
        clubName: String? = nil,
        canTerminate: Bool = false,
        terminating: Bool = false,
        isHeroSeated: Bool = false,
        isHeroTurn: Bool = false,
        isQuickSeat: Bool = false,
        tournamentId: Int64? = nil,
        tournamentName: String? = nil,
        launchedByUserId: Int64 = 0,
        launchedByName: String? = nil
    ) {
        self.tableId = tableId
        self.roomCode = roomCode
        self.tableName = tableName
        self.variant = variant
        self.smallBlind = smallBlind
        self.bigBlind = bigBlind
        self.minBuyin = minBuyin
        self.maxBuyin = maxBuyin
        self.maxSeats = maxSeats
        self.seatedPlayers = seatedPlayers
        self.clubId = clubId
        self.clubName = clubName
        self.canTerminate = canTerminate
        self.terminating = terminating
        self.isHeroSeated = isHeroSeated
        self.isHeroTurn = isHeroTurn
        self.isQuickSeat = isQuickSeat
        self.tournamentId = tournamentId
        self.tournamentName = tournamentName
        self.launchedByUserId = launchedByUserId
        self.launchedByName = launchedByName
    }
}

public typealias ActiveTableSummary = ActiveTableView

public struct TerminatedTableView: Sendable, Equatable {
    public var tableId: Int64
    public var tableName: String
    public var clubId: Int64?
    public var clubName: String?
    public var roomCode: String?
    public var variant: String
    public var smallBlind: Int64
    public var bigBlind: Int64
    public var maxSeats: Int
    public var createdAtMs: Int64
    public var terminatedAtMs: Int64?

    public init(
        tableId: Int64,
        tableName: String,
        clubId: Int64? = nil,
        clubName: String? = nil,
        roomCode: String? = nil,
        variant: String,
        smallBlind: Int64,
        bigBlind: Int64,
        maxSeats: Int,
        createdAtMs: Int64,
        terminatedAtMs: Int64? = nil
    ) {
        self.tableId = tableId
        self.tableName = tableName
        self.clubId = clubId
        self.clubName = clubName
        self.roomCode = roomCode
        self.variant = variant
        self.smallBlind = smallBlind
        self.bigBlind = bigBlind
        self.maxSeats = maxSeats
        self.createdAtMs = createdAtMs
        self.terminatedAtMs = terminatedAtMs
    }
}

public typealias TerminatedTableSummary = TerminatedTableView

public struct TableDetailView: Sendable, Equatable {
    public var tableId: Int64
    public var clubId: Int64?
    public var ownerId: Int64
    public var roomCode: String?
    public var tableName: String
    public var variant: String
    public var maxSeats: Int
    public var smallBlind: Int64
    public var bigBlind: Int64
    public var minBuyin: Int64
    public var maxBuyin: Int64
    public var phase: String
    public var handId: Int64?
    public var street: String
    public var potTotal: Int64
    public var seatedPlayers: Int
    public var canTerminate: Bool
    public var canManageFloor: Bool?
    public var canManageCoHosts: Bool
    public var coHostUserIds: [Int64]
    public var launchedByUserId: Int64
    public var launchedByName: String?
    public var clubManagerUserIds: [Int64]
    public var isQuickSeat: Bool
    public var tournamentId: Int64?
    public var tournamentName: String?
    public var isTournamentMode: Bool

    public init(
        tableId: Int64,
        clubId: Int64?,
        ownerId: Int64,
        roomCode: String?,
        tableName: String,
        variant: String,
        maxSeats: Int,
        smallBlind: Int64,
        bigBlind: Int64,
        minBuyin: Int64,
        maxBuyin: Int64,
        phase: String,
        handId: Int64?,
        street: String,
        potTotal: Int64,
        seatedPlayers: Int,
        canTerminate: Bool = false,
        canManageFloor: Bool? = nil,
        canManageCoHosts: Bool = false,
        coHostUserIds: [Int64] = [],
        launchedByUserId: Int64 = 0,
        launchedByName: String? = nil,
        clubManagerUserIds: [Int64] = [],
        isQuickSeat: Bool = false,
        tournamentId: Int64? = nil,
        tournamentName: String? = nil,
        isTournamentMode: Bool = false
    ) {
        self.tableId = tableId
        self.clubId = clubId
        self.ownerId = ownerId
        self.roomCode = roomCode
        self.tableName = tableName
        self.variant = variant
        self.maxSeats = maxSeats
        self.smallBlind = smallBlind
        self.bigBlind = bigBlind
        self.minBuyin = minBuyin
        self.maxBuyin = maxBuyin
        self.phase = phase
        self.handId = handId
        self.street = street
        self.potTotal = potTotal
        self.seatedPlayers = seatedPlayers
        self.canTerminate = canTerminate
        self.canManageFloor = canManageFloor
        self.canManageCoHosts = canManageCoHosts
        self.coHostUserIds = coHostUserIds
        self.launchedByUserId = launchedByUserId
        self.launchedByName = launchedByName
        self.clubManagerUserIds = clubManagerUserIds
        self.isQuickSeat = isQuickSeat
        self.tournamentId = tournamentId
        self.tournamentName = tournamentName
        self.isTournamentMode = isTournamentMode
    }
}

public struct LaunchQuickSeatResult: Sendable, Equatable {
    public var tableId: Int64
    public var tableName: String
    public var isQuickSeat: Bool

    public init(tableId: Int64, tableName: String, isQuickSeat: Bool = true) {
        self.tableId = tableId
        self.tableName = tableName
        self.isQuickSeat = isQuickSeat
    }
}

public struct TerminateTableResponse: Sendable, Equatable {
    public var tableId: Int64
    public var terminated: Bool
    public var status: String

    public init(tableId: Int64, terminated: Bool, status: String) {
        self.tableId = tableId
        self.terminated = terminated
        self.status = status
    }
}

public struct SeatResult: Sendable, Equatable {
    public var tableId: Int64
    public var seat: Int
    public var stack: Int64
    public var pendingApproval: Bool
    public var requestId: Int64?

    public init(
        tableId: Int64 = 0,
        seat: Int = 0,
        stack: Int64 = 0,
        pendingApproval: Bool = false,
        requestId: Int64? = nil
    ) {
        self.tableId = tableId
        self.seat = seat
        self.stack = stack
        self.pendingApproval = pendingApproval
        self.requestId = requestId
    }
}

public struct TopUpResult: Sendable, Equatable {
    public var tableId: Int64
    public var amount: Int64
    public var pending: Bool
    public var stack: Int64
    public var pendingTopup: Int64
    public var pendingApproval: Bool
    public var requestId: Int64?

    public init(
        tableId: Int64,
        amount: Int64,
        pending: Bool,
        stack: Int64,
        pendingTopup: Int64,
        pendingApproval: Bool = false,
        requestId: Int64? = nil
    ) {
        self.tableId = tableId
        self.amount = amount
        self.pending = pending
        self.stack = stack
        self.pendingTopup = pendingTopup
        self.pendingApproval = pendingApproval
        self.requestId = requestId
    }
}

public struct BuyinRequestItem: Sendable, Equatable, Identifiable {
    public var requestId: Int64
    public var kind: String
    public var userId: Int64
    public var displayName: String
    public var seat: Int
    public var amount: Int64
    public var createdAtMs: Int64

    public var id: Int64 { requestId }

    public init(
        requestId: Int64,
        kind: String,
        userId: Int64,
        displayName: String,
        seat: Int,
        amount: Int64,
        createdAtMs: Int64
    ) {
        self.requestId = requestId
        self.kind = kind
        self.userId = userId
        self.displayName = displayName
        self.seat = seat
        self.amount = amount
        self.createdAtMs = createdAtMs
    }
}

public struct BuyinDecisionResult: Sendable, Equatable {
    public var requestId: Int64
    public var approved: Bool
    public var kind: String
    public var userId: Int64
    public var amount: Int64

    public init(
        requestId: Int64,
        approved: Bool,
        kind: String,
        userId: Int64,
        amount: Int64
    ) {
        self.requestId = requestId
        self.approved = approved
        self.kind = kind
        self.userId = userId
        self.amount = amount
    }
}

public struct TableLedgerPlayerRow: Sendable, Equatable {
    public var userId: Int64
    public var displayName: String
    public var chipsIn: Int64
    public var chipsOut: Int64
    public var netDelta: Int64
    public var handsPlayed: Int
    public var sessionsCount: Int
    public var isSeated: Bool

    public init(
        userId: Int64,
        displayName: String,
        chipsIn: Int64,
        chipsOut: Int64,
        netDelta: Int64,
        handsPlayed: Int,
        sessionsCount: Int,
        isSeated: Bool
    ) {
        self.userId = userId
        self.displayName = displayName
        self.chipsIn = chipsIn
        self.chipsOut = chipsOut
        self.netDelta = netDelta
        self.handsPlayed = handsPlayed
        self.sessionsCount = sessionsCount
        self.isSeated = isSeated
    }
}

public struct TableLedgerResponse: Sendable, Equatable {
    public var tableId: Int64
    public var tableName: String
    public var clubId: Int64?
    public var clubName: String?
    public var roomCode: String?
    public var status: String
    public var variant: String
    public var smallBlind: Int64
    public var bigBlind: Int64
    public var createdAtMs: Int64
    public var terminatedAtMs: Int64?
    public var totalBuyIn: Int64
    public var totalChipsOut: Int64
    public var netCheck: Int64
    public var totalClubPoolChips: Int64?
    public var showSummaryTotals: Bool
    public var ownerId: Int64?
    public var isTournamentMode: Bool
    public var isQuickSeat: Bool
    public var rows: [TableLedgerPlayerRow]

    public init(
        tableId: Int64,
        tableName: String,
        clubId: Int64?,
        clubName: String? = nil,
        roomCode: String?,
        status: String,
        variant: String,
        smallBlind: Int64,
        bigBlind: Int64,
        createdAtMs: Int64,
        terminatedAtMs: Int64?,
        totalBuyIn: Int64,
        totalChipsOut: Int64,
        netCheck: Int64,
        totalClubPoolChips: Int64? = nil,
        showSummaryTotals: Bool = true,
        ownerId: Int64? = nil,
        isTournamentMode: Bool = false,
        isQuickSeat: Bool = false,
        rows: [TableLedgerPlayerRow]
    ) {
        self.tableId = tableId
        self.tableName = tableName
        self.clubId = clubId
        self.clubName = clubName
        self.roomCode = roomCode
        self.status = status
        self.variant = variant
        self.smallBlind = smallBlind
        self.bigBlind = bigBlind
        self.createdAtMs = createdAtMs
        self.terminatedAtMs = terminatedAtMs
        self.totalBuyIn = totalBuyIn
        self.totalChipsOut = totalChipsOut
        self.netCheck = netCheck
        self.totalClubPoolChips = totalClubPoolChips
        self.showSummaryTotals = showSummaryTotals
        self.ownerId = ownerId
        self.isTournamentMode = isTournamentMode
        self.isQuickSeat = isQuickSeat
        self.rows = rows
    }
}

public struct TableAwardItem: Codable, Sendable, Equatable, Identifiable {
    public var key: String
    public var title: String
    public var subtitle: String
    public var winnerUserId: Int64
    public var winnerName: String
    public var statLabel: String

    public var id: String { "\(key)_\(winnerUserId)" }

    enum CodingKeys: String, CodingKey {
        case key
        case title
        case subtitle
        case winnerUserId = "winner_user_id"
        case winnerName = "winner_name"
        case statLabel = "stat_label"
    }

    public init(
        key: String = "",
        title: String = "",
        subtitle: String = "",
        winnerUserId: Int64 = 0,
        winnerName: String = "Player",
        statLabel: String = ""
    ) {
        self.key = key
        self.title = title
        self.subtitle = subtitle
        self.winnerUserId = winnerUserId
        self.winnerName = winnerName
        self.statLabel = statLabel
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try c.decodeIfPresent(String.self, forKey: .key) ?? ""
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        subtitle = try c.decodeIfPresent(String.self, forKey: .subtitle) ?? ""
        winnerUserId = try c.decodeIfPresent(Int64.self, forKey: .winnerUserId) ?? 0
        winnerName = try c.decodeIfPresent(String.self, forKey: .winnerName) ?? "Player"
        statLabel = try c.decodeIfPresent(String.self, forKey: .statLabel) ?? ""
    }
}

public struct TableAwardsResponse: Codable, Sendable, Equatable {
    public var tableId: Int64
    public var tableName: String
    public var totalHands: Int64
    public var awards: [TableAwardItem]
    public var shareUrl: String

    enum CodingKeys: String, CodingKey {
        case tableId = "table_id"
        case tableName = "table_name"
        case totalHands = "total_hands"
        case awards
        case shareUrl = "share_url"
    }

    public init(
        tableId: Int64 = 0,
        tableName: String = "Poker Table",
        totalHands: Int64 = 0,
        awards: [TableAwardItem] = [],
        shareUrl: String = "https://acekicker.app"
    ) {
        self.tableId = tableId
        self.tableName = tableName
        self.totalHands = totalHands
        self.awards = awards
        self.shareUrl = shareUrl
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        tableId = try c.decodeIfPresent(Int64.self, forKey: .tableId) ?? 0
        tableName = try c.decodeIfPresent(String.self, forKey: .tableName) ?? "Poker Table"
        totalHands = try c.decodeIfPresent(Int64.self, forKey: .totalHands) ?? 0
        awards = try c.decodeIfPresent([TableAwardItem].self, forKey: .awards) ?? []
        shareUrl = try c.decodeIfPresent(String.self, forKey: .shareUrl) ?? "https://acekicker.app"
    }
}

public struct RematchTableResponse: Codable, Sendable, Equatable {
    public var tableId: Int64
    public var roomCode: String?
    public var tableName: String
    public var invitedCount: Int

    enum CodingKeys: String, CodingKey {
        case tableId = "table_id"
        case roomCode = "room_code"
        case tableName = "table_name"
        case invitedCount = "invited_count"
    }

    public init(
        tableId: Int64 = 0,
        roomCode: String? = nil,
        tableName: String = "Poker Table",
        invitedCount: Int = 0
    ) {
        self.tableId = tableId
        self.roomCode = roomCode
        self.tableName = tableName
        self.invitedCount = invitedCount
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        tableId = try c.decodeIfPresent(Int64.self, forKey: .tableId) ?? 0
        roomCode = try c.decodeIfPresent(String.self, forKey: .roomCode)
        tableName = try c.decodeIfPresent(String.self, forKey: .tableName) ?? "Poker Table"
        invitedCount = try c.decodeIfPresent(Int.self, forKey: .invitedCount) ?? 0
    }
}

// MARK: - Share & Deep Link Domain Helpers

/// Maps API hostnames to their public non-API web share domain (`acekicker.app` / `staging.acekicker.app`)
/// so shared hand, club invite, and table invite links use clean Universal Link URLs.
public func canonicalShareBaseUrl(_ rawUrl: String, overrideBaseUrl: String? = nil) -> String {
    if let overrideBaseUrl {
        var cleanOverride = overrideBaseUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        while cleanOverride.hasSuffix("/") { cleanOverride.removeLast() }
        if cleanOverride.lowercased().hasPrefix("https://") {
            return cleanOverride
        }
    }
    var trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
    while trimmed.hasSuffix("/") { trimmed.removeLast() }
    guard !trimmed.isEmpty else { return "https://acekicker.app" }
    return trimmed
        .replacingOccurrences(of: "://staging-api.acekicker.app", with: "://staging.acekicker.app")
        .replacingOccurrences(of: "://api.acekicker.app", with: "://acekicker.app")
}

// MARK: - Hand History & Replay DTOs

public struct HandHistorySummary: Sendable, Equatable {
    public var handId: Int64
    public var handNumber: Int64
    public var timestampMs: Int64
    public var totalPot: Int64
    public var viewerNetDelta: Int64?
    public var wentToShowdown: Bool
    public var hasRabbitHunt: Bool
    public var bookmarked: Bool
    public var variant: String
    public var smallBlind: Int64
    public var bigBlind: Int64
    public var winnerNames: [String]
    public var winningHand: String
    public var boardA: [Int]
    public var viewerHoleCards: [Int?]
    public var tableCreatedAtMs: Int64?
    public var tableTerminatedAtMs: Int64?
    public var tableId: Int64
    public var clubId: Int64?
    public var tableName: String
    public var clubName: String

    public init(
        handId: Int64,
        handNumber: Int64 = 0,
        timestampMs: Int64,
        totalPot: Int64,
        viewerNetDelta: Int64?,
        wentToShowdown: Bool,
        hasRabbitHunt: Bool,
        bookmarked: Bool,
        variant: String = "",
        smallBlind: Int64 = 0,
        bigBlind: Int64 = 0,
        winnerNames: [String] = [],
        winningHand: String = "",
        boardA: [Int] = [],
        viewerHoleCards: [Int?] = [],
        tableCreatedAtMs: Int64? = nil,
        tableTerminatedAtMs: Int64? = nil,
        tableId: Int64 = 0,
        clubId: Int64? = nil,
        tableName: String = "",
        clubName: String = ""
    ) {
        self.handId = handId
        self.handNumber = handNumber
        self.timestampMs = timestampMs
        self.totalPot = totalPot
        self.viewerNetDelta = viewerNetDelta
        self.wentToShowdown = wentToShowdown
        self.hasRabbitHunt = hasRabbitHunt
        self.bookmarked = bookmarked
        self.variant = variant
        self.smallBlind = smallBlind
        self.bigBlind = bigBlind
        self.winnerNames = winnerNames
        self.winningHand = winningHand
        self.boardA = boardA
        self.viewerHoleCards = viewerHoleCards
        self.tableCreatedAtMs = tableCreatedAtMs
        self.tableTerminatedAtMs = tableTerminatedAtMs
        self.tableId = tableId
        self.clubId = clubId
        self.tableName = tableName
        self.clubName = clubName
    }
}

public struct BookmarkedHandsResponse: Sendable, Equatable {
    public var hands: [HandHistorySummary]
    public var limit: Int

    public init(hands: [HandHistorySummary], limit: Int = 50) {
        self.hands = hands
        self.limit = limit
    }
}

public typealias HandSummaryItem = HandHistorySummary

public struct SessionSwingHighlight: Sendable, Equatable, Identifiable {
    public var id: Int64 { hand.handId }
    public let tag: String
    public let hand: HandHistorySummary
    public let statLabel: String
    public let toneKey: String // "win" | "loss" | "pot"

    public init(tag: String, hand: HandHistorySummary, statLabel: String, toneKey: String) {
        self.tag = tag
        self.hand = hand
        self.statLabel = statLabel
        self.toneKey = toneKey
    }
}

public func selectSessionTopSwings(hands: [HandHistorySummary]) -> [SessionSwingHighlight] {
    guard hands.count >= 3 else { return [] }
    var results: [SessionSwingHighlight] = []
    var usedIds = Set<Int64>()

    if let bestWin = hands
        .filter({ ($0.viewerNetDelta ?? 0) > 0 })
        .max(by: { ($0.viewerNetDelta ?? 0) < ($1.viewerNetDelta ?? 0) }),
       let delta = bestWin.viewerNetDelta {
        results.append(SessionSwingHighlight(
            tag: "Biggest Win",
            hand: bestWin,
            statLabel: "+\(delta) chips",
            toneKey: "win"
        ))
        usedIds.insert(bestWin.handId)
    }

    if let worstLoss = hands
        .filter({ !usedIds.contains($0.handId) && ($0.viewerNetDelta ?? 0) < 0 })
        .min(by: { ($0.viewerNetDelta ?? 0) < ($1.viewerNetDelta ?? 0) }),
       let delta = worstLoss.viewerNetDelta {
        results.append(SessionSwingHighlight(
            tag: "Biggest Swing",
            hand: worstLoss,
            statLabel: "\(delta) chips",
            toneKey: "loss"
        ))
        usedIds.insert(worstLoss.handId)
    }

    if let biggestPot = hands
        .filter({ !usedIds.contains($0.handId) && $0.totalPot > 0 })
        .max(by: { $0.totalPot < $1.totalPot }) {
        results.append(SessionSwingHighlight(
            tag: "Biggest Pot",
            hand: biggestPot,
            statLabel: "Pot \(biggestPot.totalPot)",
            toneKey: "pot"
        ))
        usedIds.insert(biggestPot.handId)
    }

    return results
}

public struct ReplayParticipant: Sendable, Equatable {
    public var seat: Int
    public var userId: Int64?
    public var displayName: String
    public var avatarId: String?
    public var startingStack: Int64
    public var endingStack: Int64
    public var netDelta: Int64
    public var holeCards: [Int?]
    public var revealedMask: Int

    public init(
        seat: Int,
        userId: Int64?,
        displayName: String,
        avatarId: String? = nil,
        startingStack: Int64,
        endingStack: Int64,
        netDelta: Int64,
        holeCards: [Int?],
        revealedMask: Int
    ) {
        self.seat = seat
        self.userId = userId
        self.displayName = displayName
        self.avatarId = avatarId
        self.startingStack = startingStack
        self.endingStack = endingStack
        self.netDelta = netDelta
        self.holeCards = holeCards
        self.revealedMask = revealedMask
    }
}

public struct ReplayTimelineEvent: Sendable, Equatable {
    public var street: String
    public var kind: String
    public var seat: Int?
    public var amount: Int64
    public var boardIndex: Int
    public var cards: [Int]
    public var category: String?
    public var label: String

    public init(
        street: String,
        kind: String,
        seat: Int? = nil,
        amount: Int64 = 0,
        boardIndex: Int = 0,
        cards: [Int] = [],
        category: String? = nil,
        label: String = ""
    ) {
        self.street = street
        self.kind = kind
        self.seat = seat
        self.amount = amount
        self.boardIndex = boardIndex
        self.cards = cards
        self.category = category
        self.label = label
    }
}

public struct HandFairnessProof: Sendable, Equatable {
    public var hash: String
    public var runout: [String]
    public var runoutCards: [Int]
    public var salt: String
    public var preimage: String

    public init(
        hash: String,
        runout: [String] = [],
        runoutCards: [Int] = [],
        salt: String,
        preimage: String
    ) {
        self.hash = hash
        self.runout = runout
        self.runoutCards = runoutCards
        self.salt = salt
        self.preimage = preimage
    }
}

public enum HandFairnessVerificationStatus: Sendable, Equatable {
    case verified
    case mismatch
    case unavailable
}

public struct HandFairnessVerificationResult: Sendable, Equatable {
    public let status: HandFairnessVerificationStatus
    public let computedHash: String?
    public let reason: String?

    public init(
        status: HandFairnessVerificationStatus,
        computedHash: String? = nil,
        reason: String? = nil
    ) {
        self.status = status
        self.computedHash = computedHash
        self.reason = reason
    }
}

public struct SeedCeremonyContribution: Sendable, Equatable {
    public var seat: Int
    public var playerId: Int64?
    public var clientCommit: String
    public var clientSecret: String?
    public var verified: Bool

    public init(
        seat: Int,
        playerId: Int64? = nil,
        clientCommit: String,
        clientSecret: String? = nil,
        verified: Bool
    ) {
        self.seat = seat
        self.playerId = playerId
        self.clientCommit = clientCommit
        self.clientSecret = clientSecret
        self.verified = verified
    }
}

public struct SeedCeremonyProof: Sendable, Equatable {
    public var serverSeed: String
    public var serverCommit: String
    public var finalSeed: String
    public var contributions: [SeedCeremonyContribution]
    public var serverVerified: Bool?

    public init(
        serverSeed: String,
        serverCommit: String,
        finalSeed: String,
        contributions: [SeedCeremonyContribution] = [],
        serverVerified: Bool? = nil
    ) {
        self.serverSeed = serverSeed
        self.serverCommit = serverCommit
        self.finalSeed = finalSeed
        self.contributions = contributions
        self.serverVerified = serverVerified
    }
}

public struct SeedCeremonyVerificationResult: Sendable, Equatable {
    public let status: HandFairnessVerificationStatus
    public let serverCommitValid: Bool
    public let finalSeedValid: Bool
    public let computedFinalSeed: String?
    public let verifiedContributors: Int
    public let totalContributors: Int
    public let reason: String?

    public init(
        status: HandFairnessVerificationStatus,
        serverCommitValid: Bool = false,
        finalSeedValid: Bool = false,
        computedFinalSeed: String? = nil,
        verifiedContributors: Int = 0,
        totalContributors: Int = 0,
        reason: String? = nil
    ) {
        self.status = status
        self.serverCommitValid = serverCommitValid
        self.finalSeedValid = finalSeedValid
        self.computedFinalSeed = computedFinalSeed
        self.verifiedContributors = verifiedContributors
        self.totalContributors = totalContributors
        self.reason = reason
    }
}

public func verifyHandFairness(_ replay: HandReplayView) -> HandFairnessVerificationResult {
    guard let proof = replay.fairness else {
        return HandFairnessVerificationResult(
            status: .unavailable,
            computedHash: nil,
            reason: "No fairness commitment recorded for this hand."
        )
    }
    let normalizedHash = proof.hash.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    let normalizedSalt = proof.salt.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    let hexChars = CharacterSet(charactersIn: "0123456789abcdef")
    guard normalizedHash.count == 64, normalizedHash.unicodeScalars.allSatisfy({ hexChars.contains($0) }) else {
        return HandFairnessVerificationResult(status: .mismatch, computedHash: nil, reason: "Malformed SHA-256 hash.")
    }
    guard normalizedSalt.count == 64, normalizedSalt.unicodeScalars.allSatisfy({ hexChars.contains($0) }) else {
        return HandFairnessVerificationResult(status: .mismatch, computedHash: nil, reason: "Malformed salt.")
    }
    guard !proof.runoutCards.isEmpty else {
        return HandFairnessVerificationResult(status: .mismatch, computedHash: nil, reason: "Committed runout is empty.")
    }
    guard proof.runoutCards.allSatisfy({ (0...51).contains($0) }) else {
        return HandFairnessVerificationResult(status: .mismatch, computedHash: nil, reason: "Runout contains an invalid card byte.")
    }
    guard Set(proof.runoutCards).count == proof.runoutCards.count else {
        return HandFairnessVerificationResult(status: .mismatch, computedHash: nil, reason: "Committed runout contains duplicate cards.")
    }

    let canonicalRunout = proof.runoutCards.map { PokerCard($0).canonicalCode }
    if !proof.runout.isEmpty && proof.runout != canonicalRunout {
        return HandFairnessVerificationResult(status: .mismatch, computedHash: nil, reason: "Runout string list does not match card bytes.")
    }
    let expectedPreimage = "v1:runout=\(canonicalRunout.joined(separator: ",")):salt=\(normalizedSalt)"
    guard proof.preimage == expectedPreimage else {
        return HandFairnessVerificationResult(status: .mismatch, computedHash: nil, reason: "Canonical preimage mismatch.")
    }

    let digest = SHA256.hash(data: Data(proof.preimage.utf8))
    let computedHash = digest.map { String(format: "%02x", $0) }.joined()
    guard computedHash == normalizedHash else {
        return HandFairnessVerificationResult(
            status: .mismatch,
            computedHash: computedHash,
            reason: "SHA-256(preimage) does not match committed hash."
        )
    }

    let boardAAndRabbit = replay.boardA + replay.rabbitHuntCards
    guard isStrictSubsequence(boardAAndRabbit, in: proof.runoutCards) else {
        return HandFairnessVerificationResult(
            status: .mismatch,
            computedHash: computedHash,
            reason: "Dealt Board A / rabbit-hunt cards do not match committed runout sequence."
        )
    }
    if let boardB = replay.boardB, !boardB.isEmpty {
        guard isStrictSubsequence(boardB, in: proof.runoutCards) else {
            return HandFairnessVerificationResult(
                status: .mismatch,
                computedHash: computedHash,
                reason: "Dealt Board B cards do not match committed runout sequence."
            )
        }
    }

    return HandFairnessVerificationResult(
        status: .verified,
        computedHash: computedHash,
        reason: nil
    )
}

public func verifySeedCeremony(_ replay: HandReplayView) -> SeedCeremonyVerificationResult {
    guard let proof = replay.seedCeremony else {
        return SeedCeremonyVerificationResult(
            status: .unavailable,
            reason: "No multi-party seed ceremony recorded for this hand."
        )
    }
    guard let serverSeed = decodeHex32(proof.serverSeed) else {
        return SeedCeremonyVerificationResult(status: .mismatch, reason: "Malformed server_seed.")
    }
    guard let serverCommit = decodeHex32(proof.serverCommit) else {
        return SeedCeremonyVerificationResult(status: .mismatch, reason: "Malformed server_commit.")
    }
    guard let recordedFinalSeed = decodeHex32(proof.finalSeed) else {
        return SeedCeremonyVerificationResult(status: .mismatch, reason: "Malformed final_seed.")
    }

    let serverCommitValid = Data(SHA256.hash(data: serverSeed)) == serverCommit
    let sortedContribs = proof.contributions.sorted { $0.seat < $1.seat }
    var verifiedSecrets: [Data] = []
    var flagsMatch = true
    for c in sortedContribs {
        let commitData = decodeHex32(c.clientCommit)
        let secretData = c.clientSecret.flatMap(decodeHex32)
        let hashValid: Bool
        if let cd = commitData, let sd = secretData {
            hashValid = Data(SHA256.hash(data: sd)) == cd
        } else {
            hashValid = false
        }
        if hashValid, let sd = secretData {
            verifiedSecrets.append(sd)
        }
        if c.verified != hashValid {
            flagsMatch = false
        }
    }

    var preimage = Data("CP_SEED_V1".utf8)
    preimage.append(serverSeed)
    for sec in verifiedSecrets {
        preimage.append(sec)
    }
    let computedFinalData = Data(SHA256.hash(data: preimage))
    let computedFinalHex = computedFinalData.map { String(format: "%02x", $0) }.joined()
    let finalSeedValid = serverCommitValid && flagsMatch && (computedFinalData == recordedFinalSeed)

    let status: HandFairnessVerificationStatus =
        (serverCommitValid && finalSeedValid && (proof.serverVerified != false)) ? .verified : .mismatch
    let reason: String?
    if status == .verified {
        reason = nil
    } else if !serverCommitValid {
        reason = "Revealed server seed does not match pre-deal commitment."
    } else if !flagsMatch {
        reason = "Contributor verification flag mismatch."
    } else if computedFinalData != recordedFinalSeed {
        reason = "Recomputed CP_SEED_V1 final seed does not match."
    } else {
        reason = "Server-side deck verification failed."
    }

    return SeedCeremonyVerificationResult(
        status: status,
        serverCommitValid: serverCommitValid,
        finalSeedValid: finalSeedValid,
        computedFinalSeed: computedFinalHex,
        verifiedContributors: verifiedSecrets.count,
        totalContributors: sortedContribs.count,
        reason: reason
    )
}

private func decodeHex32(_ hex: String) -> Data? {
    let clean = hex.trimmingCharacters(in: .whitespacesAndNewlines)
    guard clean.count == 64 else { return nil }
    var out = Data(capacity: 32)
    var idx = clean.startIndex
    for _ in 0..<32 {
        let next = clean.index(idx, offsetBy: 2)
        guard let byte = UInt8(clean[idx..<next], radix: 16) else { return nil }
        out.append(byte)
        idx = next
    }
    return out
}

private func isStrictSubsequence(_ needle: [Int], in haystack: [Int]) -> Bool {
    var cursor = 0
    for item in needle {
        var found = false
        while cursor < haystack.count {
            if haystack[cursor] == item {
                cursor += 1
                found = true
                break
            }
            cursor += 1
        }
        if !found { return false }
    }
    return true
}

public struct HandReplayView: Sendable, Equatable {
    public var handId: Int64
    public var tableId: Int64
    public var variant: String
    public var smallBlind: Int64
    public var bigBlind: Int64
    public var dealerSeat: Int
    public var totalPot: Int64
    public var winnerNames: [String]
    public var boardAWinnerNames: [String]
    public var boardBWinnerNames: [String]
    public var winningHand: String
    public var winningCards: [Int]
    public var winningHandB: String?
    public var winningCardsB: [Int]
    public var boardA: [Int]
    public var boardB: [Int]?
    public var rabbitHuntCards: [Int]
    public var participants: [ReplayParticipant]
    public var timeline: [ReplayTimelineEvent]
    public var anonymized: Bool
    public var textSummary: String
    public var fairness: HandFairnessProof?
    public var seedCeremony: SeedCeremonyProof?
    public var bookmarked: Bool

    public init(
        handId: Int64,
        tableId: Int64,
        variant: String,
        smallBlind: Int64,
        bigBlind: Int64,
        dealerSeat: Int = 0,
        totalPot: Int64,
        winnerNames: [String] = [],
        boardAWinnerNames: [String] = [],
        boardBWinnerNames: [String] = [],
        winningHand: String = "",
        winningCards: [Int] = [],
        winningHandB: String? = nil,
        winningCardsB: [Int] = [],
        boardA: [Int],
        boardB: [Int]?,
        rabbitHuntCards: [Int],
        participants: [ReplayParticipant],
        timeline: [ReplayTimelineEvent] = [],
        anonymized: Bool,
        textSummary: String,
        fairness: HandFairnessProof? = nil,
        seedCeremony: SeedCeremonyProof? = nil,
        bookmarked: Bool = false
    ) {
        self.handId = handId
        self.tableId = tableId
        self.variant = variant
        self.smallBlind = smallBlind
        self.bigBlind = bigBlind
        self.dealerSeat = dealerSeat
        self.totalPot = totalPot
        self.winnerNames = winnerNames
        self.boardAWinnerNames = boardAWinnerNames
        self.boardBWinnerNames = boardBWinnerNames
        self.winningHand = winningHand
        self.winningCards = winningCards
        self.winningHandB = winningHandB
        self.winningCardsB = winningCardsB
        self.boardA = boardA
        self.boardB = boardB
        self.rabbitHuntCards = rabbitHuntCards
        self.participants = participants
        self.timeline = timeline
        self.anonymized = anonymized
        self.textSummary = textSummary
        self.fairness = fairness
        self.seedCeremony = seedCeremony
        self.bookmarked = bookmarked
    }
}

public struct ShareLinkResponse: Sendable, Equatable {
    public var slug: String
    public var path: String

    public init(slug: String, path: String) {
        self.slug = slug
        self.path = path
    }
}

// MARK: - Billing & Compliance DTOs

public struct WalletSnapshot: Sendable, Equatable {
    public var ownerId: Int64
    public var balanceCentiCredits: Int64
    public var starterGrantClaimed: Bool
    public var activeTables: [String]

    public init(ownerId: Int64, balanceCentiCredits: Int64, starterGrantClaimed: Bool, activeTables: [String]) {
        self.ownerId = ownerId
        self.balanceCentiCredits = balanceCentiCredits
        self.starterGrantClaimed = starterGrantClaimed
        self.activeTables = activeTables
    }
}

public struct RunwayEstimate: Sendable, Equatable {
    public var ownerId: Int64
    public var balanceCentiCredits: Int64
    public var totalHourlyBurn: Int64
    public var remainingSeconds: Int64?
    public var remainingMinutes: Int64?
    public var warning: String

    public init(
        ownerId: Int64,
        balanceCentiCredits: Int64,
        totalHourlyBurn: Int64,
        remainingSeconds: Int64?,
        remainingMinutes: Int64?,
        warning: String
    ) {
        self.ownerId = ownerId
        self.balanceCentiCredits = balanceCentiCredits
        self.totalHourlyBurn = totalHourlyBurn
        self.remainingSeconds = remainingSeconds
        self.remainingMinutes = remainingMinutes
        self.warning = warning
    }
}

public struct CreditPackItem: Sendable, Equatable {
    public var sku: String
    public var title: String
    public var subtitle: String
    public var centiCredits: Int64
    public var credits: Int64
    public var estimatedHours: Int64
    public var displayPrice: String
    public var currency: String
    public var badge: String?

    public init(
        sku: String,
        title: String,
        subtitle: String,
        centiCredits: Int64,
        credits: Int64,
        estimatedHours: Int64,
        displayPrice: String,
        currency: String,
        badge: String? = nil
    ) {
        self.sku = sku
        self.title = title
        self.subtitle = subtitle
        self.centiCredits = centiCredits
        self.credits = credits
        self.estimatedHours = estimatedHours
        self.displayPrice = displayPrice
        self.currency = currency
        self.badge = badge
    }
}

public struct CreditCatalogResponse: Sendable, Equatable {
    public var hourlyRateCentiCredits: Int64
    public var tickCostCentiCredits: Int64
    public var tickDurationSecs: Int64
    public var starterGrantCentiCredits: Int64
    public var preflightMinCentiCredits: Int64
    public var betaPurchaseEnabled: Bool
    public var packs: [CreditPackItem]

    public init(
        hourlyRateCentiCredits: Int64,
        tickCostCentiCredits: Int64,
        tickDurationSecs: Int64,
        starterGrantCentiCredits: Int64,
        preflightMinCentiCredits: Int64,
        betaPurchaseEnabled: Bool,
        packs: [CreditPackItem]
    ) {
        self.hourlyRateCentiCredits = hourlyRateCentiCredits
        self.tickCostCentiCredits = tickCostCentiCredits
        self.tickDurationSecs = tickDurationSecs
        self.starterGrantCentiCredits = starterGrantCentiCredits
        self.preflightMinCentiCredits = preflightMinCentiCredits
        self.betaPurchaseEnabled = betaPurchaseEnabled
        self.packs = packs
    }
}

public struct PromoRedeemResponse: Sendable, Equatable {
    public var ownerId: Int64
    public var code: String
    public var creditedCentiCredits: Int64
    public var newBalanceCentiCredits: Int64

    public init(ownerId: Int64, code: String, creditedCentiCredits: Int64, newBalanceCentiCredits: Int64) {
        self.ownerId = ownerId
        self.code = code
        self.creditedCentiCredits = creditedCentiCredits
        self.newBalanceCentiCredits = newBalanceCentiCredits
    }
}

public struct PurchaseCreditsResponse: Sendable, Equatable {
    public var ownerId: Int64
    public var provider: String
    public var productSku: String
    public var externalTxId: String
    public var creditedCentiCredits: Int64
    public var newBalanceCentiCredits: Int64
    public var alreadyProcessed: Bool

    public init(
        ownerId: Int64,
        provider: String,
        productSku: String,
        externalTxId: String,
        creditedCentiCredits: Int64,
        newBalanceCentiCredits: Int64,
        alreadyProcessed: Bool
    ) {
        self.ownerId = ownerId
        self.provider = provider
        self.productSku = productSku
        self.externalTxId = externalTxId
        self.creditedCentiCredits = creditedCentiCredits
        self.newBalanceCentiCredits = newBalanceCentiCredits
        self.alreadyProcessed = alreadyProcessed
    }
}

public struct CreditLedgerEntryItem: Sendable, Equatable {
    public var entryId: Int64
    public var deltaCentiCredits: Int64
    public var balanceAfterCentiCredits: Int64
    public var kind: String
    public var reason: String
    public var tableId: String?
    public var tableName: String?
    public var createdAtSecs: Int64

    public init(
        entryId: Int64,
        deltaCentiCredits: Int64,
        balanceAfterCentiCredits: Int64,
        kind: String,
        reason: String,
        tableId: String? = nil,
        tableName: String? = nil,
        createdAtSecs: Int64
    ) {
        self.entryId = entryId
        self.deltaCentiCredits = deltaCentiCredits
        self.balanceAfterCentiCredits = balanceAfterCentiCredits
        self.kind = kind
        self.reason = reason
        self.tableId = tableId
        self.tableName = tableName
        self.createdAtSecs = createdAtSecs
    }
}

public struct CreditHistoryResponse: Sendable, Equatable {
    public var ownerId: Int64
    public var balanceCentiCredits: Int64
    public var entries: [CreditLedgerEntryItem]
    public var nextCursor: Int64?
    public var hasMore: Bool

    public init(
        ownerId: Int64,
        balanceCentiCredits: Int64,
        entries: [CreditLedgerEntryItem],
        nextCursor: Int64? = nil,
        hasMore: Bool = false
    ) {
        self.ownerId = ownerId
        self.balanceCentiCredits = balanceCentiCredits
        self.entries = entries
        self.nextCursor = nextCursor
        self.hasMore = hasMore
    }
}

public struct GrievanceReceipt: Sendable, Equatable {
    public var ticketId: Int64

    public init(ticketId: Int64) {
        self.ticketId = ticketId
    }
}

// MARK: - Club Ledger & Settlement Cycles

public struct ClubLedgerRow: Sendable, Equatable {
    public var recordType: String
    public var clubId: Int64
    public var periodId: Int64
    public var periodStatus: String
    public var userId: Int64
    public var sessionsAttended: Int
    public var handsPlayed: Int64
    public var chipsIn: Int64
    public var chipsOut: Int64
    public var manualAdjustments: Int64
    public var netDelta: Int64

    public init(
        recordType: String,
        clubId: Int64,
        periodId: Int64,
        periodStatus: String,
        userId: Int64,
        sessionsAttended: Int,
        handsPlayed: Int64,
        chipsIn: Int64,
        chipsOut: Int64,
        manualAdjustments: Int64,
        netDelta: Int64
    ) {
        self.recordType = recordType
        self.clubId = clubId
        self.periodId = periodId
        self.periodStatus = periodStatus
        self.userId = userId
        self.sessionsAttended = sessionsAttended
        self.handsPlayed = handsPlayed
        self.chipsIn = chipsIn
        self.chipsOut = chipsOut
        self.manualAdjustments = manualAdjustments
        self.netDelta = netDelta
    }
}

public struct ClubLedgerData: Sendable, Equatable {
    public var clubId: Int64?
    public var periodId: Int64?
    public var periodStatus: String?
    public var rows: [ClubLedgerRow]
    public var rawCsv: String

    public init(clubId: Int64?, periodId: Int64?, periodStatus: String?, rows: [ClubLedgerRow], rawCsv: String) {
        self.clubId = clubId
        self.periodId = periodId
        self.periodStatus = periodStatus
        self.rows = rows
        self.rawCsv = rawCsv
    }
}

public struct ClubLedgerCycleItem: Sendable, Equatable {
    public var periodId: Int64
    public var status: String
    public var openedAtMs: Int64
    public var closedAtMs: Int64?
    public var sessionCount: Int

    public var isActive: Bool {
        status.caseInsensitiveCompare("Active") == .orderedSame
    }

    public init(periodId: Int64, status: String, openedAtMs: Int64, closedAtMs: Int64?, sessionCount: Int) {
        self.periodId = periodId
        self.status = status
        self.openedAtMs = openedAtMs
        self.closedAtMs = closedAtMs
        self.sessionCount = sessionCount
    }
}

public struct ClubLedgerCyclesResponse: Sendable, Equatable {
    public var clubId: Int64
    public var canCloseCycle: Bool
    public var runningClubTables: Int
    public var cycles: [ClubLedgerCycleItem]

    public init(clubId: Int64, canCloseCycle: Bool, runningClubTables: Int, cycles: [ClubLedgerCycleItem]) {
        self.clubId = clubId
        self.canCloseCycle = canCloseCycle
        self.runningClubTables = runningClubTables
        self.cycles = cycles
    }
}

public struct CloseClubCycleResponse: Sendable, Equatable {
    public var clubId: Int64
    public var archivedPeriodId: Int64
    public var newPeriodId: Int64
    public var carriedForwardCount: Int

    public init(clubId: Int64, archivedPeriodId: Int64, newPeriodId: Int64, carriedForwardCount: Int = 0) {
        self.clubId = clubId
        self.archivedPeriodId = archivedPeriodId
        self.newPeriodId = newPeriodId
        self.carriedForwardCount = carriedForwardCount
    }
}

public enum ClubLeaderboardWindow: String, CaseIterable, Sendable, Equatable {
    case day = "24h"
    case week = "7d"
    case month = "30d"
    case allTime = "all_time"

    public var shortLabel: String {
        switch self {
        case .day: return "24H"
        case .week: return "7D"
        case .month: return "30D"
        case .allTime: return "All Time"
        }
    }
}

public struct ClubTableSummary: Sendable, Equatable, Identifiable {
    public var id: Int64 { tableId }
    public var tableId: Int64
    public var tableName: String
    public var clubId: Int64
    public var roomCode: String?
    public var status: String
    public var variant: String
    public var smallBlind: Int64
    public var bigBlind: Int64
    public var minBuyin: Int64
    public var maxBuyin: Int64
    public var maxSeats: Int
    public var seatedPlayers: Int
    public var playerCount: Int
    public var totalBuyIn: Int64
    public var handsPlayed: Int64
    public var createdAtMs: Int64
    public var terminatedAtMs: Int64?
    public var isHeroSeated: Bool
    public var isHeroTurn: Bool
    public var canTerminate: Bool
    public var terminating: Bool
    public var launchedByUserId: Int64
    public var launchedByName: String?

    public var isLive: Bool {
        let lower = status.lowercased()
        return lower == "running" || lower == "terminating" || lower == "active"
    }

    public init(
        tableId: Int64,
        tableName: String,
        clubId: Int64,
        roomCode: String? = nil,
        status: String,
        variant: String,
        smallBlind: Int64,
        bigBlind: Int64,
        minBuyin: Int64,
        maxBuyin: Int64,
        maxSeats: Int,
        seatedPlayers: Int,
        playerCount: Int,
        totalBuyIn: Int64,
        handsPlayed: Int64,
        createdAtMs: Int64,
        terminatedAtMs: Int64?,
        isHeroSeated: Bool = false,
        isHeroTurn: Bool = false,
        canTerminate: Bool = false,
        terminating: Bool = false,
        launchedByUserId: Int64 = 0,
        launchedByName: String? = nil
    ) {
        self.tableId = tableId
        self.tableName = tableName
        self.clubId = clubId
        self.roomCode = roomCode
        self.status = status
        self.variant = variant
        self.smallBlind = smallBlind
        self.bigBlind = bigBlind
        self.minBuyin = minBuyin
        self.maxBuyin = maxBuyin
        self.maxSeats = maxSeats
        self.seatedPlayers = seatedPlayers
        self.playerCount = playerCount
        self.totalBuyIn = totalBuyIn
        self.handsPlayed = handsPlayed
        self.createdAtMs = createdAtMs
        self.terminatedAtMs = terminatedAtMs
        self.isHeroSeated = isHeroSeated
        self.isHeroTurn = isHeroTurn
        self.canTerminate = canTerminate
        self.terminating = terminating
        self.launchedByUserId = launchedByUserId
        self.launchedByName = launchedByName
    }
}

public enum ClubTableListFilter: String, CaseIterable, Sendable, Equatable {
    case all = "All"
    case live = "Live"
    case ended = "Ended"
}

public struct ClubTableDateSection: Sendable, Equatable, Identifiable {
    public var id: String { key }
    public var key: String
    public var title: String
    public var isLiveSection: Bool
    public var tables: [ClubTableSummary]
}

public func groupAndFilterClubTables(
    tables: [ClubTableSummary],
    filter: ClubTableListFilter,
    query: String,
    nowMillis: Int64 = Int64(Date().timeIntervalSince1970 * 1000.0)
) -> [ClubTableDateSection] {
    let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    let filtered = tables.filter { tbl in
        switch filter {
        case .all: break
        case .live: if !tbl.isLive { return false }
        case .ended: if tbl.isLive { return false }
        }
        guard !q.isEmpty else { return true }
        let game = formatReadableVariantName(tbl.variant).lowercased()
        let stakes = "\(tbl.smallBlind)/\(tbl.bigBlind)"
        return tbl.tableName.lowercased().contains(q)
            || tbl.variant.lowercased().contains(q)
            || game.contains(q)
            || stakes.contains(q)
    }

    var sections: [ClubTableDateSection] = []
    let live = filtered.filter(\.isLive).sorted { $0.createdAtMs > $1.createdAtMs }
    if !live.isEmpty {
        sections.append(ClubTableDateSection(key: "live", title: "Live Now", isLiveSection: true, tables: live))
    }

    let ended = filtered.filter { !$0.isLive }.sorted { ($0.terminatedAtMs ?? $0.createdAtMs) > ($1.terminatedAtMs ?? $1.createdAtMs) }
    if !ended.isEmpty {
        let cal = Calendar.current
        let nowDate = Date(timeIntervalSince1970: Double(nowMillis) / 1000.0)
        let yestDate = cal.date(byAdding: .day, value: -1, to: nowDate) ?? nowDate
        let sameYearFmt = DateFormatter()
        sameYearFmt.locale = Locale(identifier: "en_US")
        sameYearFmt.dateFormat = "EEE, MMM d"
        let diffYearFmt = DateFormatter()
        diffYearFmt.locale = Locale(identifier: "en_US")
        diffYearFmt.dateFormat = "EEE, MMM d, yyyy"

        var order: [String] = []
        var titles: [String: String] = [:]
        var buckets: [String: [ClubTableSummary]] = [:]

        for tbl in ended {
            let ts = tbl.createdAtMs > 0 ? tbl.createdAtMs : (tbl.terminatedAtMs ?? nowMillis)
            let dt = Date(timeIntervalSince1970: Double(ts) / 1000.0)
            let yr = cal.component(.year, from: dt)
            let doy = cal.ordinality(of: .day, in: .year, for: dt) ?? 0
            let key = "\(yr)-\(doy)"
            if buckets[key] == nil {
                order.append(key)
                if cal.isDate(dt, inSameDayAs: nowDate) {
                    titles[key] = "Today"
                } else if cal.isDate(dt, inSameDayAs: yestDate) {
                    titles[key] = "Yesterday"
                } else if cal.component(.year, from: dt) == cal.component(.year, from: nowDate) {
                    titles[key] = sameYearFmt.string(from: dt)
                } else {
                    titles[key] = diffYearFmt.string(from: dt)
                }
                buckets[key] = []
            }
            buckets[key]?.append(tbl)
        }

        for key in order {
            sections.append(ClubTableDateSection(
                key: key,
                title: titles[key] ?? "Earlier",
                isLiveSection: false,
                tables: buckets[key] ?? []
            ))
        }
    }
    return sections
}

public struct CombinedLedgerTableItem: Sendable, Equatable, Identifiable {
    public var id: Int64 { tableId }
    public var tableId: Int64
    public var tableName: String
    public var status: String
    public var variant: String
    public var smallBlind: Int64
    public var bigBlind: Int64
    public var createdAtMs: Int64
    public var terminatedAtMs: Int64?
    public var playerCount: Int
    public var totalBuyIn: Int64
    public var totalChipsOut: Int64
    public var handsPlayed: Int64
    public var clubPoolChips: Int64?

    public var isLive: Bool {
        let lower = status.lowercased()
        return lower == "running" || lower == "terminating"
    }

    public init(
        tableId: Int64,
        tableName: String,
        status: String,
        variant: String,
        smallBlind: Int64,
        bigBlind: Int64,
        createdAtMs: Int64,
        terminatedAtMs: Int64?,
        playerCount: Int,
        totalBuyIn: Int64,
        totalChipsOut: Int64,
        handsPlayed: Int64,
        clubPoolChips: Int64? = nil
    ) {
        self.tableId = tableId
        self.tableName = tableName
        self.status = status
        self.variant = variant
        self.smallBlind = smallBlind
        self.bigBlind = bigBlind
        self.createdAtMs = createdAtMs
        self.terminatedAtMs = terminatedAtMs
        self.playerCount = playerCount
        self.totalBuyIn = totalBuyIn
        self.totalChipsOut = totalChipsOut
        self.handsPlayed = handsPlayed
        self.clubPoolChips = clubPoolChips
    }
}

public struct CombinedLedgerPlayerRow: Sendable, Equatable, Identifiable {
    public var id: Int64 { userId }
    public var userId: Int64
    public var displayName: String
    public var chipsIn: Int64
    public var chipsOut: Int64
    public var netDelta: Int64
    public var handsPlayed: Int64
    public var sessionsCount: Int
    public var tablesPlayed: Int
    public var isSeated: Bool

    public init(
        userId: Int64,
        displayName: String,
        chipsIn: Int64,
        chipsOut: Int64,
        netDelta: Int64,
        handsPlayed: Int64,
        sessionsCount: Int,
        tablesPlayed: Int,
        isSeated: Bool
    ) {
        self.userId = userId
        self.displayName = displayName
        self.chipsIn = chipsIn
        self.chipsOut = chipsOut
        self.netDelta = netDelta
        self.handsPlayed = handsPlayed
        self.sessionsCount = sessionsCount
        self.tablesPlayed = tablesPlayed
        self.isSeated = isSeated
    }
}

public struct BalanceTransferItem: Sendable, Equatable, Identifiable {
    public var id: String { "\(fromUserId)->\(toUserId):\(chips)" }
    public var fromUserId: Int64
    public var fromDisplayName: String
    public var toUserId: Int64
    public var toDisplayName: String
    public var chips: Int64

    public init(
        fromUserId: Int64,
        fromDisplayName: String,
        toUserId: Int64,
        toDisplayName: String,
        chips: Int64
    ) {
        self.fromUserId = fromUserId
        self.fromDisplayName = fromDisplayName
        self.toUserId = toUserId
        self.toDisplayName = toDisplayName
        self.chips = chips
    }
}

public struct ClubBookMemberRow: Sendable, Equatable, Identifiable {
    public var id: Int64 { userId }
    public var userId: Int64
    public var displayName: String
    public var openingChips: Int64
    public var chipsIn: Int64
    public var chipsOut: Int64
    public var sessionsNet: Int64
    public var adjustmentsNet: Int64
    public var standingChips: Int64
    public var handsPlayed: Int64
    public var tablesPlayed: Int64
    public var reconciled: Bool
    public var reconciledAtMs: Int64?
    public var reconciledNote: String
    public var autoApproveLimit: Int64?
    public var limitScope: String
    public var maxPeriodDeficit: Int64?

    public init(
        userId: Int64,
        displayName: String,
        openingChips: Int64,
        chipsIn: Int64,
        chipsOut: Int64,
        sessionsNet: Int64,
        adjustmentsNet: Int64,
        standingChips: Int64,
        handsPlayed: Int64,
        tablesPlayed: Int64,
        reconciled: Bool,
        reconciledAtMs: Int64? = nil,
        reconciledNote: String = "",
        autoApproveLimit: Int64? = nil,
        limitScope: String = "PerTable",
        maxPeriodDeficit: Int64? = nil
    ) {
        self.userId = userId
        self.displayName = displayName
        self.openingChips = openingChips
        self.chipsIn = chipsIn
        self.chipsOut = chipsOut
        self.sessionsNet = sessionsNet
        self.adjustmentsNet = adjustmentsNet
        self.standingChips = standingChips
        self.handsPlayed = handsPlayed
        self.tablesPlayed = tablesPlayed
        self.reconciled = reconciled
        self.reconciledAtMs = reconciledAtMs
        self.reconciledNote = reconciledNote
        self.autoApproveLimit = autoApproveLimit
        self.limitScope = limitScope
        self.maxPeriodDeficit = maxPeriodDeficit
    }
}

public struct ClubBookResponse: Sendable, Equatable {
    public var clubId: Int64
    public var periodId: Int64
    public var status: String
    public var totalChipsIn: Int64
    public var totalChipsOut: Int64
    public var netCheck: Int64
    public var totalClubPoolChips: Int64?
    public var canManageBook: Bool
    public var rows: [ClubBookMemberRow]
    public var balancePlan: [BalanceTransferItem]

    public init(
        clubId: Int64,
        periodId: Int64,
        status: String,
        totalChipsIn: Int64,
        totalChipsOut: Int64,
        netCheck: Int64,
        totalClubPoolChips: Int64? = nil,
        canManageBook: Bool = false,
        rows: [ClubBookMemberRow] = [],
        balancePlan: [BalanceTransferItem] = []
    ) {
        self.clubId = clubId
        self.periodId = periodId
        self.status = status
        self.totalChipsIn = totalChipsIn
        self.totalChipsOut = totalChipsOut
        self.netCheck = netCheck
        self.totalClubPoolChips = totalClubPoolChips
        self.canManageBook = canManageBook
        self.rows = rows
        self.balancePlan = balancePlan
    }
}

public struct ClubBookAdjustmentItem: Sendable, Equatable, Identifiable {
    public var id: Int64 { adjustmentId }
    public var adjustmentId: Int64
    public var periodId: Int64
    public var adjustmentKind: String
    public var targetUserId: Int64
    public var targetDisplayName: String
    public var actorUserId: Int64
    public var actorDisplayName: String
    public var deltaChips: Int64
    public var reason: String
    public var createdAtMs: Int64

    public init(
        adjustmentId: Int64,
        periodId: Int64,
        adjustmentKind: String,
        targetUserId: Int64,
        targetDisplayName: String,
        actorUserId: Int64,
        actorDisplayName: String,
        deltaChips: Int64,
        reason: String,
        createdAtMs: Int64
    ) {
        self.adjustmentId = adjustmentId
        self.periodId = periodId
        self.adjustmentKind = adjustmentKind
        self.targetUserId = targetUserId
        self.targetDisplayName = targetDisplayName
        self.actorUserId = actorUserId
        self.actorDisplayName = actorDisplayName
        self.deltaChips = deltaChips
        self.reason = reason
        self.createdAtMs = createdAtMs
    }
}

public struct ClubBankrollMemberRow: Sendable, Equatable, Identifiable {
    public var id: Int64 { userId }
    public var userId: Int64
    public var displayName: String
    public var balanceChips: Int64
    public var updatedAtMs: Int64

    public init(userId: Int64, displayName: String, balanceChips: Int64, updatedAtMs: Int64 = 0) {
        self.userId = userId
        self.displayName = displayName
        self.balanceChips = balanceChips
        self.updatedAtMs = updatedAtMs
    }
}

public struct ClubBankrollTxnItem: Sendable, Equatable, Identifiable {
    public var id: Int64 { txnId }
    public var txnId: Int64
    public var userId: Int64
    public var displayName: String
    public var actorUserId: Int64
    public var actorDisplayName: String
    public var txnKind: String
    public var deltaChips: Int64
    public var balanceAfter: Int64
    public var tableId: Int64?
    public var reason: String
    public var createdAtMs: Int64

    public init(
        txnId: Int64,
        userId: Int64,
        displayName: String,
        actorUserId: Int64,
        actorDisplayName: String,
        txnKind: String,
        deltaChips: Int64,
        balanceAfter: Int64,
        tableId: Int64? = nil,
        reason: String = "",
        createdAtMs: Int64 = 0
    ) {
        self.txnId = txnId
        self.userId = userId
        self.displayName = displayName
        self.actorUserId = actorUserId
        self.actorDisplayName = actorDisplayName
        self.txnKind = txnKind
        self.deltaChips = deltaChips
        self.balanceAfter = balanceAfter
        self.tableId = tableId
        self.reason = reason
        self.createdAtMs = createdAtMs
    }
}

public struct ClubBankrollResponse: Sendable, Equatable {
    public var clubId: Int64
    public var clubBankrollEnabled: Bool
    public var myBalanceChips: Int64
    public var totalIssuedChips: Int64?
    public var canManageBankroll: Bool
    public var members: [ClubBankrollMemberRow]
    public var recentTxns: [ClubBankrollTxnItem]

    public init(
        clubId: Int64,
        clubBankrollEnabled: Bool = false,
        myBalanceChips: Int64 = 0,
        totalIssuedChips: Int64? = nil,
        canManageBankroll: Bool = false,
        members: [ClubBankrollMemberRow] = [],
        recentTxns: [ClubBankrollTxnItem] = []
    ) {
        self.clubId = clubId
        self.clubBankrollEnabled = clubBankrollEnabled
        self.myBalanceChips = myBalanceChips
        self.totalIssuedChips = totalIssuedChips
        self.canManageBankroll = canManageBankroll
        self.members = members
        self.recentTxns = recentTxns
    }
}

/// Deterministic greedy minimum-transfer solver for zero-sum Play Chips balances.
public func computeBalancePlan(_ entries: [(Int64, String, Int64)]) -> [BalanceTransferItem] {
    var debtors = entries
        .filter { $0.2 < 0 }
        .map { (userId: $0.0, name: $0.1, amount: abs($0.2)) }
        .sorted { $0.amount != $1.amount ? $0.amount > $1.amount : $0.userId < $1.userId }
    var creditors = entries
        .filter { $0.2 > 0 }
        .map { (userId: $0.0, name: $0.1, amount: $0.2) }
        .sorted { $0.amount != $1.amount ? $0.amount > $1.amount : $0.userId < $1.userId }

    var transfers: [BalanceTransferItem] = []
    var i = 0
    var j = 0
    while i < debtors.count && j < creditors.count {
        let pay = min(debtors[i].amount, creditors[j].amount)
        if pay > 0 {
            transfers.append(BalanceTransferItem(
                fromUserId: debtors[i].userId,
                fromDisplayName: debtors[i].name,
                toUserId: creditors[j].userId,
                toDisplayName: creditors[j].name,
                chips: pay
            ))
            debtors[i].amount -= pay
            creditors[j].amount -= pay
        }
        if debtors[i].amount == 0 { i += 1 }
        if creditors[j].amount == 0 { j += 1 }
    }
    return transfers
}

public func formatBalancePlanShareText(title: String, transfers: [BalanceTransferItem]) -> String {
    let fmt = NumberFormatter()
    fmt.numberStyle = .decimal
    fmt.locale = Locale(identifier: "en_US_POSIX")
    let n: (Int64) -> String = { fmt.string(from: NSNumber(value: $0)) ?? "\($0)" }

    var lines: [String] = [
        "Balance Plan — \(title)",
        "\(transfers.count) transfer\(transfers.count == 1 ? "" : "s")",
        "",
    ]
    if transfers.isEmpty {
        lines.append("All balances are even.")
    } else {
        for t in transfers {
            lines.append("• \(t.fromDisplayName) → \(t.toDisplayName): \(n(t.chips)) Play Chips")
        }
    }
    lines.append("")
    lines.append("Play Chips • No Cash Value")
    return lines.joined(separator: "\n")
}

public struct CombinedLedgerResponse: Sendable, Equatable {
    public var clubId: Int64
    public var clubName: String
    public var tableCount: Int
    public var hasLiveTables: Bool
    public var totalBuyIn: Int64
    public var totalChipsOut: Int64
    public var netCheck: Int64
    public var totalClubPoolChips: Int64?
    public var showSummaryTotals: Bool
    public var tables: [CombinedLedgerTableItem]
    public var rows: [CombinedLedgerPlayerRow]
    public var balancePlan: [BalanceTransferItem]

    public init(
        clubId: Int64,
        clubName: String,
        tableCount: Int,
        hasLiveTables: Bool,
        totalBuyIn: Int64,
        totalChipsOut: Int64,
        netCheck: Int64,
        totalClubPoolChips: Int64? = nil,
        showSummaryTotals: Bool = true,
        tables: [CombinedLedgerTableItem],
        rows: [CombinedLedgerPlayerRow],
        balancePlan: [BalanceTransferItem] = []
    ) {
        self.clubId = clubId
        self.clubName = clubName
        self.tableCount = tableCount
        self.hasLiveTables = hasLiveTables
        self.totalBuyIn = totalBuyIn
        self.totalChipsOut = totalChipsOut
        self.netCheck = netCheck
        self.totalClubPoolChips = totalClubPoolChips
        self.showSummaryTotals = showSummaryTotals
        self.tables = tables
        self.rows = rows
        self.balancePlan = balancePlan
    }
}

public func formatCombinedLedgerShareText(_ data: CombinedLedgerResponse) -> String {
    let fmt = NumberFormatter()
    fmt.numberStyle = .decimal
    fmt.locale = Locale(identifier: "en_US_POSIX")
    let n: (Int64) -> String = { fmt.string(from: NSNumber(value: $0)) ?? "\($0)" }

    let sorted = data.rows.sorted { lhs, rhs in
        if lhs.netDelta != rhs.netDelta { return lhs.netDelta > rhs.netDelta }
        return lhs.displayName.lowercased() < rhs.displayName.lowercased()
    }
    var meta: [String] = [
        "\(data.tableCount) table\(data.tableCount == 1 ? "" : "s")",
        "\(sorted.count) player\(sorted.count == 1 ? "" : "s")",
    ]
    if data.showSummaryTotals {
        meta.append("Total \(n(data.totalBuyIn))")
        if let pool = data.totalClubPoolChips, pool > 0 {
            meta.append("Club Pool \(n(pool))")
        }
    }
    if data.hasLiveTables {
        meta.append("Includes live stacks")
    }
    var lines: [String] = [
        "♠️ \(data.clubName) — Combined Ledger",
        meta.joined(separator: " • "),
        "",
    ]
    for r in sorted {
        let dot = r.netDelta > 0 ? "🟢" : (r.netDelta < 0 ? "🔴" : "⚪️")
        let net = r.netDelta > 0 ? "+\(n(r.netDelta))" : n(r.netDelta)
        lines.append("\(dot) \(r.displayName): \(net)")
        let tableSuffix = r.tablesPlayed > 1 ? " • \(r.tablesPlayed)t" : ""
        let handsSuffix = r.handsPlayed > 0 ? " • \(r.handsPlayed)h" : ""
        lines.append("   In \(n(r.chipsIn)) → Out \(n(r.chipsOut))\(tableSuffix)\(handsSuffix)")
    }
    if data.showSummaryTotals && data.netCheck != 0 {
        let diff = data.netCheck > 0 ? "+\(n(data.netCheck))" : n(data.netCheck)
        lines.append("")
        lines.append("⚠️ Unbalanced: \(diff)")
    }
    lines.append("")
    lines.append("Shared from Ace Kicker")
    return lines.joined(separator: "\n")
}

/// Escapes a CSV text cell per RFC 4180 and neutralizes spreadsheet formula injection (OWASP).
/// Prefixes values starting with `=`, `+`, `-`, `@`, `\t`, or `\r` with `'`,
/// and quotes values containing `,`, `"`, `\n`, or `\r`.
public func escapeCsvCell(_ s: String) -> String {
    let neutralized: String
    if let first = s.unicodeScalars.first,
       first == "=" || first == "+" || first == "-" || first == "@" || first == "\t" || first == "\r" {
        neutralized = "'" + s
    } else {
        neutralized = s
    }
    let needsQuotes = neutralized.unicodeScalars.contains { scalar in
        scalar == "," || scalar == "\"" || scalar == "\n" || scalar == "\r"
    }
    if needsQuotes {
        return "\"\(neutralized.replacingOccurrences(of: "\"", with: "\"\""))\""
    }
    return neutralized
}

public func formatCombinedLedgerCsv(_ data: CombinedLedgerResponse) -> String {
    var lines = ["Player,Tables Played,Hands Played,Buy-In,Out,Net"]
    for r in data.rows.sorted(by: { $0.netDelta > $1.netDelta }) {
        lines.append("\(escapeCsvCell(r.displayName)),\(r.tablesPlayed),\(r.handsPlayed),\(r.chipsIn),\(r.chipsOut),\(r.netDelta)")
    }
    if let pool = data.totalClubPoolChips, pool > 0 {
        lines.append("Club Pool,0,0,0,\(pool),\(pool)")
    }
    return lines.joined(separator: "\n")
}

public struct ClubLeaderboardEntry: Sendable, Equatable, Identifiable {
    public var rank: Int
    public var userId: Int64
    public var displayName: String
    public var avatarId: String?
    public var role: String
    public var netDelta: Int64
    public var chipsIn: Int64
    public var chipsOut: Int64
    public var handsPlayed: Int64
    public var sessionsCount: Int64
    public var bestSessionDelta: Int64

    public var id: Int64 { userId }

    public init(
        rank: Int,
        userId: Int64,
        displayName: String,
        avatarId: String?,
        role: String,
        netDelta: Int64,
        chipsIn: Int64,
        chipsOut: Int64,
        handsPlayed: Int64,
        sessionsCount: Int64,
        bestSessionDelta: Int64
    ) {
        self.rank = rank
        self.userId = userId
        self.displayName = displayName
        self.avatarId = avatarId
        self.role = role
        self.netDelta = netDelta
        self.chipsIn = chipsIn
        self.chipsOut = chipsOut
        self.handsPlayed = handsPlayed
        self.sessionsCount = sessionsCount
        self.bestSessionDelta = bestSessionDelta
    }
}

public struct ClubLeaderboardResponse: Sendable, Equatable {
    public var clubId: Int64
    public var window: ClubLeaderboardWindow
    public var totalPlayers: Int
    public var totalHands: Int64
    public var heroEntry: ClubLeaderboardEntry?
    public var entries: [ClubLeaderboardEntry]

    public init(
        clubId: Int64,
        window: ClubLeaderboardWindow,
        totalPlayers: Int,
        totalHands: Int64,
        heroEntry: ClubLeaderboardEntry?,
        entries: [ClubLeaderboardEntry]
    ) {
        self.clubId = clubId
        self.window = window
        self.totalPlayers = totalPlayers
        self.totalHands = totalHands
        self.heroEntry = heroEntry
        self.entries = entries
    }
}

public struct ClubCycleTableItem: Sendable, Equatable {
    public var tableId: Int64
    public var tableName: String
    public var status: String
    public var playerCount: Int
    public var sessionCount: Int
    public var totalBuyIn: Int64
    public var totalCashOut: Int64
    public var lastActivityMs: Int64

    public init(
        tableId: Int64,
        tableName: String,
        status: String,
        playerCount: Int,
        sessionCount: Int,
        totalBuyIn: Int64,
        totalCashOut: Int64,
        lastActivityMs: Int64
    ) {
        self.tableId = tableId
        self.tableName = tableName
        self.status = status
        self.playerCount = playerCount
        self.sessionCount = sessionCount
        self.totalBuyIn = totalBuyIn
        self.totalCashOut = totalCashOut
        self.lastActivityMs = lastActivityMs
    }
}

public struct RecentTableEntry: Sendable, Equatable {
    public var tableIdOrCode: String
    public var label: String
    public var tableId: Int64?

    public init(tableIdOrCode: String, label: String, tableId: Int64? = nil) {
        self.tableIdOrCode = tableIdOrCode
        self.label = label
        self.tableId = tableId
    }
}

// MARK: - CSV Ledger Parser

public func parseClubLedgerCsv(_ csv: String) -> ClubLedgerData {
    let normalized = csv
        .replacingOccurrences(of: "\r\n", with: "\n")
        .replacingOccurrences(of: "\r", with: "\n")
    let lines = normalized
        .split(separator: "\n", omittingEmptySubsequences: false)
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }

    if lines.isEmpty {
        return ClubLedgerData(clubId: nil, periodId: nil, periodStatus: nil, rows: [], rawCsv: csv)
    }

    var rows: [ClubLedgerRow] = []
    for (index, line) in lines.enumerated() {
        let cols = parseCsvLine(line)
        guard !cols.isEmpty else { continue }
        if index == 0 && cols[0].caseInsensitiveCompare("Record Type") == .orderedSame {
            continue
        }
        guard cols.count >= 11 else { continue }

        guard
            let clubId = parseSignedInt64(cols[1]),
            let periodId = parseSignedInt64(cols[2]),
            let userId = parseSignedInt64(cols[4]),
            let sessionsLong = parseSignedInt64(cols[5]),
            let sessionsAttended = Int(exactly: sessionsLong),
            let handsPlayed = parseSignedInt64(cols[6]),
            let chipsIn = parseSignedInt64(cols[7]),
            let chipsOut = parseSignedInt64(cols[8]),
            let manualAdjustments = parseSignedInt64(cols[9]),
            let netDelta = parseSignedInt64(cols[10])
        else {
            continue
        }

        rows.append(
            ClubLedgerRow(
                recordType: cols[0],
                clubId: clubId,
                periodId: periodId,
                periodStatus: cols[3],
                userId: userId,
                sessionsAttended: sessionsAttended,
                handsPlayed: handsPlayed,
                chipsIn: chipsIn,
                chipsOut: chipsOut,
                manualAdjustments: manualAdjustments,
                netDelta: netDelta
            )
        )
    }

    let first = rows.first
    return ClubLedgerData(
        clubId: first?.clubId,
        periodId: first?.periodId,
        periodStatus: first?.periodStatus,
        rows: rows,
        rawCsv: csv
    )
}

private func parseSignedInt64(_ raw: String) -> Int64? {
    var clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if clean.hasPrefix("+") {
        clean.removeFirst()
    }
    return Int64(clean)
}

private func parseCsvLine(_ line: String) -> [String] {
    var fields: [String] = []
    var current = ""
    var inQuotes = false
    let chars = Array(line)
    var i = 0
    while i < chars.count {
        let ch = chars[i]
        if inQuotes {
            if ch == "\"" {
                if i + 1 < chars.count && chars[i + 1] == "\"" {
                    current.append("\"")
                    i += 2
                    continue
                } else {
                    inQuotes = false
                }
            } else {
                current.append(ch)
            }
        } else {
            switch ch {
            case ",":
                fields.append(current.trimmingCharacters(in: .whitespacesAndNewlines))
                current = ""
            case "\"":
                inQuotes = true
            default:
                current.append(ch)
            }
        }
        i += 1
    }
    fields.append(current.trimmingCharacters(in: .whitespacesAndNewlines))
    return fields
}

// MARK: - Club Tournaments (Multi-Table MTT + SNG + Director Console)

public enum TournamentStatus: String, CaseIterable, Sendable, Equatable {
    case registering = "registering"
    case running = "running"
    case onBreak = "on_break"
    case handForHand = "hand_for_hand"
    case paused = "paused"
    case finished = "finished"
    case cancelled = "cancelled"

    public static func fromWire(_ raw: String?) -> TournamentStatus {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else {
            return .registering
        }
        return allCases.first { $0.rawValue == raw } ?? .registering
    }

    public var displayLabel: String {
        switch self {
        case .registering: return "Registering"
        case .running: return "Live"
        case .onBreak: return "Break"
        case .handForHand: return "Hand-for-Hand"
        case .paused: return "Paused"
        case .finished: return "Finished"
        case .cancelled: return "Cancelled"
        }
    }

    public var isLive: Bool {
        switch self {
        case .running, .onBreak, .handForHand, .paused: return true
        case .registering, .finished, .cancelled: return false
        }
    }

    public var isUpcoming: Bool { self == .registering }
    public var isCompleted: Bool { self == .finished || self == .cancelled }
}

public enum TournamentEntryStatus: String, CaseIterable, Sendable, Equatable {
    case pending = "pending"
    case registered = "registered"
    case seated = "seated"
    case eliminated = "eliminated"
    case removed = "removed"
    case finished = "finished"

    public static func fromWire(_ raw: String?) -> TournamentEntryStatus {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else {
            return .registered
        }
        return allCases.first { $0.rawValue == raw } ?? .registered
    }

    public var displayLabel: String {
        switch self {
        case .pending: return "Pending"
        case .registered: return "Registered"
        case .seated: return "Playing"
        case .eliminated: return "Eliminated"
        case .removed: return "Removed"
        case .finished: return "Finished"
        }
    }
}

public enum TournamentTableStatus: String, CaseIterable, Sendable, Equatable {
    case active = "active"
    case broken = "broken"
    case finished = "finished"

    public static func fromWire(_ raw: String?) -> TournamentTableStatus {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else {
            return .active
        }
        return allCases.first { $0.rawValue == raw } ?? .active
    }
}

public enum TournamentStartMode: String, CaseIterable, Sendable, Equatable {
    case sng = "Sng"
    case scheduled = "Scheduled"

    public static func fromWire(_ raw: String?) -> TournamentStartMode {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines) else { return .sng }
        return allCases.first { $0.rawValue.caseInsensitiveCompare(raw) == .orderedSame } ?? .sng
    }

    public var displayLabel: String {
        switch self {
        case .sng: return "Sit & Go"
        case .scheduled: return "Scheduled"
        }
    }
}

public enum TournamentEntryMode: String, CaseIterable, Sendable, Equatable {
    case freezeout = "Freezeout"
    case reentry = "Reentry"
    case rebuyAddon = "RebuyAddon"

    public static func fromWire(_ raw: String?) -> TournamentEntryMode {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines) else { return .freezeout }
        return allCases.first { $0.rawValue.caseInsensitiveCompare(raw) == .orderedSame } ?? .freezeout
    }

    public var displayLabel: String {
        switch self {
        case .freezeout: return "Freezeout"
        case .reentry: return "Re-entry"
        case .rebuyAddon: return "Rebuy + Add-on"
        }
    }
}

public enum TournamentBountyMode: String, CaseIterable, Sendable, Equatable {
    case none = "None"
    case fixed = "Fixed"
    case progressive = "Progressive"

    public static func fromWire(_ raw: String?) -> TournamentBountyMode {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines) else { return .none }
        return allCases.first { $0.rawValue.caseInsensitiveCompare(raw) == .orderedSame } ?? .none
    }

    public var displayLabel: String {
        switch self {
        case .none: return "None"
        case .fixed: return "Fixed KO"
        case .progressive: return "PKO"
        }
    }
}

public enum TournamentBlindSpeed: String, CaseIterable, Sendable, Equatable {
    case deepstack = "Deepstack"
    case regular = "Regular"
    case turbo = "Turbo"
    case hyper = "Hyper"
    case custom = "Custom"

    public static func fromWire(_ raw: String?) -> TournamentBlindSpeed {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines) else { return .regular }
        return allCases.first { $0.rawValue.caseInsensitiveCompare(raw) == .orderedSame } ?? .regular
    }

    public var displayLabel: String { rawValue }
}

public enum TournamentPayoutScheme: Sendable, Equatable, Hashable {
    case winnerTakeAll
    case top2
    case top3
    case top15Pct
    case top20Pct
    case custom([Int])

    public var displayLabel: String {
        switch self {
        case .winnerTakeAll: return "Winner Take All"
        case .top2: return "Top 2"
        case .top3: return "Top 3"
        case .top15Pct: return "Top 15%"
        case .top20Pct: return "Top 20%"
        case let .custom(weights):
            let pcts = weights.map { String(format: $0 % 100 == 0 ? "%d%%" : "%.1f%%", $0 % 100 == 0 ? $0 / 100 : Double($0) / 100.0) }
            return "Custom (\(pcts.joined(separator: "/")))"
        }
    }

    public var shortKey: String {
        switch self {
        case .winnerTakeAll: return "WinnerTakeAll"
        case .top2: return "Top2"
        case .top3: return "Top3"
        case .top15Pct: return "Top15Pct"
        case .top20Pct: return "Top20Pct"
        case .custom: return "Custom"
        }
    }

    public func toJsonValue() -> MiniJsonValue {
        switch self {
        case .winnerTakeAll: return .string("WinnerTakeAll")
        case .top2: return .string("Top2")
        case .top3: return .string("Top3")
        case .top15Pct: return .string("Top15Pct")
        case .top20Pct: return .string("Top20Pct")
        case let .custom(weights):
            return .object(["Custom": .array(weights.map { .int(Int64($0)) })])
        }
    }

    public static func fromJson(_ value: MiniJsonValue?) -> TournamentPayoutScheme {
        guard let value else { return .top3 }
        switch value {
        case let .string(s):
            switch s {
            case "WinnerTakeAll": return .winnerTakeAll
            case "Top2": return .top2
            case "Top3": return .top3
            case "Top15Pct": return .top15Pct
            case "Top20Pct": return .top20Pct
            default: return .top3
            }
        case let .object(obj):
            if let arr = obj["Custom"]?.arrayValue {
                return .custom(arr.compactMap { $0.intValue })
            }
            return .top3
        default:
            return .top3
        }
    }
}

public enum TournamentDirectorAction: String, CaseIterable, Sendable, Equatable {
    case startNow = "start_now"
    case pause = "pause"
    case resume = "resume"
    case triggerBreak = "trigger_break"
    case closeLateReg = "close_late_reg"
    case cancel = "cancel"
    case approveEntry = "approve_entry"
    case rejectEntry = "reject_entry"
    case removeEntry = "remove_entry"
    case announce = "announce"
}

public enum TournamentTemplatePreset: String, CaseIterable, Identifiable, Sendable {
    case sng = "Sit & Go"
    case clubMtt = "Club MTT"
    case turboReentry = "Turbo Re-entry"
    case bountyPko = "Bounty PKO"
    case custom = "Custom"

    public var id: String { rawValue }
}

public struct BlindLevel: Sendable, Equatable, Identifiable {
    public var id: String { "\(level)-\(isBreak ? "b" : "p")-\(smallBlind)-\(bigBlind)" }
    public var level: Int
    public var smallBlind: Int64
    public var bigBlind: Int64
    public var ante: Int64
    public var bigBlindAnte: Bool
    public var durationSecs: Int64
    public var isBreak: Bool

    public init(
        level: Int,
        smallBlind: Int64,
        bigBlind: Int64,
        ante: Int64 = 0,
        bigBlindAnte: Bool = true,
        durationSecs: Int64 = 600,
        isBreak: Bool = false
    ) {
        self.level = level
        self.smallBlind = smallBlind
        self.bigBlind = bigBlind
        self.ante = ante
        self.bigBlindAnte = bigBlindAnte
        self.durationSecs = durationSecs
        self.isBreak = isBreak
    }

    public func toJsonValue() -> MiniJsonValue {
        .object([
            "level": .int(Int64(level)),
            "small_blind": .int(smallBlind),
            "big_blind": .int(bigBlind),
            "ante": .int(ante),
            "big_blind_ante": .bool(bigBlindAnte),
            "duration_secs": .int(durationSecs),
            "is_break": .bool(isBreak),
        ])
    }
}

public struct CurrentBlindsSummary: Sendable, Equatable {
    public var level: Int
    public var smallBlind: Int64
    public var bigBlind: Int64
    public var ante: Int64
    public var bigBlindAnte: Bool
    public var isBreak: Bool

    public init(
        level: Int = 1,
        smallBlind: Int64 = 25,
        bigBlind: Int64 = 50,
        ante: Int64 = 0,
        bigBlindAnte: Bool = true,
        isBreak: Bool = false
    ) {
        self.level = level
        self.smallBlind = smallBlind
        self.bigBlind = bigBlind
        self.ante = ante
        self.bigBlindAnte = bigBlindAnte
        self.isBreak = isBreak
    }
}

public struct NextBlindsSummary: Sendable, Equatable {
    public var level: Int
    public var smallBlind: Int64
    public var bigBlind: Int64
    public var ante: Int64
    public var bigBlindAnte: Bool

    public init(
        level: Int,
        smallBlind: Int64,
        bigBlind: Int64,
        ante: Int64 = 0,
        bigBlindAnte: Bool = true
    ) {
        self.level = level
        self.smallBlind = smallBlind
        self.bigBlind = bigBlind
        self.ante = ante
        self.bigBlindAnte = bigBlindAnte
    }
}

public struct TournamentConfig: Sendable, Equatable {
    public var variant: String
    public var tableSize: Int
    public var minPlayers: Int
    public var maxPlayers: Int
    public var startingStack: Int64
    public var buyinChips: Int64
    public var startMode: TournamentStartMode
    public var scheduledStartMs: Int64?
    public var timezone: String?
    public var entryMode: TournamentEntryMode
    public var maxReentries: Int
    public var lateRegLevels: Int
    public var rebuyLevels: Int
    public var rebuyChips: Int64
    public var addonChips: Int64
    public var addonCostChips: Int64
    public var bountyMode: TournamentBountyMode
    public var bountyChips: Int64
    public var blindSpeed: TournamentBlindSpeed
    public var blindLevels: [BlindLevel]
    public var payoutScheme: TournamentPayoutScheme
    public var actionClockMs: Int64
    public var timebankInitialMs: Int64
    public var timebankMaxChips: Int
    public var requireApproval: Bool
    /// Owner/Manager-private (nil when omitted by server for regular members).
    public var clubPoolEntryBps: Int?
    public var allowGuestLink: Bool

    public init(
        variant: String = "Nlh",
        tableSize: Int = 9,
        minPlayers: Int = 2,
        maxPlayers: Int = 27,
        startingStack: Int64 = 10_000,
        buyinChips: Int64 = 1_000,
        startMode: TournamentStartMode = .sng,
        scheduledStartMs: Int64? = nil,
        timezone: String? = nil,
        entryMode: TournamentEntryMode = .freezeout,
        maxReentries: Int = 0,
        lateRegLevels: Int = 0,
        rebuyLevels: Int = 0,
        rebuyChips: Int64 = 0,
        addonChips: Int64 = 0,
        addonCostChips: Int64 = 0,
        bountyMode: TournamentBountyMode = .none,
        bountyChips: Int64 = 0,
        blindSpeed: TournamentBlindSpeed = .regular,
        blindLevels: [BlindLevel] = [],
        payoutScheme: TournamentPayoutScheme = .top3,
        actionClockMs: Int64 = 20_000,
        timebankInitialMs: Int64 = 15_000,
        timebankMaxChips: Int = 3,
        requireApproval: Bool = false,
        clubPoolEntryBps: Int? = nil,
        allowGuestLink: Bool = true
    ) {
        self.variant = variant
        self.tableSize = tableSize
        self.minPlayers = minPlayers
        self.maxPlayers = maxPlayers
        self.startingStack = startingStack
        self.buyinChips = buyinChips
        self.startMode = startMode
        self.scheduledStartMs = scheduledStartMs
        self.timezone = timezone
        self.entryMode = entryMode
        self.maxReentries = maxReentries
        self.lateRegLevels = lateRegLevels
        self.rebuyLevels = rebuyLevels
        self.rebuyChips = rebuyChips
        self.addonChips = addonChips
        self.addonCostChips = addonCostChips
        self.bountyMode = bountyMode
        self.bountyChips = bountyChips
        self.blindSpeed = blindSpeed
        self.blindLevels = blindLevels
        self.payoutScheme = payoutScheme
        self.actionClockMs = actionClockMs
        self.timebankInitialMs = timebankInitialMs
        self.timebankMaxChips = timebankMaxChips
        self.requireApproval = requireApproval
        self.clubPoolEntryBps = clubPoolEntryBps
        self.allowGuestLink = allowGuestLink
    }

    public var variantWireValue: String {
        switch variant.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "plo4": return "Plo4"
        case "plo5": return "Plo5"
        default: return "Nlh"
        }
    }
}

public struct CreateTournamentRequest: Sendable, Equatable {
    public var name: String
    public var config: TournamentConfig

    public init(name: String, config: TournamentConfig) {
        self.name = name
        self.config = config
    }
}

public struct TournamentSummary: Sendable, Equatable, Identifiable {
    public var id: Int64
    public var clubId: Int64
    public var creatorUserId: Int64
    public var name: String
    public var status: TournamentStatus
    public var variant: String
    public var tableSize: Int
    public var minPlayers: Int
    public var maxPlayers: Int
    public var buyinChips: Int64
    public var startingStack: Int64
    public var startMode: TournamentStartMode
    public var scheduledStartMs: Int64?
    public var timezone: String?
    public var entryMode: TournamentEntryMode
    public var bountyMode: TournamentBountyMode
    public var bountyChips: Int64
    public var blindSpeed: TournamentBlindSpeed
    public var currentLevel: Int
    public var smallBlind: Int64
    public var bigBlind: Int64
    public var ante: Int64
    public var bigBlindAnte: Bool
    public var levelRemainingMs: Int64
    public var lateRegClosed: Bool
    public var prizePoolChips: Int64
    public var bountyPoolChips: Int64
    public var playersRemaining: Int
    public var totalEntries: Int
    public var activeTables: Int
    public var createdAtMs: Int64
    public var startedAtMs: Int64?
    public var endedAtMs: Int64?
    /// Owner/Manager-only (nil when omitted by server for regular members).
    public var clubPoolChips: Int64?
    public var clubPoolEntryBps: Int?

    public init(
        id: Int64,
        clubId: Int64,
        creatorUserId: Int64 = 0,
        name: String,
        status: TournamentStatus,
        variant: String = "Nlh",
        tableSize: Int = 9,
        minPlayers: Int = 2,
        maxPlayers: Int = 9,
        buyinChips: Int64 = 0,
        startingStack: Int64 = 10_000,
        startMode: TournamentStartMode = .sng,
        scheduledStartMs: Int64? = nil,
        timezone: String? = nil,
        entryMode: TournamentEntryMode = .freezeout,
        bountyMode: TournamentBountyMode = .none,
        bountyChips: Int64 = 0,
        blindSpeed: TournamentBlindSpeed = .regular,
        currentLevel: Int = 1,
        smallBlind: Int64 = 0,
        bigBlind: Int64 = 0,
        ante: Int64 = 0,
        bigBlindAnte: Bool = true,
        levelRemainingMs: Int64 = 0,
        lateRegClosed: Bool = false,
        prizePoolChips: Int64 = 0,
        bountyPoolChips: Int64 = 0,
        playersRemaining: Int = 0,
        totalEntries: Int = 0,
        activeTables: Int = 0,
        createdAtMs: Int64 = 0,
        startedAtMs: Int64? = nil,
        endedAtMs: Int64? = nil,
        clubPoolChips: Int64? = nil,
        clubPoolEntryBps: Int? = nil
    ) {
        self.id = id
        self.clubId = clubId
        self.creatorUserId = creatorUserId
        self.name = name
        self.status = status
        self.variant = variant
        self.tableSize = tableSize
        self.minPlayers = minPlayers
        self.maxPlayers = maxPlayers
        self.buyinChips = buyinChips
        self.startingStack = startingStack
        self.startMode = startMode
        self.scheduledStartMs = scheduledStartMs
        self.timezone = timezone
        self.entryMode = entryMode
        self.bountyMode = bountyMode
        self.bountyChips = bountyChips
        self.blindSpeed = blindSpeed
        self.currentLevel = currentLevel
        self.smallBlind = smallBlind
        self.bigBlind = bigBlind
        self.ante = ante
        self.bigBlindAnte = bigBlindAnte
        self.levelRemainingMs = levelRemainingMs
        self.lateRegClosed = lateRegClosed
        self.prizePoolChips = prizePoolChips
        self.bountyPoolChips = bountyPoolChips
        self.playersRemaining = playersRemaining
        self.totalEntries = totalEntries
        self.activeTables = activeTables
        self.createdAtMs = createdAtMs
        self.startedAtMs = startedAtMs
        self.endedAtMs = endedAtMs
        self.clubPoolChips = clubPoolChips
        self.clubPoolEntryBps = clubPoolEntryBps
    }
}

public struct TournamentListResponse: Sendable, Equatable {
    public var tournaments: [TournamentSummary]
    public var upcoming: [TournamentSummary]
    public var live: [TournamentSummary]
    public var completed: [TournamentSummary]

    public init(
        tournaments: [TournamentSummary] = [],
        upcoming: [TournamentSummary] = [],
        live: [TournamentSummary] = [],
        completed: [TournamentSummary] = []
    ) {
        self.tournaments = tournaments
        self.upcoming = upcoming
        self.live = live
        self.completed = completed
    }
}

public struct MyTournamentItem: Sendable, Equatable, Identifiable {
    public var id: Int64 { tournamentId }
    public var tournamentId: Int64
    public var clubId: Int64
    public var clubName: String
    public var clubMembershipStatus: String
    public var name: String
    public var inviteCode: String
    public var status: TournamentStatus
    public var myStatus: TournamentEntryStatus
    public var tableId: Int64?
    public var variant: String
    public var playersRemaining: Int
    public var totalEntries: Int
    public var scheduledStartMs: Int64?
    public var timezone: String?
    public var updatedAtMs: Int64
    public var endedAtMs: Int64?
}

public struct TournamentEntryStanding: Sendable, Equatable, Identifiable {
    public var id: Int64 { userId }
    public var userId: Int64
    public var displayName: String
    public var status: TournamentEntryStatus
    public var entryCount: Int
    public var rebuyCount: Int
    public var addonTaken: Bool
    public var tableId: Int64?
    public var seatIdx: Int?
    public var stackChips: Int64
    public var currentBountyChips: Int64
    public var bountiesWonChips: Int64
    public var knockouts: Int
    public var finishRank: Int?
    public var payoutChips: Int64
    public var eliminatedBy: [Int64]
    public var eliminatedAtMs: Int64?
    public var canReenter: Bool
    public var clubMembershipStatus: String? = nil
}

public struct TournamentActiveTableSummary: Sendable, Equatable, Identifiable {
    public var id: Int64 { tableId }
    public var tableId: Int64
    public var tableNumber: Int
    public var isFinalTable: Bool
    public var status: TournamentTableStatus
    public var seatedCount: Int
    public var handNumber: Int64
    public var minStack: Int64
    public var maxStack: Int64
    public var avgStack: Int64
    public var smallBlind: Int64
    public var bigBlind: Int64
    public var ante: Int64
    public var bigBlindAnte: Bool
}

public struct TournamentEventItem: Sendable, Equatable, Identifiable {
    public var id: Int64
    public var kind: String
    public var message: String
    public var payloadJson: String
    public var actorUserId: Int64?
    public var createdAtMs: Int64
}

public struct TournamentMyEntry: Sendable, Equatable {
    public var userId: Int64
    public var displayName: String
    public var status: TournamentEntryStatus
    public var entryCount: Int
    public var rebuyCount: Int
    public var addonTaken: Bool
    public var tableId: Int64?
    public var seatIdx: Int?
    public var stackChips: Int64
    public var currentBountyChips: Int64
    public var bountiesWonChips: Int64
    public var knockouts: Int
    public var finishRank: Int?
    public var payoutChips: Int64
    public var canReenter: Bool
}

public struct TournamentLobbyResponse: Sendable, Equatable {
    public var id: Int64
    public var clubId: Int64
    public var creatorUserId: Int64
    public var name: String
    public var status: TournamentStatus
    public var config: TournamentConfig
    public var blindLevels: [BlindLevel]
    public var currentLevelIdx: Int
    public var levelRemainingMs: Int64
    public var currentBlinds: CurrentBlindsSummary
    public var nextBlinds: NextBlindsSummary?
    public var lateRegClosed: Bool
    public var prizePoolChips: Int64
    public var bountyPoolChips: Int64
    public var totalEntries: Int
    public var totalRebuys: Int
    public var totalAddons: Int
    public var playersRemaining: Int
    public var avgStack: Int64
    public var payouts: [Int64]
    public var standings: [TournamentEntryStanding]
    public var tables: [TournamentActiveTableSummary]
    public var events: [TournamentEventItem]
    public var myEntry: TournamentMyEntry?
    public var isDirector: Bool
    public var createdAtMs: Int64
    public var startedAtMs: Int64?
    public var endedAtMs: Int64?
    public var updatedAtMs: Int64
    /// Owner/Manager-only (nil when omitted by server for regular members).
    public var clubPoolChips: Int64?
    public var totalBuyinCollected: Int64?
    public var clubName: String? = nil
    public var clubMemberCount: Int? = nil
    public var inviteCode: String? = nil
    public var inviteUrl: String? = nil
    public var deepLink: String? = nil
    public var allowGuestLink: Bool = true
    public var clubMembershipStatus: String? = nil
    public var clubAutoApprove: Bool = false

    public var playingLevelsStarted: Int {
        guard !blindLevels.isEmpty else { return currentLevelIdx + 1 }
        let clamped = min(max(currentLevelIdx, 0), blindLevels.count - 1)
        return blindLevels[0...clamped].filter { !$0.isBreak }.count
    }

    public var isHeroSeated: Bool {
        myEntry?.status == .seated && myEntry?.tableId != nil
    }

    public var canHeroRebuy: Bool {
        guard config.entryMode == .rebuyAddon,
              status == .running || status == .onBreak || status == .handForHand,
              let me = myEntry
        else { return false }
        let withinRebuyWindow = playingLevelsStarted <= config.rebuyLevels
        guard withinRebuyWindow else { return false }
        return me.status == .eliminated || (me.status == .seated && me.stackChips <= config.startingStack)
    }

    public var canHeroAddon: Bool {
        guard config.entryMode == .rebuyAddon,
              config.addonChips > 0,
              status == .onBreak || status == .running || status == .paused,
              let me = myEntry,
              !me.addonTaken,
              me.status == .seated
        else { return false }
        return status == .onBreak || currentBlinds.isBreak || playingLevelsStarted >= config.rebuyLevels
    }
}

public struct TournamentRankingItem: Sendable, Equatable, Identifiable {
    public var id: Int64 { userId }
    public var userId: Int64
    public var displayName: String
    public var status: TournamentEntryStatus
    public var finishRank: Int?
    public var payoutChips: Int64
    public var bountiesWonChips: Int64
    public var currentBountyChips: Int64
    public var knockouts: Int
    public var entryCount: Int
    public var rebuyCount: Int
    public var addonTaken: Bool
    public var eliminatedBy: [Int64]
    public var eliminatedAtMs: Int64?
}

public struct TournamentResultsResponse: Sendable, Equatable {
    public var tournamentId: Int64
    public var clubId: Int64
    public var name: String
    public var status: TournamentStatus
    public var prizePoolChips: Int64
    public var bountyPoolChips: Int64
    public var totalPayoutsChips: Int64
    public var totalBountiesWonChips: Int64
    public var totalEntries: Int
    public var totalRebuys: Int
    public var totalAddons: Int
    public var payouts: [Int64]
    public var rankings: [TournamentRankingItem]
    public var startedAtMs: Int64?
    public var endedAtMs: Int64?
    public var isDirector: Bool
    /// Owner/Manager-only (nil when omitted by server for regular members).
    public var clubPoolChips: Int64?
    public var clubPoolEntryBps: Int?
    public var totalBuyinCollected: Int64?
}

// MARK: - Tournament WebSocket Envelopes

public struct TournamentHudUpdatePayload: Sendable, Equatable {
    public var status: TournamentStatus
    public var currentLevel: Int
    public var currentLevelIdx: Int
    public var isBreak: Bool
    public var smallBlind: Int64
    public var bigBlind: Int64
    public var ante: Int64
    public var bigBlindAnte: Bool
    public var nextSmallBlind: Int64?
    public var nextBigBlind: Int64?
    public var nextAnte: Int64?
    public var nextBigBlindAnte: Bool?
    public var levelRemainingMs: Int64
    public var playersRemaining: Int
    public var totalEntries: Int
    public var activeTables: Int
    public var avgStack: Int64
    public var prizePoolChips: Int64
    public var lateRegClosed: Bool
    public var handForHand: Bool
    public var paidPlaces: Int
    public var pendingEntries: Int? = nil
}

public struct TournamentTableMovedPayload: Sendable, Equatable {
    public var userId: Int64
    public var fromTableId: Int64
    public var fromSeat: Int
    public var toTableId: Int64
    public var toTableNumber: Int
    public var toSeat: Int
    public var stackChips: Int64
    public var isFinalTable: Bool
    public var reason: String

    public var bannerMessage: String {
        if isFinalTable || reason == "final_table" {
            return "Moved to Final Table • Seat \(toSeat + 1)"
        }
        if reason == "table_break" {
            return "Table broke • Moved to Table \(toTableNumber) • Seat \(toSeat + 1)"
        }
        return "Balanced to Table \(toTableNumber) • Seat \(toSeat + 1)"
    }
}

public struct TournamentBreakStartedPayload: Sendable, Equatable {
    public var durationSecs: Int64
    public var remainingMs: Int64
    public var manual: Bool
    public var message: String
}

public struct TournamentBreakEndedPayload: Sendable, Equatable {
    public var currentLevel: Int
    public var smallBlind: Int64
    public var bigBlind: Int64
    public var ante: Int64
    public var bigBlindAnte: Bool
}

public struct TournamentAnnouncementPayload: Sendable, Equatable {
    public var message: String
    public var actorUserId: Int64
}

public struct TournamentEliminatedPayload: Sendable, Equatable {
    public var userId: Int64
    public var displayName: String
    public var tableId: Int64
    public var seat: Int
    public var finishRank: Int?
    public var eliminatedBy: [Int64]
    public var bountyLockedChips: Int64
    public var bountyHeadAddedChips: Int64
    public var playersRemaining: Int
    public var canReenter: Bool
}

public struct TournamentFinishedPayload: Sendable, Equatable {
    public var winnerUserId: Int64
    public var winnerDisplayName: String
    public var winnerPayoutChips: Int64
    public var winnerBountiesWonChips: Int64
    public var prizePoolChips: Int64
    public var totalEntries: Int
}

public enum TournamentWsEvent: Sendable, Equatable {
    case hudUpdate(TournamentHudUpdatePayload)
    case tableMoved(TournamentTableMovedPayload)
    case breakStarted(TournamentBreakStartedPayload)
    case breakEnded(TournamentBreakEndedPayload)
    case announcement(TournamentAnnouncementPayload)
    case eliminated(TournamentEliminatedPayload)
    case finished(TournamentFinishedPayload)
}

public struct TournamentWsEnvelope: Sendable, Equatable {
    public var serverSeq: UInt64
    public var serverTimeMs: Int64
    public var tournamentId: Int64
    public var event: TournamentWsEvent

    public static func parse(jsonText: String) -> TournamentWsEnvelope? {
        guard let obj = try? MiniJson.parseObject(jsonText),
              let type = obj.optString("type"),
              let tournamentId = obj.optInt64("tournament_id"),
              let p = obj["payload"]?.objectValue
        else { return nil }

        let serverSeq = UInt64(max(0, obj.optInt64("server_seq") ?? 0))
        let serverTimeMs = obj.optInt64("server_time_ms") ?? 0

        let event: TournamentWsEvent
        switch type {
        case "TournamentHudUpdate":
            event = .hudUpdate(TournamentHudUpdatePayload(
                status: TournamentStatus.fromWire(p.optString("status")),
                currentLevel: p.optInt("current_level") ?? 1,
                currentLevelIdx: p.optInt("current_level_idx") ?? 0,
                isBreak: p.optBool("is_break", default: false),
                smallBlind: p.optInt64("small_blind") ?? 0,
                bigBlind: p.optInt64("big_blind") ?? 0,
                ante: p.optInt64("ante") ?? 0,
                bigBlindAnte: p.optBool("big_blind_ante", default: false),
                nextSmallBlind: p.optInt64("next_small_blind"),
                nextBigBlind: p.optInt64("next_big_blind"),
                nextAnte: p.optInt64("next_ante"),
                nextBigBlindAnte: p["next_big_blind_ante"]?.boolValue,
                levelRemainingMs: p.optInt64("level_remaining_ms") ?? 0,
                playersRemaining: p.optInt("players_remaining") ?? 0,
                totalEntries: p.optInt("total_entries") ?? 0,
                activeTables: p.optInt("active_tables") ?? 0,
                avgStack: p.optInt64("avg_stack") ?? 0,
                prizePoolChips: p.optInt64("prize_pool_chips") ?? 0,
                lateRegClosed: p.optBool("late_reg_closed", default: false),
                handForHand: p.optBool("hand_for_hand", default: false),
                paidPlaces: p.optInt("paid_places") ?? 0,
                pendingEntries: p.optInt("pending_entries")
            ))
        case "TournamentTableMoved":
            event = .tableMoved(TournamentTableMovedPayload(
                userId: p.optInt64("user_id") ?? 0,
                fromTableId: p.optInt64("from_table_id") ?? 0,
                fromSeat: p.optInt("from_seat") ?? 0,
                toTableId: p.optInt64("to_table_id") ?? 0,
                toTableNumber: p.optInt("to_table_number") ?? 1,
                toSeat: p.optInt("to_seat") ?? 0,
                stackChips: p.optInt64("stack_chips") ?? 0,
                isFinalTable: p.optBool("is_final_table", default: false),
                reason: p.optString("reason") ?? "balance"
            ))
        case "TournamentBreakStarted":
            event = .breakStarted(TournamentBreakStartedPayload(
                durationSecs: p.optInt64("duration_secs") ?? 300,
                remainingMs: p.optInt64("remaining_ms") ?? 300_000,
                manual: p.optBool("manual", default: false),
                message: p.optString("message") ?? "Tournament break in progress."
            ))
        case "TournamentBreakEnded":
            event = .breakEnded(TournamentBreakEndedPayload(
                currentLevel: p.optInt("current_level") ?? 1,
                smallBlind: p.optInt64("small_blind") ?? 0,
                bigBlind: p.optInt64("big_blind") ?? 0,
                ante: p.optInt64("ante") ?? 0,
                bigBlindAnte: p.optBool("big_blind_ante", default: false)
            ))
        case "TournamentAnnouncement":
            event = .announcement(TournamentAnnouncementPayload(
                message: p.optString("message") ?? "",
                actorUserId: p.optInt64("actor_user_id") ?? 0
            ))
        case "TournamentEliminated":
            event = .eliminated(TournamentEliminatedPayload(
                userId: p.optInt64("user_id") ?? 0,
                displayName: formatPlayerDisplayName(p.optString("display_name") ?? "Player"),
                tableId: p.optInt64("table_id") ?? 0,
                seat: p.optInt("seat") ?? 0,
                finishRank: p.optInt("finish_rank"),
                eliminatedBy: (p["eliminated_by"]?.arrayValue ?? []).compactMap { $0.int64Value },
                bountyLockedChips: p.optInt64("bounty_locked_chips") ?? 0,
                bountyHeadAddedChips: p.optInt64("bounty_head_added_chips") ?? 0,
                playersRemaining: p.optInt("players_remaining") ?? 0,
                canReenter: p.optBool("can_reenter", default: false)
            ))
        case "TournamentFinished":
            event = .finished(TournamentFinishedPayload(
                winnerUserId: p.optInt64("winner_user_id") ?? 0,
                winnerDisplayName: formatPlayerDisplayName(p.optString("winner_display_name") ?? "Champion"),
                winnerPayoutChips: p.optInt64("winner_payout_chips") ?? 0,
                winnerBountiesWonChips: p.optInt64("winner_bounties_won_chips") ?? 0,
                prizePoolChips: p.optInt64("prize_pool_chips") ?? 0,
                totalEntries: p.optInt("total_entries") ?? 0
            ))
        default:
            return nil
        }

        return TournamentWsEnvelope(
            serverSeq: serverSeq,
            serverTimeMs: serverTimeMs,
            tournamentId: tournamentId,
            event: event
        )
    }
}

// MARK: - Tournament Formatting & Schedule Helpers

public func formatTournamentClock(_ remainingMs: Int64) -> String {
    let totalSecs = max(0, (remainingMs + 999) / 1000)
    let hours = totalSecs / 3600
    let mins = (totalSecs % 3600) / 60
    let secs = totalSecs % 60
    if hours > 0 {
        return String(format: "%d:%02d:%02d", hours, mins, secs)
    }
    return String(format: "%02d:%02d", mins, secs)
}

public func formatTournamentBlinds(
    smallBlind: Int64,
    bigBlind: Int64,
    ante: Int64,
    bigBlindAnte: Bool,
    isBreak: Bool = false
) -> String {
    if isBreak { return "BREAK" }
    let base = "\(smallBlind.formatted())/\(bigBlind.formatted())"
    if ante > 0 {
        return bigBlindAnte ? "\(base) (BBA \(ante.formatted()))" : "\(base) (Ante \(ante.formatted()))"
    }
    return base
}

public func formatOrdinalRank(_ rank: Int) -> String {
    let mod100 = rank % 100
    if (11...13).contains(mod100) { return "\(rank)th" }
    switch rank % 10 {
    case 1: return "\(rank)st"
    case 2: return "\(rank)nd"
    case 3: return "\(rank)rd"
    default: return "\(rank)th"
    }
}

public func generateDefaultBlindSchedule(
    speed: TournamentBlindSpeed,
    startingStack: Int64,
    bigBlindAnte: Bool = true
) -> [BlindLevel] {
    let durationSecs: Int64 = {
        switch speed {
        case .deepstack: return 900
        case .regular: return 600
        case .turbo: return 300
        case .hyper: return 180
        case .custom: return 600
        }
    }()
    let breakAfterEvery = 4
    let baseSb = max(25, (startingStack / 400 / 25) * 25)
    let multipliers: [Int64] = [1, 2, 3, 4, 6, 8, 12, 16, 20, 30, 40, 60]
    var levels: [BlindLevel] = []
    for (idx, mult) in multipliers.enumerated() {
        let lvl = idx + 1
        let sb = baseSb * mult
        let bb = sb * 2
        let ante: Int64 = lvl >= 3 ? bb : 0
        levels.append(BlindLevel(
            level: lvl,
            smallBlind: sb,
            bigBlind: bb,
            ante: bigBlindAnte ? ante : (ante > 0 ? max(1, ante / 8) : 0),
            bigBlindAnte: bigBlindAnte,
            durationSecs: durationSecs,
            isBreak: false
        ))
        if lvl % breakAfterEvery == 0 && lvl < multipliers.count {
            levels.append(BlindLevel(
                level: lvl,
                smallBlind: 0,
                bigBlind: 0,
                ante: 0,
                bigBlindAnte: bigBlindAnte,
                durationSecs: 300,
                isBreak: true
            ))
        }
    }
    return levels
}

public func formatTournamentResultsShareText(
    _ results: TournamentResultsResponse,
    includeClubPool: Bool = false,
    shareUrl: String? = nil
) -> String {
    let fmt = NumberFormatter()
    fmt.numberStyle = .decimal
    fmt.locale = Locale(identifier: "en_US_POSIX")
    let n: (Int64) -> String = { fmt.string(from: NSNumber(value: $0)) ?? "\($0)" }

    var meta: [String] = [
        "\(results.totalEntries) entr\(results.totalEntries == 1 ? "y" : "ies")",
        "Virtual Prize Pool \(n(results.prizePoolChips))",
    ]
    if results.bountyPoolChips > 0 {
        meta.append("Bounties \(n(results.bountyPoolChips))")
    }
    if includeClubPool, let pool = results.clubPoolChips, pool > 0 {
        meta.append("Club Pool \(n(pool))")
    }

    var lines: [String] = [
        "🏆 \(results.name) — Results",
        meta.joined(separator: " • "),
        "",
    ]

    let sorted = results.rankings.sorted { lhs, rhs in
        let lRank = lhs.finishRank ?? Int.max
        let rRank = rhs.finishRank ?? Int.max
        if lRank != rRank { return lRank < rRank }
        if lhs.payoutChips != rhs.payoutChips { return lhs.payoutChips > rhs.payoutChips }
        return lhs.displayName.lowercased() < rhs.displayName.lowercased()
    }

    for row in sorted {
        let rankTag = row.finishRank.map { "#\($0)" } ?? "—"
        let medal: String
        switch row.finishRank {
        case 1: medal = "🥇"
        case 2: medal = "🥈"
        case 3: medal = "🥉"
        default: medal = "•"
        }
        var extras: [String] = []
        if row.payoutChips > 0 {
            extras.append("+\(n(row.payoutChips))")
        }
        if row.bountiesWonChips > 0 {
            extras.append("KO \(n(row.bountiesWonChips))")
        }
        if row.knockouts > 0 {
            extras.append("\(row.knockouts) KO\(row.knockouts == 1 ? "" : "s")")
        }
        let suffix = extras.isEmpty ? row.status.displayLabel : extras.joined(separator: " • ")
        lines.append("\(medal) \(rankTag) \(row.displayName) — \(suffix)")
    }

    let trimmedLink = shareUrl?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let link = trimmedLink.isEmpty ? "https://acekicker.app" : trimmedLink
    lines.append("")
    lines.append("Play on Ace Kicker: \(link)")
    lines.append("Virtual Play Chips • No Cash Value")
    return lines.joined(separator: "\n")
}

public func formatTournamentResultsCsv(
    _ results: TournamentResultsResponse,
    includeClubPool: Bool = false
) -> String {
    var lines = ["Rank,Player,Status,Chip Prize,Bounties Won,Knockouts,Entries,Rebuys,Add-on"]
    let sorted = results.rankings.sorted { lhs, rhs in
        let lRank = lhs.finishRank ?? Int.max
        let rRank = rhs.finishRank ?? Int.max
        if lRank != rRank { return lRank < rRank }
        return lhs.displayName.lowercased() < rhs.displayName.lowercased()
    }
    for row in sorted {
        let rankStr = row.finishRank.map(String.init) ?? ""
        lines.append("\(rankStr),\(escapeCsvCell(row.displayName)),\(escapeCsvCell(row.status.displayLabel)),\(row.payoutChips),\(row.bountiesWonChips),\(row.knockouts),\(row.entryCount),\(row.rebuyCount),\(row.addonTaken ? "Yes" : "No")")
    }
    if includeClubPool, let pool = results.clubPoolChips, pool > 0 {
        lines.append(",Club Pool (Play Chips),,\(pool),0,0,0,0,")
    }
    return lines.joined(separator: "\n")
}

// MARK: - Player & Opponent Stats ("Table Intel & Smart HUD")

public let STATS_COMPLIANCE_DEFAULT_NOTICE = "Play Chips • Virtual Chip Win Rate (BB/100) • No Cash Value"

public enum StatsColorTag: String, CaseIterable, Sendable, Equatable, Identifiable {
    case none
    case red
    case green
    case blue
    case yellow
    case purple

    public var id: String { rawValue }

    public var isProOnly: Bool {
        self == .yellow || self == .purple
    }

    public var label: String {
        switch self {
        case .none: return "None"
        case .red: return "Red"
        case .green: return "Green"
        case .blue: return "Blue"
        case .yellow: return "Yellow"
        case .purple: return "Purple"
        }
    }

    public var hexColor: UInt32 {
        switch self {
        case .none: return 0x6B7280
        case .red: return 0xEF4444
        case .green: return 0x22C55E
        case .blue: return 0x3B82F6
        case .yellow: return 0xEAB308
        case .purple: return 0xA855F7
        }
    }

    public static func fromWire(_ raw: String?) -> StatsColorTag {
        guard let raw else { return .none }
        return allCases.first { $0.rawValue.caseInsensitiveCompare(raw.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame } ?? .none
    }
}

public func parsePokerCardCode(_ raw: String) -> PokerCard? {
    let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard s.count == 2 || s.count == 3 else { return nil }
    let suitChar = s.last!.lowercased()
    let rankStr = String(s.dropLast()).uppercased()
    let rankIdx: Int
    switch rankStr {
    case "2": rankIdx = 0
    case "3": rankIdx = 1
    case "4": rankIdx = 2
    case "5": rankIdx = 3
    case "6": rankIdx = 4
    case "7": rankIdx = 5
    case "8": rankIdx = 6
    case "9": rankIdx = 7
    case "T", "10": rankIdx = 8
    case "J": rankIdx = 9
    case "Q": rankIdx = 10
    case "K": rankIdx = 11
    case "A": rankIdx = 12
    default: return nil
    }
    let suitIdx: Int
    switch suitChar {
    case "c": suitIdx = 0
    case "d": suitIdx = 1
    case "h": suitIdx = 2
    case "s": suitIdx = 3
    default: return nil
    }
    return PokerCard(suitIdx * 13 + rankIdx)
}

public struct StatsCreditPassOption: Sendable, Equatable, Identifiable {
    public var passKind: String
    public var costCenti: Int64
    public var durationSecs: Int64

    public var id: String { passKind }

    public var displayLabel: String {
        switch passKind.lowercased() {
        case "24h": return "24-Hour Pass"
        case "7d": return "7-Day Pass"
        case "30d": return "30-Day Pass"
        default: return passKind.uppercased() + " Pass"
        }
    }

    public var subtitle: String {
        let days = durationSecs / 86_400
        if days >= 1 {
            return "\(days) day\(days == 1 ? "" : "s") of full Table Intel Pro"
        }
        let hrs = max(1, durationSecs / 3_600)
        return "\(hrs) hour\(hrs == 1 ? "" : "s") of full Table Intel Pro"
    }

    public init(passKind: String, costCenti: Int64, durationSecs: Int64) {
        self.passKind = passKind
        self.costCenti = costCenti
        self.durationSecs = durationSecs
    }
}

public struct StatsEntitlement: Sendable, Equatable {
    public var isPro: Bool
    public var tier: String
    public var source: String
    public var expiresAtSecs: Int64?
    public var trialAvailable: Bool
    public var trialUsed: Bool
    public var trialActive: Bool
    public var trialStartedAtSecs: Int64?
    public var passExpiresAtSecs: Int64?
    public var subProvider: String?
    public var subStatus: String?
    public var subExpiresAtSecs: Int64?
    public var creditPasses: [StatsCreditPassOption]
    public var proMonthlySku: String
    public var proAnnualSku: String
    public var complianceNotice: String

    public init(
        isPro: Bool = false,
        tier: String = "free",
        source: String = "free",
        expiresAtSecs: Int64? = nil,
        trialAvailable: Bool = false,
        trialUsed: Bool = false,
        trialActive: Bool = false,
        trialStartedAtSecs: Int64? = nil,
        passExpiresAtSecs: Int64? = nil,
        subProvider: String? = nil,
        subStatus: String? = nil,
        subExpiresAtSecs: Int64? = nil,
        creditPasses: [StatsCreditPassOption] = [],
        proMonthlySku: String = "",
        proAnnualSku: String = "",
        complianceNotice: String = STATS_COMPLIANCE_DEFAULT_NOTICE
    ) {
        self.isPro = isPro
        self.tier = tier
        self.source = source
        self.expiresAtSecs = expiresAtSecs
        self.trialAvailable = trialAvailable
        self.trialUsed = trialUsed
        self.trialActive = trialActive
        self.trialStartedAtSecs = trialStartedAtSecs
        self.passExpiresAtSecs = passExpiresAtSecs
        self.subProvider = subProvider
        self.subStatus = subStatus
        self.subExpiresAtSecs = subExpiresAtSecs
        self.creditPasses = creditPasses
        self.proMonthlySku = proMonthlySku
        self.proAnnualSku = proAnnualSku
        self.complianceNotice = complianceNotice
    }

    public var sourceDisplayLabel: String {
        switch source.lowercased() {
        case "trial": return "Free Trial"
        case "credit_pass": return "Credit Pass"
        case "apple_sub": return "Pro Subscription"
        case "google_sub": return "Pro Subscription"
        default: return "Free Tier"
        }
    }
}

public struct StatsTrialActivationResponse: Sendable, Equatable {
    public var activated: Bool
    public var entitlement: StatsEntitlement

    public init(activated: Bool, entitlement: StatsEntitlement) {
        self.activated = activated
        self.entitlement = entitlement
    }
}

public struct StatsRedeemPassResponse: Sendable, Equatable {
    public var passKind: String
    public var chargedCenti: Int64
    public var balanceAfterCenti: Int64
    public var idempotentReplay: Bool
    public var entitlement: StatsEntitlement

    public init(
        passKind: String,
        chargedCenti: Int64,
        balanceAfterCenti: Int64,
        idempotentReplay: Bool,
        entitlement: StatsEntitlement
    ) {
        self.passKind = passKind
        self.chargedCenti = chargedCenti
        self.balanceAfterCenti = balanceAfterCenti
        self.idempotentReplay = idempotentReplay
        self.entitlement = entitlement
    }
}

public struct StatsArchetype: Sendable, Equatable {
    public var key: String
    public var label: String
    public var summary: String

    public init(key: String, label: String, summary: String) {
        self.key = key
        self.label = label
        self.summary = summary
    }
}

public struct PlayerBasicStats: Sendable, Equatable {
    public var vpip: Double
    public var pfr: Double
    public var wtsd: Double?
    public var wsd: Double?
    public var wwsf: Double?
    public var bbPer100: Double
    public var af: Double?
    public var afq: Double?

    public init(
        vpip: Double = 0,
        pfr: Double = 0,
        wtsd: Double? = nil,
        wsd: Double? = nil,
        wwsf: Double? = nil,
        bbPer100: Double = 0,
        af: Double? = nil,
        afq: Double? = nil
    ) {
        self.vpip = vpip
        self.pfr = pfr
        self.wtsd = wtsd
        self.wsd = wsd
        self.wwsf = wwsf
        self.bbPer100 = bbPer100
        self.af = af
        self.afq = afq
    }
}

public struct PlayerAdvancedStats: Sendable, Equatable {
    public var threebetPct: Double?
    public var foldTo3betPct: Double?
    public var fourbetPct: Double?
    public var limpPct: Double?
    public var limpFoldPct: Double?
    public var atsPct: Double?
    public var foldBbVsStealPct: Double?
    public var squeezePct: Double?
    public var straddlePct: Double
    public var sawFlopPct: Double
    public var cbetFlopPct: Double?
    public var foldCbetFlopPct: Double?
    public var xrFlopPct: Double?
    public var turnBarrelPct: Double?
    public var foldTurnBarrelPct: Double?
    public var riverBetPct: Double?
    public var foldRiverBetPct: Double?
    public var donkFlopPct: Double?
    public var riverBluffPct: Double?
    public var ritAcceptPct: Double?

    public init(
        threebetPct: Double? = nil,
        foldTo3betPct: Double? = nil,
        fourbetPct: Double? = nil,
        limpPct: Double? = nil,
        limpFoldPct: Double? = nil,
        atsPct: Double? = nil,
        foldBbVsStealPct: Double? = nil,
        squeezePct: Double? = nil,
        straddlePct: Double = 0,
        sawFlopPct: Double = 0,
        cbetFlopPct: Double? = nil,
        foldCbetFlopPct: Double? = nil,
        xrFlopPct: Double? = nil,
        turnBarrelPct: Double? = nil,
        foldTurnBarrelPct: Double? = nil,
        riverBetPct: Double? = nil,
        foldRiverBetPct: Double? = nil,
        donkFlopPct: Double? = nil,
        riverBluffPct: Double? = nil,
        ritAcceptPct: Double? = nil
    ) {
        self.threebetPct = threebetPct
        self.foldTo3betPct = foldTo3betPct
        self.fourbetPct = fourbetPct
        self.limpPct = limpPct
        self.limpFoldPct = limpFoldPct
        self.atsPct = atsPct
        self.foldBbVsStealPct = foldBbVsStealPct
        self.squeezePct = squeezePct
        self.straddlePct = straddlePct
        self.sawFlopPct = sawFlopPct
        self.cbetFlopPct = cbetFlopPct
        self.foldCbetFlopPct = foldCbetFlopPct
        self.xrFlopPct = xrFlopPct
        self.turnBarrelPct = turnBarrelPct
        self.foldTurnBarrelPct = foldTurnBarrelPct
        self.riverBetPct = riverBetPct
        self.foldRiverBetPct = foldRiverBetPct
        self.donkFlopPct = donkFlopPct
        self.riverBluffPct = riverBluffPct
        self.ritAcceptPct = ritAcceptPct
    }
}

public struct PlayerPositionStatRow: Sendable, Equatable, Identifiable {
    public var position: String
    public var handsDealt: Int64
    public var vpip: Double
    public var pfr: Double
    public var threebetPct: Double?
    public var atsPct: Double?
    public var bbPer100: Double

    public var id: String { position }

    public var displayLabel: String { position.uppercased() }

    public init(
        position: String,
        handsDealt: Int64,
        vpip: Double,
        pfr: Double,
        threebetPct: Double? = nil,
        atsPct: Double? = nil,
        bbPer100: Double
    ) {
        self.position = position
        self.handsDealt = handsDealt
        self.vpip = vpip
        self.pfr = pfr
        self.threebetPct = threebetPct
        self.atsPct = atsPct
        self.bbPer100 = bbPer100
    }
}

public struct PlayerStackStatRow: Sendable, Equatable, Identifiable {
    public var stackBucket: String
    public var handsDealt: Int64
    public var vpip: Double
    public var pfr: Double
    public var threebetPct: Double?
    public var bbPer100: Double

    public var id: String { stackBucket }

    public var displayLabel: String {
        switch stackBucket.lowercased() {
        case "lt15": return "<15 BB"
        case "b15_30": return "15–30 BB"
        case "b30_60": return "30–60 BB"
        case "b60_100": return "60–100 BB"
        case "gt100": return "100+ BB"
        default: return stackBucket.uppercased()
        }
    }

    public init(
        stackBucket: String,
        handsDealt: Int64,
        vpip: Double,
        pfr: Double,
        threebetPct: Double? = nil,
        bbPer100: Double
    ) {
        self.stackBucket = stackBucket
        self.handsDealt = handsDealt
        self.vpip = vpip
        self.pfr = pfr
        self.threebetPct = threebetPct
        self.bbPer100 = bbPer100
    }
}

public struct PlayerBetSizingStats: Sendable, Equatable {
    public var smallCnt: Int64
    public var medCnt: Int64
    public var largeCnt: Int64
    public var overbetCnt: Int64
    public var smallPct: Double?
    public var medPct: Double?
    public var largePct: Double?
    public var overbetPct: Double?

    public init(
        smallCnt: Int64 = 0,
        medCnt: Int64 = 0,
        largeCnt: Int64 = 0,
        overbetCnt: Int64 = 0,
        smallPct: Double? = nil,
        medPct: Double? = nil,
        largePct: Double? = nil,
        overbetPct: Double? = nil
    ) {
        self.smallCnt = smallCnt
        self.medCnt = medCnt
        self.largeCnt = largeCnt
        self.overbetCnt = overbetCnt
        self.smallPct = smallPct
        self.medPct = medPct
        self.largePct = largePct
        self.overbetPct = overbetPct
    }
}

public struct PlayerProfitSplit: Sendable, Equatable {
    public var totalBbWonX100: Int64
    public var showdownBbWonX100: Int64
    public var nonShowdownBbWonX100: Int64
    public var bbPer100: Double
    public var showdownBbPer100: Double
    public var nonShowdownBbPer100: Double

    public init(
        totalBbWonX100: Int64 = 0,
        showdownBbWonX100: Int64 = 0,
        nonShowdownBbWonX100: Int64 = 0,
        bbPer100: Double = 0,
        showdownBbPer100: Double = 0,
        nonShowdownBbPer100: Double = 0
    ) {
        self.totalBbWonX100 = totalBbWonX100
        self.showdownBbWonX100 = showdownBbWonX100
        self.nonShowdownBbWonX100 = nonShowdownBbWonX100
        self.bbPer100 = bbPer100
        self.showdownBbPer100 = showdownBbPer100
        self.nonShowdownBbPer100 = nonShowdownBbPer100
    }
}

public struct PlayerH2hStats: Sendable, Equatable {
    public var handsTogether: Int64
    public var heroNetChips: Int64
    public var heroNetBbPer100: Double
    public var biggestPotWon: Int64
    public var biggestPotLost: Int64
    public var hero3betVsPct: Double?
    public var heroCbetWinPct: Double?
    public var villainRiverBluffPct: Double?

    public init(
        handsTogether: Int64 = 0,
        heroNetChips: Int64 = 0,
        heroNetBbPer100: Double = 0,
        biggestPotWon: Int64 = 0,
        biggestPotLost: Int64 = 0,
        hero3betVsPct: Double? = nil,
        heroCbetWinPct: Double? = nil,
        villainRiverBluffPct: Double? = nil
    ) {
        self.handsTogether = handsTogether
        self.heroNetChips = heroNetChips
        self.heroNetBbPer100 = heroNetBbPer100
        self.biggestPotWon = biggestPotWon
        self.biggestPotLost = biggestPotLost
        self.hero3betVsPct = hero3betVsPct
        self.heroCbetWinPct = heroCbetWinPct
        self.villainRiverBluffPct = villainRiverBluffPct
    }
}

public struct PlayerNoteView: Sendable, Equatable {
    public var colorTag: String
    public var noteText: String?
    public var updatedAtMs: Int64

    public init(colorTag: String = "none", noteText: String? = nil, updatedAtMs: Int64 = 0) {
        self.colorTag = colorTag
        self.noteText = noteText
        self.updatedAtMs = updatedAtMs
    }
}

public struct UpsertPlayerNoteResponse: Sendable, Equatable {
    public var ownerUserId: Int64
    public var targetUserId: Int64
    public var colorTag: String
    public var noteText: String?
    public var updatedAtMs: Int64
    public var isPro: Bool

    public init(
        ownerUserId: Int64,
        targetUserId: Int64,
        colorTag: String,
        noteText: String? = nil,
        updatedAtMs: Int64,
        isPro: Bool
    ) {
        self.ownerUserId = ownerUserId
        self.targetUserId = targetUserId
        self.colorTag = colorTag
        self.noteText = noteText
        self.updatedAtMs = updatedAtMs
        self.isPro = isPro
    }
}

public struct PlayerTournamentCareerSummary: Sendable, Equatable {
    public var tournamentsPlayed: Int64
    public var itmCount: Int64
    public var itmPct: Double?
    public var wins: Int64
    public var totalPayoutChips: Int64
    public var totalKnockouts: Int64
    public var bountiesWonChips: Int64
    public var avgFinishRank: Double?
    public var totalEntries: Int64
    public var totalRebuys: Int64
    public var totalAddons: Int64

    public init(
        tournamentsPlayed: Int64 = 0,
        itmCount: Int64 = 0,
        itmPct: Double? = nil,
        wins: Int64 = 0,
        totalPayoutChips: Int64 = 0,
        totalKnockouts: Int64 = 0,
        bountiesWonChips: Int64 = 0,
        avgFinishRank: Double? = nil,
        totalEntries: Int64 = 0,
        totalRebuys: Int64 = 0,
        totalAddons: Int64 = 0
    ) {
        self.tournamentsPlayed = tournamentsPlayed
        self.itmCount = itmCount
        self.itmPct = itmPct
        self.wins = wins
        self.totalPayoutChips = totalPayoutChips
        self.totalKnockouts = totalKnockouts
        self.bountiesWonChips = bountiesWonChips
        self.avgFinishRank = avgFinishRank
        self.totalEntries = totalEntries
        self.totalRebuys = totalRebuys
        self.totalAddons = totalAddons
    }
}

public struct StatsExploitTip: Sendable, Equatable, Identifiable {
    public var title: String
    public var body: String
    public var severity: String
    public var tone: String

    public var id: String { "\(severity)-\(title)" }

    public init(title: String, body: String, severity: String = "info", tone: String = "info") {
        self.title = title
        self.body = body
        self.severity = severity
        self.tone = tone
    }
}

public struct StatsHeroLeak: Sendable, Equatable, Identifiable {
    public var title: String
    public var body: String
    public var estimatedImpact: String

    public var id: String { title }

    public init(title: String, body: String, estimatedImpact: String) {
        self.title = title
        self.body = body
        self.estimatedImpact = estimatedImpact
    }
}

public struct ShowdownSampleView: Sendable, Equatable, Identifiable {
    public var handId: Int64
    public var tableId: Int64
    public var clubId: Int64?
    public var userId: Int64
    public var variant: String
    public var holeCards: [String]
    public var boardCards: [String]
    public var handCategory: String
    public var netDelta: Int64
    public var potSize: Int64
    public var timestampMs: Int64

    public var id: String { "\(handId)-\(userId)" }

    public init(
        handId: Int64,
        tableId: Int64,
        clubId: Int64? = nil,
        userId: Int64,
        variant: String,
        holeCards: [String] = [],
        boardCards: [String] = [],
        handCategory: String = "",
        netDelta: Int64 = 0,
        potSize: Int64 = 0,
        timestampMs: Int64 = 0
    ) {
        self.handId = handId
        self.tableId = tableId
        self.clubId = clubId
        self.userId = userId
        self.variant = variant
        self.holeCards = holeCards
        self.boardCards = boardCards
        self.handCategory = handCategory
        self.netDelta = netDelta
        self.potSize = potSize
        self.timestampMs = timestampMs
    }
}

public struct MyStatsResponse: Sendable, Equatable {
    public var userId: Int64
    public var scopeKind: String
    public var clubId: Int64?
    public var variant: String
    public var format: String
    public var isPro: Bool
    public var proLocked: Bool
    public var handsDealt: Int64
    public var sampleConfidence: String
    public var basics: PlayerBasicStats
    public var archetype: StatsArchetype
    public var tournamentCareer: PlayerTournamentCareerSummary
    public var advanced: PlayerAdvancedStats?
    public var byPosition: [PlayerPositionStatRow]?
    public var byStack: [PlayerStackStatRow]?
    public var sizing: PlayerBetSizingStats?
    public var profitSplit: PlayerProfitSplit?
    public var leaks: [StatsHeroLeak]?
    public var showdowns: [ShowdownSampleView]?
    public var complianceNotice: String

    public init(
        userId: Int64,
        scopeKind: String = "global_self",
        clubId: Int64? = nil,
        variant: String = "all",
        format: String = "all",
        isPro: Bool = false,
        proLocked: Bool = true,
        handsDealt: Int64 = 0,
        sampleConfidence: String = "low",
        basics: PlayerBasicStats = PlayerBasicStats(),
        archetype: StatsArchetype = StatsArchetype(key: "unknown", label: "Analyzing", summary: ""),
        tournamentCareer: PlayerTournamentCareerSummary = PlayerTournamentCareerSummary(),
        advanced: PlayerAdvancedStats? = nil,
        byPosition: [PlayerPositionStatRow]? = nil,
        byStack: [PlayerStackStatRow]? = nil,
        sizing: PlayerBetSizingStats? = nil,
        profitSplit: PlayerProfitSplit? = nil,
        leaks: [StatsHeroLeak]? = nil,
        showdowns: [ShowdownSampleView]? = nil,
        complianceNotice: String = STATS_COMPLIANCE_DEFAULT_NOTICE
    ) {
        self.userId = userId
        self.scopeKind = scopeKind
        self.clubId = clubId
        self.variant = variant
        self.format = format
        self.isPro = isPro
        self.proLocked = proLocked
        self.handsDealt = handsDealt
        self.sampleConfidence = sampleConfidence
        self.basics = basics
        self.archetype = archetype
        self.tournamentCareer = tournamentCareer
        self.advanced = advanced
        self.byPosition = byPosition
        self.byStack = byStack
        self.sizing = sizing
        self.profitSplit = profitSplit
        self.leaks = leaks
        self.showdowns = showdowns
        self.complianceNotice = complianceNotice
    }
}

public struct TableHudPlayer: Sendable, Equatable, Identifiable {
    public var seat: Int
    public var userId: Int64
    public var displayName: String
    public var isSelf: Bool
    public var statsSuppressed: Bool
    public var proLocked: Bool?
    public var note: PlayerNoteView?
    public var handsDealt: Int64?
    public var sampleConfidence: String?
    public var vpip: Double?
    public var pfr: Double?
    public var archetype: StatsArchetype?
    public var af: Double?
    public var threebetPct: Double?
    public var cbetFlopPct: Double?
    public var foldCbetFlopPct: Double?
    public var foldBbVsStealPct: Double?
    public var riverBluffPct: Double?
    public var wtsd: Double?
    public var wsd: Double?

    public var id: Int { seat }

    public init(
        seat: Int,
        userId: Int64,
        displayName: String,
        isSelf: Bool = false,
        statsSuppressed: Bool = false,
        proLocked: Bool? = nil,
        note: PlayerNoteView? = nil,
        handsDealt: Int64? = nil,
        sampleConfidence: String? = nil,
        vpip: Double? = nil,
        pfr: Double? = nil,
        archetype: StatsArchetype? = nil,
        af: Double? = nil,
        threebetPct: Double? = nil,
        cbetFlopPct: Double? = nil,
        foldCbetFlopPct: Double? = nil,
        foldBbVsStealPct: Double? = nil,
        riverBluffPct: Double? = nil,
        wtsd: Double? = nil,
        wsd: Double? = nil
    ) {
        self.seat = seat
        self.userId = userId
        self.displayName = displayName
        self.isSelf = isSelf
        self.statsSuppressed = statsSuppressed
        self.proLocked = proLocked
        self.note = note
        self.handsDealt = handsDealt
        self.sampleConfidence = sampleConfidence
        self.vpip = vpip
        self.pfr = pfr
        self.archetype = archetype
        self.af = af
        self.threebetPct = threebetPct
        self.cbetFlopPct = cbetFlopPct
        self.foldCbetFlopPct = foldCbetFlopPct
        self.foldBbVsStealPct = foldBbVsStealPct
        self.riverBluffPct = riverBluffPct
        self.wtsd = wtsd
        self.wsd = wsd
    }
}

public struct TableHudResponse: Sendable, Equatable {
    public var tableId: Int64
    public var clubId: Int64?
    public var variant: String
    public var format: String
    public var clubHudEnabled: Bool
    public var hudAllowed: Bool
    public var isPro: Bool
    public var players: [TableHudPlayer]
    public var complianceNotice: String

    public init(
        tableId: Int64,
        clubId: Int64? = nil,
        variant: String = "Nlh",
        format: String = "cash",
        clubHudEnabled: Bool = false,
        hudAllowed: Bool = false,
        isPro: Bool = false,
        players: [TableHudPlayer] = [],
        complianceNotice: String = STATS_COMPLIANCE_DEFAULT_NOTICE
    ) {
        self.tableId = tableId
        self.clubId = clubId
        self.variant = variant
        self.format = format
        self.clubHudEnabled = clubHudEnabled
        self.hudAllowed = hudAllowed
        self.isPro = isPro
        self.players = players
        self.complianceNotice = complianceNotice
    }
}

public struct OpponentIntelResponse: Sendable, Equatable {
    public var targetUserId: Int64
    public var clubId: Int64?
    public var variant: String
    public var isSelf: Bool
    public var hudAllowed: Bool
    public var statsSuppressed: Bool
    public var isPro: Bool
    public var proLocked: Bool
    public var note: PlayerNoteView?
    public var handsDealt: Int64?
    public var sampleConfidence: String?
    public var basics: PlayerBasicStats?
    public var archetype: StatsArchetype?
    public var advanced: PlayerAdvancedStats?
    public var byPosition: [PlayerPositionStatRow]?
    public var byStack: [PlayerStackStatRow]?
    public var sizing: PlayerBetSizingStats?
    public var profitSplit: PlayerProfitSplit?
    public var h2h: PlayerH2hStats?
    public var exploitTips: [StatsExploitTip]?
    public var showdowns: [ShowdownSampleView]?
    public var complianceNotice: String

    public init(
        targetUserId: Int64,
        clubId: Int64? = nil,
        variant: String = "all",
        isSelf: Bool = false,
        hudAllowed: Bool = true,
        statsSuppressed: Bool = false,
        isPro: Bool = false,
        proLocked: Bool = true,
        note: PlayerNoteView? = nil,
        handsDealt: Int64? = nil,
        sampleConfidence: String? = nil,
        basics: PlayerBasicStats? = nil,
        archetype: StatsArchetype? = nil,
        advanced: PlayerAdvancedStats? = nil,
        byPosition: [PlayerPositionStatRow]? = nil,
        byStack: [PlayerStackStatRow]? = nil,
        sizing: PlayerBetSizingStats? = nil,
        profitSplit: PlayerProfitSplit? = nil,
        h2h: PlayerH2hStats? = nil,
        exploitTips: [StatsExploitTip]? = nil,
        showdowns: [ShowdownSampleView]? = nil,
        complianceNotice: String = STATS_COMPLIANCE_DEFAULT_NOTICE
    ) {
        self.targetUserId = targetUserId
        self.clubId = clubId
        self.variant = variant
        self.isSelf = isSelf
        self.hudAllowed = hudAllowed
        self.statsSuppressed = statsSuppressed
        self.isPro = isPro
        self.proLocked = proLocked
        self.note = note
        self.handsDealt = handsDealt
        self.sampleConfidence = sampleConfidence
        self.basics = basics
        self.archetype = archetype
        self.advanced = advanced
        self.byPosition = byPosition
        self.byStack = byStack
        self.sizing = sizing
        self.profitSplit = profitSplit
        self.h2h = h2h
        self.exploitTips = exploitTips
        self.showdowns = showdowns
        self.complianceNotice = complianceNotice
    }
}

// MARK: - Club Upcoming Games & RSVP DTOs

public struct ClubGameSchedule: Codable, Sendable, Equatable, Identifiable {
    public var id: Int64
    public var clubId: Int64
    public var title: String
    public var variant: String
    public var smallBlind: Int64
    public var bigBlind: Int64
    public var maxSeats: Int
    public var scheduledStartMs: Int64
    public var recurrence: String
    public var timezone: String
    public var inCount: Int
    public var maybeCount: Int
    public var outCount: Int
    public var viewerRsvp: String?
    public var canManage: Bool
    public var inviteCode: String?
    public var inviteUrl: String?
    public var launchedTableId: Int64?

    public var isLive: Bool {
        (launchedTableId ?? 0) > 0
    }

    public var resolvedInviteUrl: String? {
        if let url = inviteUrl?.trimmingCharacters(in: .whitespacesAndNewlines), !url.isEmpty {
            return url
        }
        if let code = inviteCode?.trimmingCharacters(in: .whitespacesAndNewlines), !code.isEmpty {
            return "https://acekicker.app/game/\(code.uppercased())"
        }
        return nil
    }

    enum CodingKeys: String, CodingKey {
        case id
        case clubId = "club_id"
        case title
        case variant
        case smallBlind = "small_blind"
        case bigBlind = "big_blind"
        case maxSeats = "max_seats"
        case scheduledStartMs = "scheduled_start_ms"
        case recurrence
        case timezone
        case inCount = "in_count"
        case maybeCount = "maybe_count"
        case outCount = "out_count"
        case viewerRsvp = "viewer_rsvp"
        case canManage = "can_manage"
        case inviteCode = "invite_code"
        case inviteUrl = "invite_url"
        case launchedTableId = "launched_table_id"
    }

    public init(
        id: Int64,
        clubId: Int64,
        title: String,
        variant: String = "NLH",
        smallBlind: Int64 = 10,
        bigBlind: Int64 = 20,
        maxSeats: Int = 6,
        scheduledStartMs: Int64 = 0,
        recurrence: String = "once",
        timezone: String = "UTC",
        inCount: Int = 0,
        maybeCount: Int = 0,
        outCount: Int = 0,
        viewerRsvp: String? = nil,
        canManage: Bool = false,
        inviteCode: String? = nil,
        inviteUrl: String? = nil,
        launchedTableId: Int64? = nil
    ) {
        self.id = id
        self.clubId = clubId
        self.title = title
        self.variant = variant
        self.smallBlind = smallBlind
        self.bigBlind = bigBlind
        self.maxSeats = maxSeats
        self.scheduledStartMs = scheduledStartMs
        self.recurrence = recurrence
        self.timezone = timezone
        self.inCount = inCount
        self.maybeCount = maybeCount
        self.outCount = outCount
        self.viewerRsvp = viewerRsvp
        self.canManage = canManage
        self.inviteCode = inviteCode
        self.inviteUrl = inviteUrl
        self.launchedTableId = launchedTableId
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(Int64.self, forKey: .id) ?? 0
        clubId = try c.decodeIfPresent(Int64.self, forKey: .clubId) ?? 0
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "Club Game"
        variant = try c.decodeIfPresent(String.self, forKey: .variant) ?? "NLH"
        smallBlind = try c.decodeIfPresent(Int64.self, forKey: .smallBlind) ?? 10
        bigBlind = try c.decodeIfPresent(Int64.self, forKey: .bigBlind) ?? 20
        maxSeats = try c.decodeIfPresent(Int.self, forKey: .maxSeats) ?? 6
        scheduledStartMs = try c.decodeIfPresent(Int64.self, forKey: .scheduledStartMs) ?? 0
        recurrence = try c.decodeIfPresent(String.self, forKey: .recurrence) ?? "once"
        timezone = (try c.decodeIfPresent(String.self, forKey: .timezone))?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty ?? "UTC"
        inCount = try c.decodeIfPresent(Int.self, forKey: .inCount) ?? 0
        maybeCount = try c.decodeIfPresent(Int.self, forKey: .maybeCount) ?? 0
        outCount = try c.decodeIfPresent(Int.self, forKey: .outCount) ?? 0
        viewerRsvp = try c.decodeIfPresent(String.self, forKey: .viewerRsvp)
        canManage = try c.decodeIfPresent(Bool.self, forKey: .canManage) ?? false
        inviteCode = try c.decodeIfPresent(String.self, forKey: .inviteCode)?.uppercased()
        inviteUrl = try c.decodeIfPresent(String.self, forKey: .inviteUrl)
        let rawLaunched = try c.decodeIfPresent(Int64.self, forKey: .launchedTableId)
        launchedTableId = (rawLaunched ?? 0) > 0 ? rawLaunched : nil
    }
}

public let clubScheduleExpiryGraceMs: Int64 = 2 * 3_600_000

public func filterVisibleClubSchedules(
    _ schedules: [ClubGameSchedule],
    nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
) -> [ClubGameSchedule] {
    let cutoff = nowMs - clubScheduleExpiryGraceMs
    return schedules.filter { s in
        s.isLive || s.recurrence.lowercased() == "weekly" || s.scheduledStartMs >= cutoff
    }
}

public struct DisplayNameCheckResponse: Codable, Sendable, Equatable {
    public let available: Bool
    public let normalized: String
    public let reason: String?
    public let suggestions: [String]

    public init(available: Bool, normalized: String, reason: String? = nil, suggestions: [String] = []) {
        self.available = available
        self.normalized = normalized
        self.reason = reason
        self.suggestions = suggestions
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        available = try c.decodeIfPresent(Bool.self, forKey: .available) ?? false
        normalized = try c.decodeIfPresent(String.self, forKey: .normalized) ?? ""
        reason = try c.decodeIfPresent(String.self, forKey: .reason)
        suggestions = try c.decodeIfPresent([String].self, forKey: .suggestions) ?? []
    }
}

public struct ScheduleInviteDetailResponse: Codable, Sendable, Equatable, Identifiable {
    public var id: String { schedule.inviteCode ?? "\(schedule.id)" }
    public let schedule: ClubGameSchedule
    public let clubId: Int64
    public let clubName: String
    public var clubMembershipStatus: String
    public let autoApproveJoinRequests: Bool
    public let inviteUrl: String?

    enum CodingKeys: String, CodingKey {
        case schedule
        case clubId = "club_id"
        case clubName = "club_name"
        case clubMembershipStatus = "club_membership_status"
        case autoApproveJoinRequests = "auto_approve_join_requests"
        case inviteUrl = "invite_url"
    }

    public init(
        schedule: ClubGameSchedule,
        clubId: Int64,
        clubName: String,
        clubMembershipStatus: String,
        autoApproveJoinRequests: Bool,
        inviteUrl: String? = nil
    ) {
        self.schedule = schedule
        self.clubId = clubId
        self.clubName = clubName
        self.clubMembershipStatus = clubMembershipStatus
        self.autoApproveJoinRequests = autoApproveJoinRequests
        self.inviteUrl = inviteUrl
    }
}

public struct ScheduleInviteRsvpResponse: Codable, Sendable, Equatable {
    public let schedule: ClubGameSchedule
    public let clubId: Int64
    public let clubName: String
    public let clubMembershipStatus: String
    public let joinedClub: Bool
    public let clubJoinPending: Bool
    public let inviteUrl: String?

    enum CodingKeys: String, CodingKey {
        case schedule
        case clubId = "club_id"
        case clubName = "club_name"
        case clubMembershipStatus = "club_membership_status"
        case joinedClub = "joined_club"
        case clubJoinPending = "club_join_pending"
        case inviteUrl = "invite_url"
    }
}

public let clubScheduleBlindPresets: [(Int64, Int64)] = [(5, 10), (10, 20), (25, 50), (50, 100)]
public let clubScheduleSeatOptions: [Int] = [2, 6, 9]

public struct ScheduleQuickTimeOption: Sendable, Equatable, Identifiable {
    public let id: String
    public let label: String
    public let date: Date

    public init(id: String, label: String, date: Date) {
        self.id = id
        self.label = label
        self.date = date
    }
}

private func nextClubScheduleWeekdayDate(
    now: Date,
    weekday: Int,
    hour: Int,
    calendar: Calendar
) -> Date {
    var comps = calendar.dateComponents([.year, .month, .day], from: now)
    comps.hour = hour
    comps.minute = 0
    comps.second = 0
    var candidate = calendar.date(from: comps) ?? now.addingTimeInterval(3600)
    var safety = 0
    while (calendar.component(.weekday, from: candidate) != weekday || candidate <= now) && safety < 14 {
        candidate = calendar.date(byAdding: .day, value: 1, to: candidate) ?? candidate.addingTimeInterval(86_400)
        safety += 1
    }
    return candidate
}

public func defaultClubScheduleStartDate(
    now: Date = Date(),
    calendar: Calendar = .current
) -> Date {
    nextClubScheduleWeekdayDate(now: now, weekday: 6, hour: 21, calendar: calendar)
}

public func buildScheduleQuickTimeOptions(
    now: Date = Date(),
    calendar: Calendar = .current
) -> [ScheduleQuickTimeOption] {
    let hour = calendar.component(.hour, from: now)
    let minute = calendar.component(.minute, from: now)
    let firstOption: ScheduleQuickTimeOption
    if hour < 19 || (hour == 19 && minute < 30) {
        var comps = calendar.dateComponents([.year, .month, .day], from: now)
        comps.hour = 20
        comps.minute = 0
        comps.second = 0
        let tonight = calendar.date(from: comps) ?? now.addingTimeInterval(3600)
        firstOption = ScheduleQuickTimeOption(id: "tonight", label: "Tonight 8 PM", date: tonight)
    } else {
        let base = now.addingTimeInterval(2 * 3600)
        let mins = calendar.component(.minute, from: base)
        let secs = calendar.component(.second, from: base)
        let remainder = mins % 30
        var rounded = base
        if remainder != 0 || secs > 0 {
            let addMins = remainder == 0 ? 0 : (30 - remainder)
            rounded = calendar.date(byAdding: .minute, value: addMins, to: base) ?? base
        }
        var comps = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: rounded)
        comps.second = 0
        let inTwoHrs = calendar.date(from: comps) ?? base
        firstOption = ScheduleQuickTimeOption(id: "in2hrs", label: "In 2 hrs", date: inTwoHrs)
    }

    let tomorrowBase = calendar.date(byAdding: .day, value: 1, to: now) ?? now.addingTimeInterval(86_400)
    var tomorrowComps = calendar.dateComponents([.year, .month, .day], from: tomorrowBase)
    tomorrowComps.hour = 20
    tomorrowComps.minute = 0
    tomorrowComps.second = 0
    let tomorrow = calendar.date(from: tomorrowComps) ?? tomorrowBase

    let friday = nextClubScheduleWeekdayDate(now: now, weekday: 6, hour: 21, calendar: calendar)
    let saturday = nextClubScheduleWeekdayDate(now: now, weekday: 7, hour: 21, calendar: calendar)

    return [
        firstOption,
        ScheduleQuickTimeOption(id: "tomorrow", label: "Tomorrow 8 PM", date: tomorrow),
        ScheduleQuickTimeOption(id: "fri", label: "Fri 9 PM", date: friday),
        ScheduleQuickTimeOption(id: "sat", label: "Sat 9 PM", date: saturday),
    ]
}

public func formatAutoScheduleTitle(
    date: Date,
    variant: String,
    calendar: Calendar = .current,
    locale: Locale = .current
) -> String {
    let formatter = DateFormatter()
    formatter.locale = locale
    formatter.timeZone = calendar.timeZone
    formatter.dateFormat = "EEEE"
    let weekday = formatter.string(from: date)
    let hour = calendar.component(.hour, from: date)
    let period: String
    if hour >= 17 {
        period = "Night"
    } else if hour >= 12 {
        period = "Afternoon"
    } else {
        period = "Game"
    }
    let trimmedVariant = variant.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
    let normalizedVariant = trimmedVariant.isEmpty ? "NLH" : trimmedVariant
    return String("\(weekday) \(period) \(normalizedVariant)".prefix(80))
}

public func validateClubScheduleInput(
    title: String,
    smallBlind: Int64?,
    bigBlind: Int64?,
    maxSeats: Int,
    scheduledStartMs: Int64,
    nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000.0)
) -> String? {
    let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.count < 2 {
        return "Game title must be at least 2 characters."
    }
    if trimmed.count > 80 {
        return "Game title must be 80 characters or fewer."
    }
    guard let sb = smallBlind, let bb = bigBlind, sb > 0, bb >= sb else {
        return "Enter valid Play Chips blinds (Big Blind must be \u{2265} Small Blind)."
    }
    if maxSeats < 2 || maxSeats > 9 {
        return "Max seats must be between 2 and 9."
    }
    if scheduledStartMs <= nowMs {
        return "Choose a start time in the future."
    }
    return nil
}

public struct ClubSchedulesResponse: Codable, Sendable, Equatable {
    public var schedules: [ClubGameSchedule]

    public init(schedules: [ClubGameSchedule] = []) {
        self.schedules = schedules
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schedules = try c.decodeIfPresent([ClubGameSchedule].self, forKey: .schedules) ?? []
    }
}

public struct CreateClubScheduleRequest: Codable, Sendable, Equatable {
    public var title: String
    public var variant: String
    public var smallBlind: Int64
    public var bigBlind: Int64
    public var maxSeats: Int
    public var scheduledStartMs: Int64
    public var recurrence: String
    public var timezone: String

    enum CodingKeys: String, CodingKey {
        case title
        case variant
        case smallBlind = "small_blind"
        case bigBlind = "big_blind"
        case maxSeats = "max_seats"
        case scheduledStartMs = "scheduled_start_ms"
        case recurrence
        case timezone
    }

    public init(
        title: String,
        variant: String = "NLH",
        smallBlind: Int64 = 10,
        bigBlind: Int64 = 20,
        maxSeats: Int = 6,
        scheduledStartMs: Int64,
        recurrence: String = "once",
        timezone: String = TimeZone.current.identifier
    ) {
        self.title = title
        self.variant = variant
        self.smallBlind = smallBlind
        self.bigBlind = bigBlind
        self.maxSeats = maxSeats
        self.scheduledStartMs = scheduledStartMs
        self.recurrence = recurrence
        self.timezone = timezone
    }
}

public struct CreateClubScheduleResponse: Codable, Sendable, Equatable {
    public var schedule: ClubGameSchedule

    public init(schedule: ClubGameSchedule) {
        self.schedule = schedule
    }
}

public struct ClubScheduleRsvpRequest: Codable, Sendable, Equatable {
    public var status: String

    public init(status: String) {
        self.status = status
    }
}

public struct CancelClubScheduleResponse: Codable, Sendable, Equatable {
    public var cancelled: Bool

    public init(cancelled: Bool = false) {
        self.cancelled = cancelled
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        cancelled = try c.decodeIfPresent(Bool.self, forKey: .cancelled) ?? false
    }
}

public struct HandStoryCardData: Sendable, Equatable {
    public let headlineRibbon: String
    public let stakesLine: String
    public let winnerDisplayName: String
    public let potChipsFormatted: String
    public let potBbLabel: String?
    public let potSubtitle: String
    public let handRankLabel: String
    public let featuredName: String
    public let featuredHoleCards: [Int]
    public let runnerUpName: String?
    public let runnerUpHoleCards: [Int]
    public let runnerUpHandLabel: String
    public let extraShowdownOpponents: Int
    public let boardA: [Int]
    public let boardB: [Int]
    public let winningCardsA: Set<Int>
    public let winningCardsB: Set<Int>
    public let actionLine: String?
    public let hasBoardB: Bool

    public static func from(
        replay: HandReplayView,
        heroUserId: Int64 = 0,
        handNumber: Int64 = 0
    ) -> HandStoryCardData {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "en_US")

        let boardA = replay.boardA.filter { (0...51).contains($0) }
        let boardB = (replay.boardB ?? []).filter { (0...51).contains($0) }
        let hasBoardB = !boardB.isEmpty
        let winningCardsA = Set(replay.winningCards.filter { (0...51).contains($0) })
        let winningCardsB = Set(replay.winningCardsB.filter { (0...51).contains($0) })

        let winnerNames: [String]
        if !replay.winnerNames.isEmpty {
            winnerNames = replay.winnerNames
        } else if let top = replay.participants.max(by: { $0.netDelta < $1.netDelta }), top.netDelta > 0 {
            winnerNames = [top.displayName]
        } else {
            winnerNames = []
        }

        let winnerDisplayName: String
        if winnerNames.count > 1 {
            winnerDisplayName = winnerNames.joined(separator: " & ")
        } else if let first = winnerNames.first {
            winnerDisplayName = first
        } else {
            winnerDisplayName = "Showdown Winner"
        }

        let run1WinnerNames = replay.boardAWinnerNames.isEmpty ? winnerNames : replay.boardAWinnerNames

        let featuredPlayer: ReplayParticipant? =
            replay.participants.first { p in
                run1WinnerNames.contains { $0.caseInsensitiveCompare(p.displayName) == .orderedSame } &&
                    p.holeCards.contains { if let c = $0 { return (0...51).contains(c) } else { return false } }
            }
            ?? replay.participants.first { p in
                heroUserId > 0 && p.userId == heroUserId &&
                    p.holeCards.contains { if let c = $0 { return (0...51).contains(c) } else { return false } }
            }
            ?? replay.participants.first { p in
                p.holeCards.contains { if let c = $0 { return (0...51).contains(c) } else { return false } }
            }

        let featuredHoleCards = (featuredPlayer?.holeCards ?? []).compactMap { $0 }.filter { (0...51).contains($0) }
        let trimmedFeatured = featuredPlayer?.displayName.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let featuredName = trimmedFeatured.isEmpty ? "WINNING HAND" : trimmedFeatured

        let otherRevealed = replay.participants.filter { p in
            p.seat != featuredPlayer?.seat &&
                p.holeCards.compactMap { $0 }.filter { (0...51).contains($0) }.count >= 2
        }
        let nonWinnerRevealed = otherRevealed.filter { p in
            !run1WinnerNames.contains { $0.caseInsensitiveCompare(p.displayName) == .orderedSame }
        }
        let candidatePool = nonWinnerRevealed.isEmpty ? otherRevealed : nonWinnerRevealed
        let runnerUp = candidatePool.min { a, b in
            if a.netDelta != b.netDelta { return a.netDelta < b.netDelta }
            return a.seat < b.seat
        }
        let runnerUpHoleCards = (runnerUp?.holeCards ?? []).compactMap { $0 }.filter { (0...51).contains($0) }
        let rawRunnerName = runnerUp?.displayName.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let runnerUpName: String? = rawRunnerName.isEmpty ? nil : String(rawRunnerName.prefix(18))
        let extraShowdownOpponents = max(otherRevealed.count - 1, 0)

        let trimmedStoryVariant = replay.variant.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let evalVariant: GameVariant = {
            if trimmedStoryVariant == "PLO5" ||
                featuredHoleCards.count >= 5 ||
                runnerUpHoleCards.count >= 5
            {
                return .plo5
            }
            if trimmedStoryVariant == "PLO4" ||
                trimmedStoryVariant == "PLO" ||
                featuredHoleCards.count >= 4 ||
                runnerUpHoleCards.count >= 4
            {
                return .plo4
            }
            return .nlh
        }()

        let runnerUpHandLabel: String
        if let runnerUp, runnerUpHoleCards.count >= 2 {
            let evaluated = PokerHandEvaluator.evaluateLabel(
                holeCards: runnerUpHoleCards.map { PokerCard($0) },
                boardA: boardA.map { PokerCard($0) },
                boardB: boardB.map { PokerCard($0) },
                variant: evalVariant,
                isDoubleBoard: hasBoardB
            )
            if let evaluated, !evaluated.isEmpty {
                runnerUpHandLabel = evaluated
            } else if let cat = replay.timeline.first(where: {
                $0.kind.caseInsensitiveCompare("showdown") == .orderedSame &&
                    $0.seat == runnerUp.seat &&
                    !($0.category?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
            })?.category {
                runnerUpHandLabel = cat.trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
                runnerUpHandLabel = ""
            }
        } else {
            runnerUpHandLabel = ""
        }

        let potChipsFormatted = formatter.string(from: NSNumber(value: replay.totalPot)) ?? String(replay.totalPot)
        let potBbValue: Double? = replay.bigBlind > 0 ? Double(replay.totalPot) / Double(replay.bigBlind) : nil
        let potBbLabel: String? = potBbValue.map { bb in
            let fmt = bb.rounded() == bb ? String(Int64(bb)) : String(format: "%.1f", bb)
            return "\(fmt) BB"
        }
        let potSubtitle = potBbLabel.map { "PLAY CHIPS POT \u{2022} \($0)" } ?? "PLAY CHIPS POT"

        let primaryRaw = replay.winningHand.trimmingCharacters(in: .whitespacesAndNewlines)
        let secondaryRaw = replay.winningHandB?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let isUnshownWin = primaryRaw.caseInsensitiveCompare("Won without showdown") == .orderedSame && runnerUpName == nil
        let featuredIsRun1Winner = featuredPlayer.map { fp in
            run1WinnerNames.contains { $0.caseInsensitiveCompare(fp.displayName) == .orderedSame }
        } ?? false
        let run1WinnerEval: String? = (featuredIsRun1Winner && featuredHoleCards.count >= 2 && boardA.count >= 3 && !isUnshownWin)
            ? PokerHandEvaluator.evaluateLabel(
                holeCards: featuredHoleCards.map { PokerCard($0) },
                boardA: boardA.map { PokerCard($0) },
                variant: evalVariant
            )
            : nil
        let run2WinnerEval: String? = {
            guard hasBoardB, boardB.count >= 3, !isUnshownWin else { return nil }
            let run2Names = replay.boardBWinnerNames.isEmpty ? winnerNames : replay.boardBWinnerNames
            let run2Player = replay.participants.first { p in
                run2Names.contains { $0.caseInsensitiveCompare(p.displayName) == .orderedSame } &&
                    p.holeCards.compactMap { $0 }.filter { (0...51).contains($0) }.count >= 2
            }
            let run2Cards = (run2Player?.holeCards ?? []).compactMap { $0 }.filter { (0...51).contains($0) }
            guard run2Cards.count >= 2 else { return nil }
            return PokerHandEvaluator.evaluateLabel(
                holeCards: run2Cards.map { PokerCard($0) },
                boardA: boardB.map { PokerCard($0) },
                variant: evalVariant
            )
        }()
        let primaryRank = (run1WinnerEval.flatMap { $0.isEmpty ? nil : $0 }) ?? primaryRaw
        let secondaryRank = (run2WinnerEval.flatMap { $0.isEmpty ? nil : $0 }) ?? secondaryRaw
        var handRankLabel = primaryRank.isEmpty ? (boardA.count >= 5 ? "Showdown" : "Hand Complete") : primaryRank
        if !secondaryRank.isEmpty {
            handRankLabel += " / \(secondaryRank)"
        }
        let lowerHand = handRankLabel.lowercased()

        let preflopRaises = replay.timeline.filter { ev in
            ev.street.caseInsensitiveCompare("preflop") == .orderedSame &&
                (ev.kind.caseInsensitiveCompare("raise") == .orderedSame || ev.kind.caseInsensitiveCompare("raise_to") == .orderedSame)
        }.count
        let allInEvent = replay.timeline.first { ev in
            ev.kind.localizedCaseInsensitiveContains("all_in") ||
                ev.kind.localizedCaseInsensitiveContains("allin") ||
                ev.label.localizedCaseInsensitiveContains("all-in") ||
                ev.label.localizedCaseInsensitiveContains("all in")
        }
        let isAllInShowdown = allInEvent != nil && runnerUpName != nil

        let actionLine: String?
        if hasBoardB {
            actionLine = nil
        } else {
            let streetRaw = allInEvent?.street.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let allInStreet: String? = (!streetRaw.isEmpty && streetRaw.caseInsensitiveCompare("showdown") != .orderedSame)
                ? streetRaw.prefix(1).uppercased() + streetRaw.dropFirst().lowercased()
                : nil
            if preflopRaises >= 2, let allInStreet, allInStreet.caseInsensitiveCompare("Preflop") != .orderedSame {
                actionLine = "3-Bet Preflop \u{2192} All-In \(allInStreet)"
            } else if preflopRaises >= 2, allInStreet != nil {
                actionLine = "3-Bet All-In Preflop \u{2022} Showdown"
            } else if let allInStreet, runnerUpName != nil {
                actionLine = "All-In \(allInStreet) \u{2022} Showdown"
            } else if preflopRaises >= 2, runnerUpName != nil {
                actionLine = "3-Bet Pot \u{2022} Showdown"
            } else if runnerUpName != nil {
                actionLine = "Showdown"
            } else {
                actionLine = nil
            }
        }

        let headlineRibbon: String
        if lowerHand.contains("royal flush") {
            headlineRibbon = (potBbValue ?? 0) >= 20 && potBbLabel != nil ? "ROYAL FLUSH! \u{2022} \(potBbLabel!)" : "ROYAL FLUSH!"
        } else if lowerHand.contains("straight flush") {
            headlineRibbon = (potBbValue ?? 0) >= 20 && potBbLabel != nil ? "STRAIGHT FLUSH! \u{2022} \(potBbLabel!)" : "STRAIGHT FLUSH!"
        } else if (lowerHand.contains("four of a kind") || lowerHand.contains("quads")) && !lowerHand.contains("board quads") {
            headlineRibbon = (potBbValue ?? 0) >= 20 && potBbLabel != nil ? "QUADS! \u{2022} \(potBbLabel!)" : "QUADS!"
        } else if hasBoardB {
            headlineRibbon = potBbLabel.map { "RUN IT TWICE \u{2022} \($0)" } ?? "RUN IT TWICE"
        } else if (potBbValue ?? 0) >= 100, let potBbLabel {
            headlineRibbon = "MONSTER POT \u{2022} \(potBbLabel)"
        } else if lowerHand.contains("ace kicker") {
            headlineRibbon = (potBbValue ?? 0) >= 20 && potBbLabel != nil ? "ACE KICKER! \u{2022} \(potBbLabel!)" : "ACE KICKER!"
        } else if isAllInShowdown {
            headlineRibbon = (potBbValue ?? 0) >= 40 && potBbLabel != nil ? "ALL-IN SHOWDOWN \u{2022} \(potBbLabel!)" : "ALL-IN SHOWDOWN"
        } else if (potBbValue ?? 0) >= 50, let potBbLabel {
            headlineRibbon = "BIG POT \u{2022} \(potBbLabel)"
        } else if runnerUpName != nil {
            headlineRibbon = "SHOWDOWN MATCHUP"
        } else {
            headlineRibbon = "HAND OF THE NIGHT"
        }

        let displayHandNum = handNumber > 0 ? handNumber : replay.handId
        let trimmedVariant = replay.variant.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let variantText = trimmedVariant.isEmpty ? "NLH" : trimmedVariant
        let blindsText = (replay.smallBlind > 0 && replay.bigBlind > 0) ? "\(replay.smallBlind)/\(replay.bigBlind)" : ""
        var metaParts: [String] = [blindsText.isEmpty ? variantText : "\(variantText) \(blindsText)"]
        if displayHandNum > 0 { metaParts.append("HAND #\(displayHandNum)") }
        let stakesLine = metaParts.joined(separator: " \u{2022} ")

        return HandStoryCardData(
            headlineRibbon: headlineRibbon,
            stakesLine: stakesLine,
            winnerDisplayName: winnerDisplayName,
            potChipsFormatted: potChipsFormatted,
            potBbLabel: potBbLabel,
            potSubtitle: potSubtitle,
            handRankLabel: handRankLabel,
            featuredName: featuredName,
            featuredHoleCards: featuredHoleCards,
            runnerUpName: runnerUpName,
            runnerUpHoleCards: runnerUpHoleCards,
            runnerUpHandLabel: runnerUpHandLabel,
            extraShowdownOpponents: extraShowdownOpponents,
            boardA: boardA,
            boardB: boardB,
            winningCardsA: winningCardsA,
            winningCardsB: winningCardsB,
            actionLine: actionLine,
            hasBoardB: hasBoardB
        )
    }
}

public struct StoryCardPipSpec: Sendable, Equatable {
    public let x: Double
    public let y: Double
    public let inverted: Bool

    public init(x: Double, y: Double, inverted: Bool) {
        self.x = x
        self.y = y
        self.inverted = inverted
    }
}

public func storyCardPipSpecs(rankIndex: Int) -> [StoryCardPipSpec] {
    switch rankIndex {
    case 0: // 2
        return [
            StoryCardPipSpec(x: 0.50, y: 0.22, inverted: false),
            StoryCardPipSpec(x: 0.50, y: 0.78, inverted: true),
        ]
    case 1: // 3
        return [
            StoryCardPipSpec(x: 0.50, y: 0.22, inverted: false),
            StoryCardPipSpec(x: 0.50, y: 0.50, inverted: false),
            StoryCardPipSpec(x: 0.50, y: 0.78, inverted: true),
        ]
    case 2: // 4
        return [
            StoryCardPipSpec(x: 0.34, y: 0.22, inverted: false),
            StoryCardPipSpec(x: 0.66, y: 0.22, inverted: false),
            StoryCardPipSpec(x: 0.34, y: 0.78, inverted: true),
            StoryCardPipSpec(x: 0.66, y: 0.78, inverted: true),
        ]
    case 3: // 5
        return [
            StoryCardPipSpec(x: 0.34, y: 0.22, inverted: false),
            StoryCardPipSpec(x: 0.66, y: 0.22, inverted: false),
            StoryCardPipSpec(x: 0.50, y: 0.50, inverted: false),
            StoryCardPipSpec(x: 0.34, y: 0.78, inverted: true),
            StoryCardPipSpec(x: 0.66, y: 0.78, inverted: true),
        ]
    case 4: // 6
        return [
            StoryCardPipSpec(x: 0.34, y: 0.22, inverted: false),
            StoryCardPipSpec(x: 0.66, y: 0.22, inverted: false),
            StoryCardPipSpec(x: 0.34, y: 0.50, inverted: false),
            StoryCardPipSpec(x: 0.66, y: 0.50, inverted: false),
            StoryCardPipSpec(x: 0.34, y: 0.78, inverted: true),
            StoryCardPipSpec(x: 0.66, y: 0.78, inverted: true),
        ]
    case 5: // 7
        return [
            StoryCardPipSpec(x: 0.34, y: 0.22, inverted: false),
            StoryCardPipSpec(x: 0.66, y: 0.22, inverted: false),
            StoryCardPipSpec(x: 0.50, y: 0.35, inverted: false),
            StoryCardPipSpec(x: 0.34, y: 0.50, inverted: false),
            StoryCardPipSpec(x: 0.66, y: 0.50, inverted: false),
            StoryCardPipSpec(x: 0.34, y: 0.78, inverted: true),
            StoryCardPipSpec(x: 0.66, y: 0.78, inverted: true),
        ]
    case 6: // 8
        return [
            StoryCardPipSpec(x: 0.34, y: 0.22, inverted: false),
            StoryCardPipSpec(x: 0.66, y: 0.22, inverted: false),
            StoryCardPipSpec(x: 0.50, y: 0.35, inverted: false),
            StoryCardPipSpec(x: 0.34, y: 0.50, inverted: false),
            StoryCardPipSpec(x: 0.66, y: 0.50, inverted: false),
            StoryCardPipSpec(x: 0.50, y: 0.65, inverted: true),
            StoryCardPipSpec(x: 0.34, y: 0.78, inverted: true),
            StoryCardPipSpec(x: 0.66, y: 0.78, inverted: true),
        ]
    case 7: // 9
        return [
            StoryCardPipSpec(x: 0.34, y: 0.20, inverted: false),
            StoryCardPipSpec(x: 0.66, y: 0.20, inverted: false),
            StoryCardPipSpec(x: 0.34, y: 0.40, inverted: false),
            StoryCardPipSpec(x: 0.66, y: 0.40, inverted: false),
            StoryCardPipSpec(x: 0.50, y: 0.50, inverted: false),
            StoryCardPipSpec(x: 0.34, y: 0.60, inverted: true),
            StoryCardPipSpec(x: 0.66, y: 0.60, inverted: true),
            StoryCardPipSpec(x: 0.34, y: 0.80, inverted: true),
            StoryCardPipSpec(x: 0.66, y: 0.80, inverted: true),
        ]
    case 8: // 10
        return [
            StoryCardPipSpec(x: 0.34, y: 0.20, inverted: false),
            StoryCardPipSpec(x: 0.66, y: 0.20, inverted: false),
            StoryCardPipSpec(x: 0.50, y: 0.30, inverted: false),
            StoryCardPipSpec(x: 0.34, y: 0.40, inverted: false),
            StoryCardPipSpec(x: 0.66, y: 0.40, inverted: false),
            StoryCardPipSpec(x: 0.34, y: 0.60, inverted: true),
            StoryCardPipSpec(x: 0.66, y: 0.60, inverted: true),
            StoryCardPipSpec(x: 0.50, y: 0.70, inverted: true),
            StoryCardPipSpec(x: 0.34, y: 0.80, inverted: true),
            StoryCardPipSpec(x: 0.66, y: 0.80, inverted: true),
        ]
    default:
        return []
    }
}

// MARK: - Beginner-Friendly Stat Glossary & Live Interpretation

public enum StatGlossaryCategory: String, CaseIterable, Identifiable, Sendable {
    case core = "CORE"
    case winRate = "WIN_RATE"
    case preflop = "PREFLOP"
    case postflop = "POSTFLOP"
    case tablesAndPositions = "TABLES_AND_POSITIONS"
    case tournaments = "TOURNAMENTS"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .core: return "Core Basics"
        case .winRate: return "Win Rate & Showdown"
        case .preflop: return "Preflop Actions"
        case .postflop: return "Postflop & Sizing"
        case .tablesAndPositions: return "Positions, Stacks & Leaks"
        case .tournaments: return "Tournaments"
        }
    }
}

public struct StatGlossaryEntry: Identifiable, Sendable, Equatable {
    public let key: String
    public let badge: String
    public let fullName: String
    public let category: StatGlossaryCategory
    public let summary: String
    public let typicalRange: String
    public let tip: String

    public var id: String { key }

    public init(
        key: String,
        badge: String,
        fullName: String,
        category: StatGlossaryCategory,
        summary: String,
        typicalRange: String,
        tip: String
    ) {
        self.key = key
        self.badge = badge
        self.fullName = fullName
        self.category = category
        self.summary = summary
        self.typicalRange = typicalRange
        self.tip = tip
    }
}

public enum StatGlossary {
    public static let entries: [StatGlossaryEntry] = [
        // Core Basics
        StatGlossaryEntry(
            key: "hands",
            badge: "HANDS",
            fullName: "Hands Dealt",
            category: .core,
            summary: "Total hands played in the selected filter. Every other percentage becomes more trustworthy as this number grows.",
            typicalRange: "30+ unlocks Archetype • 100+ developing • 1,000+ reliable win rate",
            tip: "Before drawing big conclusions from your percentages, check how many hands are in the sample."
        ),
        StatGlossaryEntry(
            key: "vpip",
            badge: "VPIP",
            fullName: "Voluntarily Put Chips In Pot",
            category: .core,
            summary: "How often you choose to call or raise before the flop (forced blinds don't count unless you put extra chips in).",
            typicalRange: "20–30% balanced (6-max) • <18% tight • >35% loose",
            tip: "Think of VPIP as how picky you are with starting hands. Tighter players wait for stronger cards."
        ),
        StatGlossaryEntry(
            key: "pfr",
            badge: "PFR",
            fullName: "Preflop Raise",
            category: .core,
            summary: "How often you enter a pot by raising before the flop instead of just calling.",
            typicalRange: "15–24% balanced • ideally within ~6 points of VPIP",
            tip: "A big gap between VPIP and PFR means you are calling preflop a lot instead of taking control by raising."
        ),
        StatGlossaryEntry(
            key: "bb_per_100",
            badge: "BB/100",
            fullName: "Virtual Chip Win Rate (BB/100)",
            category: .core,
            summary: "Average big blinds of Play Chips won or lost per 100 hands, so you can compare results fairly across different blinds. No Cash Value.",
            typicalRange: "Over 1,000+ hands: +5 to +15 BB/100 is strong • 0 is break-even • <100 hands swings wildly (±200+)",
            tip: "Don't overreact to huge numbers like +310 or -250 in a small session — a couple of big pots move BB/100 dramatically early on."
        ),
        StatGlossaryEntry(
            key: "af",
            badge: "AF",
            fullName: "Aggression Factor",
            category: .core,
            summary: "Ratio of your bets and raises compared to calls after the flop: (Bets + Raises) ÷ Calls.",
            typicalRange: "2.0–3.5 balanced • <1.5 passive • >4.0 very aggressive",
            tip: "Higher AF means you tend to bet or raise rather than just calling. Very low AF often means missing value or giving free cards."
        ),
        StatGlossaryEntry(
            key: "afq",
            badge: "AFq",
            fullName: "Aggression Frequency",
            category: .core,
            summary: "Percentage of postflop turns where you bet or raise instead of checking, calling, or folding.",
            typicalRange: "40–55% balanced • <35% passive • >60% very aggressive",
            tip: "Unlike AF, AFq also counts folds, making it easier to read on small samples."
        ),
        StatGlossaryEntry(
            key: "wtsd",
            badge: "WTSD",
            fullName: "Went to Showdown",
            category: .core,
            summary: "After seeing the flop, how often you stay in all the way until cards are flipped at showdown.",
            typicalRange: "24–32% balanced • >35% calling down light • <20% folding often",
            tip: "Compare WTSD with W$SD: going to showdown often only works if you win a healthy share when you get there." // compliance-allow: standard poker stat acronym W$SD (Won at Showdown)
        ),
        StatGlossaryEntry(
            key: "wsd",
            badge: "W$SD", // compliance-allow: standard poker stat acronym W$SD (Won at Showdown)
            fullName: "Won at Showdown",
            category: .core,
            summary: "How often you win the pot once you reach showdown and cards are revealed.",
            typicalRange: "48–56% balanced • <45% calling too light • >58% very strong",
            tip: "A very high W$SD with a very low WTSD usually means you only stick around with monster hands." // compliance-allow: standard poker stat acronym W$SD (Won at Showdown)
        ),
        StatGlossaryEntry(
            key: "wwsf",
            badge: "WWSF",
            fullName: "Won When Saw Flop",
            category: .core,
            summary: "Percentage of pots you win — either at showdown or by making opponents fold — after seeing the flop.",
            typicalRange: "42–52% balanced • >54% very active postflop",
            tip: "If your WWSF is low, you may be giving up too many flops when nobody hits a big hand."
        ),
        StatGlossaryEntry(
            key: "archetype",
            badge: "STYLE",
            fullName: "Player Archetype",
            category: .core,
            summary: "A quick playstyle label (like Tight-Aggressive, Loose-Aggressive, Nit, or Calling Station) calculated from your VPIP, PFR, and aggression.",
            typicalRange: "Unlocks once you pass the minimum hand count for the selected filter",
            tip: "Treat archetypes as a quick snapshot, not a fixed label — players often adjust styles by stake or table flow."
        ),
        StatGlossaryEntry(
            key: "sample_confidence",
            badge: "SAMPLE",
            fullName: "Sample Confidence",
            category: .core,
            summary: "Shows how reliable these numbers are based on hands dealt: Low under 30–99 hands, Developing in the middle, Reliable at 100+ hands.",
            typicalRange: "Preflop stats stabilize around 100+ hands • BB/100 needs 1,000+ hands",
            tip: "Use Low-sample stats as fun context only; rely on Reliable samples when adjusting your strategy."
        ),

        // Win Rate & Showdown Split
        StatGlossaryEntry(
            key: "profit_split",
            badge: "SPLIT",
            fullName: "Showdown vs Non-Showdown BB/100",
            category: .winRate,
            summary: "Splits your total Virtual Chip Win Rate into Play Chips won when cards are flipped at showdown versus won earlier when opponents fold.",
            typicalRange: "Many steady players show a positive Showdown line with a flat or slightly negative Non-Showdown line",
            tip: "If Non-Showdown is plunging steeply, you may be folding too much to pressure or giving up pots too easily."
        ),
        StatGlossaryEntry(
            key: "showdown_bb_per_100",
            badge: "SD BB/100",
            fullName: "Showdown BB/100",
            category: .winRate,
            summary: "Your Play Chips win rate specifically from pots that went all the way to showdown (often called the Blue Line).",
            typicalRange: "Positive in most winning samples",
            tip: "Driven by strong hand selection, solid value betting, and avoiding hopeless bluff-catches."
        ),
        StatGlossaryEntry(
            key: "non_showdown_bb_per_100",
            badge: "NON-SD",
            fullName: "Non-Showdown BB/100",
            category: .winRate,
            summary: "Your Play Chips win rate in pots decided before showdown through steals, continuation bets, bluffs, and folds (often called the Red Line).",
            typicalRange: "Often near 0 or slightly negative for solid tight players; positive for aggressive players",
            tip: "Look at Showdown and Non-Showdown together — the total BB/100 is simply both lines added together."
        ),
        StatGlossaryEntry(
            key: "recent_showdowns",
            badge: "REVEALED",
            fullName: "Recent Revealed Showdowns",
            category: .winRate,
            summary: "Recent hands where cards were flipped at showdown, showing hole cards, community board, pot size, and Play Chips result.",
            typicalRange: "Up to the most recent revealed showdowns in your filter",
            tip: "Scanning showdowns helps you spot patterns in what hands reach the river and how big pots played out."
        ),

        // Preflop Actions
        StatGlossaryEntry(
            key: "preflop_frequencies",
            badge: "PREFLOP",
            fullName: "Preflop Tendencies",
            category: .preflop,
            summary: "Tracks how often you re-raise, limp, steal blinds, or defend your Big Blind before the first three community cards are dealt.",
            typicalRange: "Stabilizes noticeably faster than postflop stats",
            tip: "Start with 3-Bet, Limp, and ATS first — those three explain most preflop styles."
        ),
        StatGlossaryEntry(
            key: "threebet",
            badge: "3-BET",
            fullName: "3-Bet Frequency",
            category: .preflop,
            summary: "How often you re-raise an opponent's opening raise before the flop (the blind is bet 1, open raise is bet 2, re-raise is the 3-bet).",
            typicalRange: "6–11% balanced • <4% very tight • >13% very aggressive",
            tip: "Opponents with tiny 3-Bet % usually only hold premium pairs or Ace-King when they re-raise."
        ),
        StatGlossaryEntry(
            key: "fold_to_3bet",
            badge: "FOLD 3B",
            fullName: "Fold to 3-Bet",
            category: .preflop,
            summary: "How often you fold when someone re-raises your opening raise before the flop.",
            typicalRange: "45–60% balanced • >65% folds too often • <35% continues very wide",
            tip: "If an opponent folds to 3-bets over 65%, re-raising them lighter can win lots of pots preflop."
        ),
        StatGlossaryEntry(
            key: "fourbet",
            badge: "4-BET",
            fullName: "4-Bet Frequency",
            category: .preflop,
            summary: "How often you re-raise a 3-bet before the flop.",
            typicalRange: "1.5–4% balanced • usually very strong hands plus select bluffs",
            tip: "Against players with near-0% 4-Bet, a 4-bet usually signals Aces or Kings."
        ),
        StatGlossaryEntry(
            key: "limp",
            badge: "LIMP",
            fullName: "Limp Frequency",
            category: .preflop,
            summary: "How often you just call the Big Blind preflop instead of raising when nobody has raised ahead of you.",
            typicalRange: "<8% for aggressive styles • >20% passive/loose",
            tip: "Raising strong hands instead of limping thins the field and builds pots while you hold the advantage."
        ),
        StatGlossaryEntry(
            key: "limp_fold",
            badge: "LIMP-FOLD",
            fullName: "Limp-Fold Frequency",
            category: .preflop,
            summary: "How often you limp in and then fold right away when someone behind you raises.",
            typicalRange: "Lower is stronger; high limp-fold leaks blinds over time",
            tip: "Frequent limpers who fold to raises are easy targets to isolate with a raise in position."
        ),
        StatGlossaryEntry(
            key: "ats",
            badge: "ATS",
            fullName: "Attempt to Steal",
            category: .preflop,
            summary: "How often you raise first-in from Cutoff, Button, or Small Blind trying to win the blinds.",
            typicalRange: "30–45% balanced • <22% too tight late",
            tip: "Late position is the most profitable area of the table — stealing blinds steadily adds up."
        ),
        StatGlossaryEntry(
            key: "fold_bb_steal",
            badge: "FOLD BB",
            fullName: "Fold Big Blind vs Steal",
            category: .preflop,
            summary: "How often you fold your Big Blind when a late-position player raises trying to steal.",
            typicalRange: "45–60% balanced • >65% giving up blinds too easily",
            tip: "Because you already posted the Big Blind, you get a discounted price to defend playable hands."
        ),
        StatGlossaryEntry(
            key: "squeeze",
            badge: "SQUEEZE",
            fullName: "Squeeze Frequency",
            category: .preflop,
            summary: "Re-raising preflop after one player raises and at least one other player calls in between.",
            typicalRange: "4–9% balanced",
            tip: "Callers in between often have capped hands, making squeezes effective when you act behind them."
        ),
        StatGlossaryEntry(
            key: "straddle",
            badge: "STRADDLE",
            fullName: "Straddle Frequency",
            category: .preflop,
            summary: "How often you post an optional extra blind before seeing your cards when table rules allow it.",
            typicalRange: "Optional style stat — varies heavily by home-game table",
            tip: "Straddling increases effective pot sizes and plays more like a deeper, looser game."
        ),

        // Postflop & Sizing
        StatGlossaryEntry(
            key: "postflop_frequencies",
            badge: "POSTFLOP",
            fullName: "Postflop Tendencies",
            category: .postflop,
            summary: "Shows how often you bet, check-raise, continue firing on the turn, or fold across the flop, turn, and river.",
            typicalRange: "Needs more hands than preflop stats to settle down",
            tip: "Pair C-Bet % with Fold to C-Bet % to understand whether players apply pressure or fold easily."
        ),
        StatGlossaryEntry(
            key: "saw_flop",
            badge: "SAW FLOP",
            fullName: "Saw Flop Percentage",
            category: .postflop,
            summary: "Percentage of all dealt hands where you stayed in to see the first three community cards.",
            typicalRange: "18–28% tight-balanced • >35% very loose",
            tip: "Usually sits slightly below VPIP because some hands end preflop via raises and folds."
        ),
        StatGlossaryEntry(
            key: "cbet_flop",
            badge: "C-BET",
            fullName: "Flop Continuation Bet",
            category: .postflop,
            summary: "When you were the last preflop raiser, how often you bet the flop.",
            typicalRange: "55–72% balanced • >80% very high frequency",
            tip: "Opponents with very high C-Bet % often bet even when they completely missed the flop."
        ),
        StatGlossaryEntry(
            key: "fold_cbet_flop",
            badge: "FOLD CB",
            fullName: "Fold to Flop C-Bet",
            category: .postflop,
            summary: "How often you fold when facing a continuation bet on the flop.",
            typicalRange: "40–55% balanced • >60% over-folding • <30% sticky",
            tip: "If someone folds over 60% on the flop, small continuation bets perform well against them."
        ),
        StatGlossaryEntry(
            key: "xr_flop",
            badge: "X/R FLOP",
            fullName: "Flop Check-Raise",
            category: .postflop,
            summary: "How often you check the flop and then raise after an opponent bets.",
            typicalRange: "6–12% balanced • <4% almost always strong value",
            tip: "A check-raise puts big pressure on continuation bettors and builds pots quickly."
        ),
        StatGlossaryEntry(
            key: "turn_barrel",
            badge: "TURN BET",
            fullName: "Turn Barrel Frequency",
            category: .postflop,
            summary: "After betting the flop, how often you fire a second bet on the turn.",
            typicalRange: "45–60% balanced",
            tip: "Players with low turn barrel % often give up on the turn when they don't improve."
        ),
        StatGlossaryEntry(
            key: "fold_turn",
            badge: "FOLD TURN",
            fullName: "Fold to Turn Barrel",
            category: .postflop,
            summary: "How often you fold when facing a second consecutive bet on the turn.",
            typicalRange: "40–55% balanced • >60% honest/tight on the turn",
            tip: "Watch whether someone calls the flop loosely but drops most hands on the turn."
        ),
        StatGlossaryEntry(
            key: "river_bet",
            badge: "RIVER BET",
            fullName: "River Bet Frequency",
            category: .postflop,
            summary: "How often you bet when you reach the final community card (river), either for value or as a bluff.",
            typicalRange: "25–40% balanced",
            tip: "Very low river bet % usually indicates value-heavy bets; very high suggests more bluffs."
        ),
        StatGlossaryEntry(
            key: "fold_river",
            badge: "FOLD RIV",
            fullName: "Fold to River Bet",
            category: .postflop,
            summary: "How often you fold when facing a bet on the river.",
            typicalRange: "45–60% balanced",
            tip: "River bets represent the largest pots — stay disciplined against tight value bettors."
        ),
        StatGlossaryEntry(
            key: "donk_flop",
            badge: "DONK",
            fullName: "Flop Donk Bet",
            category: .postflop,
            summary: "Leading out with a flop bet into the player who raised preflop instead of checking to them first.",
            typicalRange: "<10% typical in most games",
            tip: "Frequent small donk bets often show medium-strength pairs or draws testing the waters."
        ),
        StatGlossaryEntry(
            key: "river_bluff",
            badge: "RIV BLUFF",
            fullName: "River Bluff Frequency",
            category: .postflop,
            summary: "How often revealed river bets turned out to be missed draws or weak hands attempting to force a fold.",
            typicalRange: "Measured only from hands that reach showdown",
            tip: "Use this alongside sample size — a few revealed bluffs quickly spike this percentage early on."
        ),
        StatGlossaryEntry(
            key: "rit_accept",
            badge: "RIT",
            fullName: "Run It Twice Accept",
            category: .postflop,
            summary: "How often you agree to deal the remaining community cards twice when all-in to split variance.",
            typicalRange: "Pure preference — zero edge difference over the long run",
            tip: "Accepting RIT smooths out big all-in swings without changing expected average results."
        ),
        StatGlossaryEntry(
            key: "bet_sizing",
            badge: "SIZING",
            fullName: "Postflop Bet Sizing",
            category: .postflop,
            summary: "Groups your postflop bets by size relative to the pot: Small (≤40%), Medium (41–75%), Large (76–100%), and Overbet (>100%).",
            typicalRange: "Healthy strategies mix small dry-board bets with larger value/draw-protection bets",
            tip: "If nearly every bet is the exact same size, observant opponents can read your plan faster."
        ),

        // Positions, Stacks, Leaks & H2H
        StatGlossaryEntry(
            key: "positions",
            badge: "POS",
            fullName: "Positional Breakdown",
            category: .tablesAndPositions,
            summary: "Compares your stats by seat around the table: EP (Early / acts first), MP (Middle), CO (Cutoff), BTN (Button — acts last postflop), SB (Small Blind), BB (Big Blind).",
            typicalRange: "Most players win the most from BTN & CO and lose slightly from SB & BB (forced blinds)",
            tip: "Acting last gives you extra information on every street — play tighter early and wider on the Button."
        ),
        StatGlossaryEntry(
            key: "stack_depth",
            badge: "DEPTH",
            fullName: "Stack-Depth Splits",
            category: .tablesAndPositions,
            summary: "Groups hands by how many big blinds deep your stack was, from short stacks (<15 BB) up to deep stacks (100+ BB).",
            typicalRange: "<15 BB favors push/fold play • 100+ BB rewards deeper postflop skill",
            tip: "Compare your win rate across stack sizes to spot whether short-stack or deep-stack games suit you best."
        ),
        StatGlossaryEntry(
            key: "top_leaks",
            badge: "LEAKS",
            fullName: "Top Leaks Finder",
            category: .tablesAndPositions,
            summary: "Automatically flags stat patterns that drift far from balanced ranges, with an estimated Play Chips BB/100 impact.",
            typicalRange: "Appears once you pass the minimum hand threshold with Pro enabled",
            tip: "Focus on one leak at a time — fixing your biggest preflop or flop habit beats chasing every tiny stat."
        ),
        StatGlossaryEntry(
            key: "h2h",
            badge: "VS YOU",
            fullName: "Head-to-Head vs You",
            category: .tablesAndPositions,
            summary: "Your direct Play Chips track record in hands played together against this specific opponent in the club.",
            typicalRange: "Early H2H samples swing heavily after 1–2 big pots",
            tip: "Look at tendencies (like 3-Bet vs You) rather than raw chips won over just a handful of encounters."
        ),
        StatGlossaryEntry(
            key: "h2h_net_chips",
            badge: "NET CHIPS",
            fullName: "Net Play Chips vs Opponent",
            category: .tablesAndPositions,
            summary: "Total virtual Play Chips you have won or lost across pots played with this opponent. No Cash Value.",
            typicalRange: "Positive means you're ahead in shared pots so far",
            tip: "Use BB/100 alongside Net Chips to see the result normalized for the blinds you played."
        ),
        StatGlossaryEntry(
            key: "h2h_3bet",
            badge: "3B VS",
            fullName: "3-Bet vs Opponent",
            category: .tablesAndPositions,
            summary: "How often you re-raise this specific player's preflop opening raises.",
            typicalRange: "6–14% depending on how wide they open",
            tip: "If you frequently re-raise them, expect them to adjust by calling lighter or 4-betting more."
        ),
        StatGlossaryEntry(
            key: "h2h_cbet_win",
            badge: "CB WIN",
            fullName: "C-Bet Win Rate vs Opponent",
            category: .tablesAndPositions,
            summary: "How often you win the pot after making a flop continuation bet against this player.",
            typicalRange: "50–70% typical",
            tip: "A high number usually shows this player folds readily to flop pressure."
        ),

        // Tournaments
        StatGlossaryEntry(
            key: "tournament_career",
            badge: "MTT",
            fullName: "Tournament Career (Play Chips)",
            category: .tournaments,
            summary: "Tracks your club tournament finishes, Play Chips prizes, knockouts, and entries. All prizes are virtual Play Chips with No Cash Value.",
            typicalRange: "Tournaments are naturally high-variance — steady finishes take dozens of events",
            tip: "Check ITM% and Avg Finish together to measure consistency across fields."
        ),
        StatGlossaryEntry(
            key: "itm",
            badge: "ITM%",
            fullName: "In the Prizes (ITM%)",
            category: .tournaments,
            summary: "Percentage of tournaments where you finished high enough to earn Play Chips prizes.",
            typicalRange: "15–25% is solid in typical multi-table tournaments",
            tip: "Higher ITM% shows solid survival and bubble play; pair it with Wins to gauge deep-run upside."
        ),
        StatGlossaryEntry(
            key: "wins",
            badge: "WINS",
            fullName: "Tournament Wins",
            category: .tournaments,
            summary: "Total number of 1st-place finishes across completed club tournaments.",
            typicalRange: "Depends on field size — even strong players win a modest share of events",
            tip: "Every final table appearance is a great sign of strong tournament execution."
        ),
        StatGlossaryEntry(
            key: "avg_rank",
            badge: "AVG FIN",
            fullName: "Average Finish",
            category: .tournaments,
            summary: "Your average final placement across completed tournaments (lower numbers are better).",
            typicalRange: "Better than half the average field size is a strong baseline",
            tip: "Remember that larger tournament fields naturally raise your average finish number."
        ),
        StatGlossaryEntry(
            key: "chip_prizes",
            badge: "PRIZES",
            fullName: "Play Chips Prizes",
            category: .tournaments,
            summary: "Cumulative virtual Play Chips prizes earned from tournament finishes. No Cash Value.",
            typicalRange: "Reflects total club tournament results over time",
            tip: "Use this purely as a bragging-rights scorecard alongside ITM% and Wins."
        ),
        StatGlossaryEntry(
            key: "kos",
            badge: "KOs",
            fullName: "Knockouts",
            category: .tournaments,
            summary: "Total number of opponents you eliminated from tournaments.",
            typicalRange: "Tracks bounty-hunting and late-stage pressure",
            tip: "In bounty tournaments, spotting shorter stacks creates extra knockout opportunities."
        ),
        StatGlossaryEntry(
            key: "bounties",
            badge: "BOUNTY",
            fullName: "Bounty Chips Won",
            category: .tournaments,
            summary: "Extra virtual Play Chips awarded specifically for knocking out opponents in bounty tournaments. No Cash Value.",
            typicalRange: "Applies to Knockout / Bounty tournament formats",
            tip: "Only knockout tournaments add to this total — standard freezeouts focus on main prizes."
        ),
        StatGlossaryEntry(
            key: "entries",
            badge: "ENTRIES",
            fullName: "Total Entries",
            category: .tournaments,
            summary: "Total tournament bullets played, including initial entries and any re-entries.",
            typicalRange: "Equal to Played when every tournament is a single entry",
            tip: "Comparing Played vs Entries shows how often you re-entered tournaments."
        ),
        StatGlossaryEntry(
            key: "rebuys_addons",
            badge: "REBUY",
            fullName: "Rebuys & Add-Ons",
            category: .tournaments,
            summary: "Counts optional Play Chips rebuys and break add-ons used across club tournaments. No Cash Value.",
            typicalRange: "Only available in tournament formats configured with rebuys or add-ons",
            tip: "Use this to track how frequently you take extra chip options during early levels."
        ),
    ]

    private static let entryMap: [String: StatGlossaryEntry] = Dictionary(
        uniqueKeysWithValues: entries.map { ($0.key, $0) }
    )

    public static func byKey(_ key: String) -> StatGlossaryEntry? {
        entryMap[key]
    }

    public static func entries(for category: StatGlossaryCategory) -> [StatGlossaryEntry] {
        entries.filter { $0.category == category }
    }

    public static func interpretValue(key: String, numericValue: Double?, handsDealt: Int64? = nil) -> String? {
        guard let v = numericValue else { return nil }
        switch key {
        case "bb_per_100":
            if let handsDealt, handsDealt >= 1 && handsDealt <= 99 {
                return "Early sample (\(handsDealt) hands) — big swings happen after just a few pots. Wait for 100–500+ hands for a steadier read."
            } else if v >= 10.0 {
                return "Very strong positive virtual chip win rate over this sample."
            } else if v > 0.0 {
                return "Positive win rate — you're winning Play Chips over this stretch."
            } else if v > -5.0 {
                return "Roughly break-even over this sample."
            } else {
                return "Down over this stretch — check Top Leaks and Positional Splits to spot patterns."
            }
        case "vpip":
            if v < 18.0 { return "Tight / selective — you wait for strong starting hands." }
            if v <= 32.0 { return "Balanced — right in the typical active range." }
            return "Loose / very active — you enter a lot of pots preflop."
        case "pfr":
            if v < 12.0 { return "Passive preflop — you rarely open-raise." }
            if v <= 25.0 { return "Balanced preflop raising frequency." }
            return "Very aggressive preflop — raising a wide range."
        case "af":
            if v < 1.5 { return "Passive postflop — more calling than betting/raising." }
            if v <= 3.5 { return "Balanced postflop aggression." }
            return "Highly aggressive — frequent betting and raising."
        case "afq":
            if v < 35.0 { return "Passive postflop — checking, calling, or folding most turns." }
            if v <= 55.0 { return "Balanced postflop aggression frequency." }
            return "Very aggressive — betting or raising on most postflop turns."
        case "wtsd":
            if v < 22.0 { return "Low — you fold often before showdown or win pots early." }
            if v <= 34.0 { return "Balanced showdown frequency." }
            return "High — you call down to showdown very often."
        case "wsd":
            if v < 45.0 { return "Below typical — you may be calling down too light." }
            if v <= 58.0 { return "Healthy showdown win rate." }
            return "Very strong at showdown."
        case "wwsf":
            if v < 40.0 { return "Passive postflop — giving up many flops without a fight." }
            if v <= 52.0 { return "Balanced postflop contest rate." }
            return "High pressure — fighting aggressively for pots after the flop."
        case "threebet":
            if v < 4.5 { return "Tight — mostly re-raising premium hands." }
            if v <= 11.5 { return "Balanced 3-betting range." }
            return "Aggressive — applying heavy preflop re-raise pressure."
        case "cbet_flop":
            if v < 45.0 { return "Selective — checking back flops fairly often." }
            if v <= 72.0 { return "Balanced flop continuation betting." }
            return "Very frequent — betting almost every flop after raising preflop."
        default:
            return nil
        }
    }

    public static func smallSampleHint(handsDealt: Int64, bbPer100: Double?) -> String? {
        guard handsDealt > 0 && handsDealt < 100 else { return nil }
        if let bbPer100, abs(bbPer100) >= 50.0 {
            let formattedBb = bbPer100 >= 0.0
                ? String(format: "+%.0f", bbPer100)
                : String(format: "%.0f", bbPer100)
            return "Early sample (\(handsDealt) hands): Big BB/100 swings like \(formattedBb) are normal after a couple of large pots. Over 1,000+ hands, +5 to +15 BB/100 is already strong."
        }
        return "Early sample (\(handsDealt) hands): Early stats swing quickly and settle down after 100+ hands. Tap any stat to see a plain-English guide."
    }
}

extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}

private let timeZoneCountryGroups: [(country: String, ids: [String])] = [
    ("India", ["Asia/Kolkata", "Asia/Calcutta"]),
    ("United States USA America US", ["America/New_York", "America/Chicago", "America/Denver", "America/Los_Angeles", "America/Phoenix", "America/Anchorage", "America/Honolulu", "America/Detroit", "America/Boise", "America/Indiana/Indianapolis"]),
    ("Canada", ["America/Toronto", "America/Vancouver", "America/Edmonton", "America/Winnipeg", "America/Halifax", "America/St_Johns", "America/Regina"]),
    ("Mexico", ["America/Mexico_City", "America/Cancun", "America/Monterrey", "America/Tijuana"]),
    ("Brazil", ["America/Sao_Paulo", "America/Manaus", "America/Fortaleza"]),
    ("Argentina", ["America/Argentina/Buenos_Aires", "America/Buenos_Aires"]),
    ("United Kingdom UK Britain England", ["Europe/London"]),
    ("Ireland", ["Europe/Dublin"]),
    ("France", ["Europe/Paris"]),
    ("Germany", ["Europe/Berlin"]),
    ("Spain", ["Europe/Madrid"]),
    ("Italy", ["Europe/Rome"]),
    ("Netherlands Holland", ["Europe/Amsterdam"]),
    ("Switzerland", ["Europe/Zurich"]),
    ("Portugal", ["Europe/Lisbon"]),
    ("Sweden", ["Europe/Stockholm"]),
    ("Norway", ["Europe/Oslo"]),
    ("Denmark", ["Europe/Copenhagen"]),
    ("Poland", ["Europe/Warsaw"]),
    ("Greece", ["Europe/Athens"]),
    ("Turkey", ["Europe/Istanbul"]),
    ("Russia", ["Europe/Moscow"]),
    ("United Arab Emirates UAE Emirates", ["Asia/Dubai"]),
    ("Saudi Arabia", ["Asia/Riyadh"]),
    ("Israel", ["Asia/Jerusalem"]),
    ("Pakistan", ["Asia/Karachi"]),
    ("Bangladesh", ["Asia/Dhaka"]),
    ("Sri Lanka", ["Asia/Colombo"]),
    ("Nepal", ["Asia/Kathmandu"]),
    ("Thailand", ["Asia/Bangkok"]),
    ("Vietnam", ["Asia/Ho_Chi_Minh", "Asia/Saigon"]),
    ("Indonesia", ["Asia/Jakarta"]),
    ("Malaysia", ["Asia/Kuala_Lumpur"]),
    ("Singapore", ["Asia/Singapore"]),
    ("Philippines", ["Asia/Manila"]),
    ("Hong Kong", ["Asia/Hong_Kong"]),
    ("China", ["Asia/Shanghai"]),
    ("Taiwan", ["Asia/Taipei"]),
    ("Japan", ["Asia/Tokyo"]),
    ("South Korea Korea", ["Asia/Seoul"]),
    ("Australia", ["Australia/Sydney", "Australia/Melbourne", "Australia/Brisbane", "Australia/Perth", "Australia/Adelaide"]),
    ("New Zealand", ["Pacific/Auckland"]),
    ("South Africa", ["Africa/Johannesburg"]),
    ("Nigeria", ["Africa/Lagos"]),
    ("Kenya", ["Africa/Nairobi"]),
    ("Egypt", ["Africa/Cairo"]),
]

private let timeZoneCountryKeywordsById: [String: String] = {
    var out: [String: String] = [:]
    for group in timeZoneCountryGroups {
        for id in group.ids { out[id] = group.country.lowercased() }
    }
    return out
}()

/// Lowercased country/alias keywords for `tzId` so searches like "India" or "UK" find the zone.
public func timeZoneSearchKeywords(_ tzId: String) -> String {
    timeZoneCountryKeywordsById[tzId] ?? ""
}

// MARK: - Smart Timezone Engine & Calendar (.ics) Helper

public struct PokerTimeZoneOption: Sendable, Equatable, Identifiable {
    public var id: String
    public var cityLabel: String
    public var regionHint: String

    public init(id: String, cityLabel: String, regionHint: String) {
        self.id = id
        self.cityLabel = cityLabel
        self.regionHint = regionHint
    }
}

public let curatedPokerTimeZones: [PokerTimeZoneOption] = [
    PokerTimeZoneOption(id: "America/Los_Angeles", cityLabel: "Los Angeles", regionHint: "US Pacific"),
    PokerTimeZoneOption(id: "America/Denver", cityLabel: "Denver", regionHint: "US Mountain"),
    PokerTimeZoneOption(id: "America/Chicago", cityLabel: "Chicago", regionHint: "US Central"),
    PokerTimeZoneOption(id: "America/New_York", cityLabel: "New York", regionHint: "US Eastern"),
    PokerTimeZoneOption(id: "America/Toronto", cityLabel: "Toronto", regionHint: "Canada Eastern"),
    PokerTimeZoneOption(id: "America/Sao_Paulo", cityLabel: "São Paulo", regionHint: "Brazil"),
    PokerTimeZoneOption(id: "Europe/London", cityLabel: "London", regionHint: "UK"),
    PokerTimeZoneOption(id: "Europe/Berlin", cityLabel: "Berlin", regionHint: "Central Europe"),
    PokerTimeZoneOption(id: "Asia/Dubai", cityLabel: "Dubai", regionHint: "Gulf"),
    PokerTimeZoneOption(id: "Asia/Kolkata", cityLabel: "Mumbai / Delhi", regionHint: "India"),
    PokerTimeZoneOption(id: "Asia/Singapore", cityLabel: "Singapore", regionHint: "SEA"),
    PokerTimeZoneOption(id: "Asia/Tokyo", cityLabel: "Tokyo", regionHint: "Japan"),
    PokerTimeZoneOption(id: "Australia/Sydney", cityLabel: "Sydney", regionHint: "Australia"),
    PokerTimeZoneOption(id: "UTC", cityLabel: "UTC", regionHint: "Coordinated Universal Time"),
]

public struct SmartEventTime: Sendable, Equatable {
    public var primaryLocalLabel: String
    public var countdownLabel: String?
    public var hostZoneNote: String?
    public var shareLabel: String
    public var eventTzShort: String
    public var isCrossTimezone: Bool

    public init(
        primaryLocalLabel: String,
        countdownLabel: String?,
        hostZoneNote: String?,
        shareLabel: String,
        eventTzShort: String,
        isCrossTimezone: Bool
    ) {
        self.primaryLocalLabel = primaryLocalLabel
        self.countdownLabel = countdownLabel
        self.hostZoneNote = hostZoneNote
        self.shareLabel = shareLabel
        self.eventTzShort = eventTzShort
        self.isCrossTimezone = isCrossTimezone
    }
}

public func resolveSafeTimeZone(_ identifier: String?) -> TimeZone {
    let trimmed = identifier?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    if !trimmed.isEmpty, let tz = TimeZone(identifier: trimmed) {
        return tz
    }
    return TimeZone(identifier: "UTC")!
}

public func formatUtcOffset(_ tz: TimeZone, at date: Date) -> String {
    let totalSecs = tz.secondsFromGMT(for: date)
    if totalSecs == 0 { return "UTC" }
    let sign = totalSecs >= 0 ? "+" : "-"
    let absMins = abs(totalSecs) / 60
    let hours = absMins / 60
    let mins = absMins % 60
    return mins == 0 ? "UTC\(sign)\(hours)" : String(format: "UTC%@%d:%02d", sign, hours, mins)
}

public func formatShortTzAbbrev(_ tz: TimeZone, at date: Date, locale: Locale = Locale(identifier: "en_US_POSIX")) -> String {
    if let abbrev = tz.abbreviation(for: date), !abbrev.isEmpty, abbrev.count <= 5, !abbrev.hasPrefix("GMT+") && !abbrev.hasPrefix("GMT-") {
        return abbrev
    }
    let fmt = DateFormatter()
    fmt.locale = locale
    fmt.timeZone = tz
    fmt.dateFormat = "zzz"
    let raw = fmt.string(from: date).trimmingCharacters(in: .whitespacesAndNewlines)
    if !raw.isEmpty && raw.count <= 5 && !raw.hasPrefix("GMT+") && !raw.hasPrefix("GMT-") {
        return raw
    }
    return formatUtcOffset(tz, at: date)
}

public func friendlyTimeZoneCityLabel(_ tzId: String) -> String {
    if let opt = curatedPokerTimeZones.first(where: { $0.id.caseInsensitiveCompare(tzId) == .orderedSame }) {
        return opt.cityLabel
    }
    let last = tzId.split(separator: "/").last.map { $0.replacingOccurrences(of: "_", with: " ") } ?? tzId
    return last.isEmpty ? tzId : last
}

private func smartDayPrefix(date: Date, now: Date, tz: TimeZone, locale: Locale) -> String {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = tz
    if cal.isDate(date, inSameDayAs: now) { return "Today" }
    if let tomorrow = cal.date(byAdding: .day, value: 1, to: now), cal.isDate(date, inSameDayAs: tomorrow) {
        return "Tomorrow"
    }
    let fmt = DateFormatter()
    fmt.locale = locale
    fmt.timeZone = tz
    fmt.dateFormat = "EEE, MMM d"
    return fmt.string(from: date)
}

public func formatCountdownLabel(scheduledStartMs: Int64, nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000.0)) -> String? {
    let diffMin = (scheduledStartMs - nowMs) / 60_000
    switch diffMin {
    case 0...2: return "Starting soon"
    case 3...59: return "In \(diffMin)m"
    case 60...1439:
        let h = diffMin / 60
        let m = diffMin % 60
        return m > 0 ? "In \(h)h \(m)m" : "In \(h)h"
    case 1440...2879:
        let d = diffMin / 1440
        let h = (diffMin % 1440) / 60
        return h > 0 ? "In \(d)d \(h)h" : "In \(d)d"
    case -120 ... -1:
        return "Started \(-diffMin)m ago"
    default:
        return nil
    }
}

public func formatSmartEventTime(
    scheduledStartMs: Int64,
    eventTimeZoneId: String?,
    viewerTimeZone: TimeZone = .current,
    nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000.0),
    locale: Locale = .current
) -> SmartEventTime {
    guard scheduledStartMs > 0 else {
        return SmartEventTime(
            primaryLocalLabel: "TBD",
            countdownLabel: nil,
            hostZoneNote: nil,
            shareLabel: "TBD",
            eventTzShort: "UTC",
            isCrossTimezone: false
        )
    }
    let date = Date(timeIntervalSince1970: Double(scheduledStartMs) / 1000.0)
    let now = Date(timeIntervalSince1970: Double(nowMs) / 1000.0)
    let eventTz = resolveSafeTimeZone(eventTimeZoneId)
    let viewerAbbrev = formatShortTzAbbrev(viewerTimeZone, at: date, locale: locale)
    let eventAbbrev = formatShortTzAbbrev(eventTz, at: date, locale: locale)
    let eventOffset = formatUtcOffset(eventTz, at: date)

    let viewerDay = smartDayPrefix(date: date, now: now, tz: viewerTimeZone, locale: locale)
    let clockFmt = DateFormatter()
    clockFmt.locale = locale
    clockFmt.timeZone = viewerTimeZone
    clockFmt.dateFormat = "h:mm a"
    let primary = "\(viewerDay) · \(clockFmt.string(from: date)) \(viewerAbbrev)"

    let hostDayFmt = DateFormatter()
    hostDayFmt.locale = locale
    hostDayFmt.timeZone = eventTz
    hostDayFmt.dateFormat = "EEE, MMM d"
    let hostClockFmt = DateFormatter()
    hostClockFmt.locale = locale
    hostClockFmt.timeZone = eventTz
    hostClockFmt.dateFormat = "h:mm a"
    let hostShortDayFmt = DateFormatter()
    hostShortDayFmt.locale = locale
    hostShortDayFmt.timeZone = eventTz
    hostShortDayFmt.dateFormat = "EEE"
    let shareLabel = "\(hostDayFmt.string(from: date)) · \(hostClockFmt.string(from: date)) \(eventAbbrev) (\(eventOffset))"

    let isCross = viewerTimeZone.secondsFromGMT(for: date) != eventTz.secondsFromGMT(for: date)
    let hostNote = isCross ? "Host: \(hostShortDayFmt.string(from: date)) \(hostClockFmt.string(from: date)) \(eventAbbrev)" : nil

    return SmartEventTime(
        primaryLocalLabel: primary,
        countdownLabel: formatCountdownLabel(scheduledStartMs: scheduledStartMs, nowMs: nowMs),
        hostZoneNote: hostNote,
        shareLabel: shareLabel,
        eventTzShort: eventAbbrev,
        isCrossTimezone: isCross
    )
}

public func detectDstTransitionNote(
    date: Date,
    timeZone: TimeZone,
    isWeekly: Bool = false
) -> String? {
    let before = date.addingTimeInterval(-3600)
    let after = date.addingTimeInterval(3600)
    if timeZone.secondsFromGMT(for: before) != timeZone.secondsFromGMT(for: after) {
        let direction = timeZone.secondsFromGMT(for: after) > timeZone.secondsFromGMT(for: before) ? "spring forward" : "fall back"
        return "Heads up: clocks \(direction) for DST near this time in \(friendlyTimeZoneCityLabel(timeZone.identifier))."
    }
    if isWeekly {
        let nextWeek = date.addingTimeInterval(7 * 86_400)
        if timeZone.secondsFromGMT(for: date) != timeZone.secondsFromGMT(for: nextWeek) {
            return "DST shifts next week in \(friendlyTimeZoneCityLabel(timeZone.identifier)) — weekly start stays at your chosen local wall clock."
        }
    }
    return nil
}

private func escapeIcsText(_ raw: String) -> String {
    raw.replacingOccurrences(of: "\\", with: "\\\\")
        .replacingOccurrences(of: ";", with: "\\;")
        .replacingOccurrences(of: ",", with: "\\,")
        .replacingOccurrences(of: "\r\n", with: "\\n")
        .replacingOccurrences(of: "\n", with: "\\n")
}

private func formatIcsUtcTimestamp(_ epochMs: Int64) -> String {
    let fmt = DateFormatter()
    fmt.locale = Locale(identifier: "en_US_POSIX")
    fmt.timeZone = TimeZone(identifier: "UTC")
    fmt.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
    return fmt.string(from: Date(timeIntervalSince1970: Double(epochMs) / 1000.0))
}

public func buildCalendarIcsString(
    uid: String,
    title: String,
    description: String,
    startMs: Int64,
    durationMs: Int64 = 2 * 3_600_000,
    isWeekly: Bool = false,
    inviteUrl: String? = nil,
    nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000.0)
) -> String {
    let summary = escapeIcsText(title)
    let desc = escapeIcsText(description)
    var lines = [
        "BEGIN:VCALENDAR",
        "VERSION:2.0",
        "PRODID:-//Ace Kicker//Club Poker//EN",
        "CALSCALE:GREGORIAN",
        "METHOD:PUBLISH",
        "BEGIN:VEVENT",
        "UID:\(uid)",
        "DTSTAMP:\(formatIcsUtcTimestamp(nowMs))",
        "DTSTART:\(formatIcsUtcTimestamp(startMs))",
        "DTEND:\(formatIcsUtcTimestamp(startMs + max(durationMs, 15 * 60_000)))",
    ]
    if isWeekly {
        lines.append("RRULE:FREQ=WEEKLY")
    }
    lines.append("SUMMARY:\(summary)")
    lines.append("DESCRIPTION:\(desc)")
    if let url = inviteUrl?.trimmingCharacters(in: .whitespacesAndNewlines), !url.isEmpty {
        lines.append("URL:\(url)")
    }
    lines.append("BEGIN:VALARM")
    lines.append("TRIGGER:-PT15M")
    lines.append("ACTION:DISPLAY")
    lines.append("DESCRIPTION:\(summary) starts in 15 minutes")
    lines.append("END:VALARM")
    lines.append("END:VEVENT")
    lines.append("END:VCALENDAR")
    return lines.joined(separator: "\r\n") + "\r\n"
}
