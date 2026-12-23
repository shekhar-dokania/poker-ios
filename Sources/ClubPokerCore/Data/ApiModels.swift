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

public struct AuthProvidersResponse: Sendable, Equatable {
    public var devLoginEnabled: Bool
    public var google: GoogleProviderConfig
    public var apple: AppleProviderConfig
    public var facebook: FacebookProviderConfig

    public init(
        devLoginEnabled: Bool = true,
        google: GoogleProviderConfig = GoogleProviderConfig(),
        apple: AppleProviderConfig = AppleProviderConfig(),
        facebook: FacebookProviderConfig = FacebookProviderConfig()
    ) {
        self.devLoginEnabled = devLoginEnabled
        self.google = google
        self.apple = apple
        self.facebook = facebook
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

    public init(userId: Int64, displayName: String, ageVerified: Bool, avatarId: String? = nil) {
        self.userId = userId
        self.displayName = displayName
        self.ageVerified = ageVerified
        self.avatarId = avatarId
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
        defaultClubPoolNoFlopNoDrop: Bool = true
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

    public init(
        userId: Int64,
        nickname: String,
        role: String,
        status: String,
        joinedAtSecs: Int64 = 0,
        avatarId: String? = nil
    ) {
        self.userId = userId
        self.nickname = nickname
        self.role = role
        self.status = status
        self.joinedAtSecs = joinedAtSecs
        self.avatarId = avatarId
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
    public let title: String
    public let body: String
    public var isRead: Bool
    public let createdAtSecs: Int64

    public var id: Int64 { notificationId }

    public init(
        notificationId: Int64,
        kind: String,
        clubId: Int64? = nil,
        tableId: Int64? = nil,
        title: String,
        body: String,
        isRead: Bool = false,
        createdAtSecs: Int64 = 0
    ) {
        self.notificationId = notificationId
        self.kind = kind
        self.clubId = clubId
        self.tableId = tableId
        self.title = title
        self.body = body
        self.isRead = isRead
        self.createdAtSecs = createdAtSecs
    }
}

public struct NotificationsResponse: Sendable, Equatable {
    public var unreadCount: Int
    public var notifications: [NotificationItem]

    public init(unreadCount: Int = 0, notifications: [NotificationItem] = []) {
        self.unreadCount = unreadCount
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
    tableId: Int64?
) -> NotificationDeepLinkTarget {
    switch kind {
    case "CLUB_TABLE_STARTED", "TABLE_RESUMED", "TABLE_RECOVERED", "TABLE_BUYIN_REQUEST", "TABLE_BUYIN_DECISION":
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
    case "CLUB_JOIN_DECISION", "CLUB_ROLE_CHANGED":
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
    case roe = "ROE"

    public var label: String { rawValue }

    public var displayName: String {
        switch self {
        case .nlh: return "Texas Hold'em (NLH)"
        case .plo4: return "Omaha (PLO4)"
        case .roe: return "Round of Each (ROE)"
        }
    }

    public static func fromWire(_ raw: String?) -> TableLaunchVariant {
        guard let raw else { return .nlh }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.caseInsensitiveCompare("PLO4") == .orderedSame { return .plo4 }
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
        disconnectGraceMs: Int64 = 60_000,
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
        isQuickSeat: Bool = false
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
    public var isQuickSeat: Bool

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
        isQuickSeat: Bool = false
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
        self.isQuickSeat = isQuickSeat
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
        self.rows = rows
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
        tableTerminatedAtMs: Int64? = nil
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
    }
}

public typealias HandSummaryItem = HandHistorySummary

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
        seedCeremony: SeedCeremonyProof? = nil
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

    public init(clubId: Int64, archivedPeriodId: Int64, newPeriodId: Int64) {
        self.clubId = clubId
        self.archivedPeriodId = archivedPeriodId
        self.newPeriodId = newPeriodId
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
        terminating: Bool = false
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
        rows: [CombinedLedgerPlayerRow]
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

public func formatCombinedLedgerCsv(_ data: CombinedLedgerResponse) -> String {
    func esc(_ s: String) -> String {
        if s.contains(",") || s.contains("\"") || s.contains("\n") {
            return "\"\(s.replacingOccurrences(of: "\"", with: "\"\""))\""
        }
        return s
    }
    var lines = ["Player,Tables Played,Hands Played,Buy-In,Out,Net"]
    for r in data.rows.sorted(by: { $0.netDelta > $1.netDelta }) {
        lines.append("\(esc(r.displayName)),\(r.tablesPlayed),\(r.handsPlayed),\(r.chipsIn),\(r.chipsOut),\(r.netDelta)")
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
