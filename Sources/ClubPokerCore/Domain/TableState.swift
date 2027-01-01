import Foundation
import os

public struct ChatMessageUi: Sendable, Equatable, Identifiable {
    public let id: UInt64
    public let senderSeat: Int
    public let senderName: String
    public let text: String
    public let isReaction: Bool
    public let senderUserId: Int64
    public let timestampMs: Int64
    public let handId: UInt64
    public let streetLabel: String

    public init(
        id: UInt64,
        senderSeat: Int,
        senderName: String,
        text: String,
        isReaction: Bool,
        senderUserId: Int64 = 0,
        timestampMs: Int64 = 0,
        handId: UInt64 = 0,
        streetLabel: String = ""
    ) {
        self.id = id
        self.senderSeat = senderSeat
        self.senderName = senderName
        self.text = text
        self.isReaction = isReaction
        self.senderUserId = senderUserId
        self.timestampMs = timestampMs
        self.handId = handId
        self.streetLabel = streetLabel
    }
}

public enum ChatQuickReplies {
    public static let friendlyEmojis: [String] = [
        "👍", "😂", "🔥", "😮", "😬", "👏", "🤝", "👀", "🤔", "🙏", "😅", "😎", "🤯", "😭",
    ]

    public static let waitingPhrases: [String] = [
        "Hi all!",
        "Good luck!",
        "One sec",
        "Ready!",
        "Brb",
        "Last hand",
    ]

    public static let inHandPhrases: [String] = [
        "Tough spot",
        "Good bet",
        "Take your time",
        "Thinking...",
        "Interesting",
        "You got it?",
    ]

    public static let riverPhrases: [String] = [
        "Good bet",
        "Tough spot",
        "Bluff?",
        "What a river!",
        "Good luck!",
    ]

    public static let allInPhrases: [String] = [
        "Run it twice?",
        "One time!",
        "Good luck!",
        "Hold!",
        "Sweating...",
        "Clean runout",
    ]

    public static let showdownPhrases: [String] = [
        "Nice hand!",
        "WP!",
        "Good call",
        "Good fold",
        "Unlucky",
        "What a river!",
        "Show one?",
        "That's poker",
    ]

    public static let banterPhrases: [String] = [
        "Nice hand!",
        "WP!",
        "Good luck!",
        "Unlucky",
        "Good call",
        "Good fold",
        "Tough spot",
        "Take your time",
        "One sec",
        "Brb",
        "Hi all!",
        "Last hand",
        "Run it twice?",
        "What a river!",
        "Show one?",
        "Dealer, one time!",
        "Let's gamble!",
    ]

    public static let trollingPhrases: [String] = [
        "Thanks for the chips!",
        "Nice donation!",
        "Did you misclick?",
        "Don't tap the glass",
        "Tank harder pls",
        "I had 7-2",
        "Call the clock!",
        "Folded the winner",
    ]

    public static let phrases: [String] = banterPhrases + trollingPhrases

    /// Returns friendly quick replies ordered for the current hand moment (no extra UI chrome).
    public static func contextualPhrases(
        street: Street,
        isAllInRunout: Bool,
        ritOffered: Bool,
        hasAwards: Bool
    ) -> [String] {
        let primary: [String]
        if isAllInRunout || ritOffered {
            primary = allInPhrases
        } else if hasAwards || street == .showdown {
            primary = showdownPhrases
        } else if street == .waiting {
            primary = waitingPhrases
        } else if street == .river {
            primary = riverPhrases
        } else {
            primary = inHandPhrases
        }
        var seen = Set<String>()
        var result: [String] = []
        for p in primary + banterPhrases {
            if seen.insert(p).inserted {
                result.append(p)
            }
        }
        return result
    }
}

public typealias ChatFeedItem = ChatMessageUi
public typealias SeatReactionUi = String

public enum PresetReactionCategory: String, CaseIterable, Sendable {
    case stickers = "Stickers"
    case trolling = "Trolling"
    case reactions = "Reactions"
}

public enum PresetReaction: Int, CaseIterable, Sendable, Equatable, Identifiable {
    case niceHand = 1
    case gg = 2
    case fire = 3
    case sweat = 4
    case cool = 5
    case shipIt = 6
    case shark = 7
    case fish = 8
    case bomb = 9
    case clover = 10
    case moneyBag = 11
    case sob = 12
    case mindBlown = 13
    case clap = 14
    case sick = 15
    case allIn = 16
    case clown = 17
    case hooked = 18
    case salt = 19
    case yawn = 20
    case flyingCash = 21
    case popcorn = 22
    case bluff = 23
    case foldCall = 24
    // Custom animated GIF-style poker stickers
    case stickerShipIt = 25
    case stickerHooked = 26
    case stickerBluffBusted = 27
    case stickerDonation = 28
    case stickerTankClock = 29
    case stickerDrama = 30
    case stickerRiverMagic = 31
    case stickerDinnerTime = 32
    case stickerPrinter = 33
    case stickerIceCold = 34
    case stickerOneTime = 35
    case stickerRipStack = 36

    public var id: Int { rawValue }

    public var label: String {
        switch self {
        case .niceHand: return "Nice hand!"
        case .gg: return "GG"
        case .fire: return "🔥"
        case .sweat: return "😅"
        case .cool: return "😎"
        case .shipIt: return "Ship it!"
        case .shark: return "🦈"
        case .fish: return "🐟"
        case .bomb: return "💣"
        case .clover: return "🍀"
        case .moneyBag: return "💰"
        case .sob: return "😭"
        case .mindBlown: return "🤯"
        case .clap: return "👏"
        case .sick: return "Sick!"
        case .allIn: return "All in!"
        case .clown: return "🤡"
        case .hooked: return "🎣"
        case .salt: return "🧂"
        case .yawn: return "🥱"
        case .flyingCash: return "💸"
        case .popcorn: return "🍿"
        case .bluff: return "Bluff?"
        case .foldCall: return "Fold!"
        case .stickerShipIt: return "💰🚀"
        case .stickerHooked: return "🎣🐟"
        case .stickerBluffBusted: return "🤡🎪"
        case .stickerDonation: return "💸👋"
        case .stickerTankClock: return "⏰🥱"
        case .stickerDrama: return "🍿🔥"
        case .stickerRiverMagic: return "🃏✨"
        case .stickerDinnerTime: return "🦈🍽️"
        case .stickerPrinter: return "🤑💎"
        case .stickerIceCold: return "🥶❄️"
        case .stickerOneTime: return "🙏🍀"
        case .stickerRipStack: return "💀⚰️"
        }
    }

    public var isAnimatedSticker: Bool {
        rawValue >= 25
    }

    public var stickerTitle: String? {
        switch self {
        case .stickerShipIt: return "Ship It!"
        case .stickerHooked: return "Hooked!"
        case .stickerBluffBusted: return "Bluff Busted!"
        case .stickerDonation: return "Donation!"
        case .stickerTankClock: return "Tank Clock!"
        case .stickerDrama: return "Drama!"
        case .stickerRiverMagic: return "River Magic!"
        case .stickerDinnerTime: return "Dinner Time!"
        case .stickerPrinter: return "Printer!"
        case .stickerIceCold: return "Ice Cold!"
        case .stickerOneTime: return "One Time!"
        case .stickerRipStack: return "R.I.P. Stack"
        default: return nil
        }
    }

    public var category: PresetReactionCategory {
        if rawValue >= 25 { return .stickers }
        if rawValue >= 17 { return .trolling }
        return .reactions
    }

    public static func labelFor(_ id: Int) -> String {
        PresetReaction(rawValue: id)?.label ?? "👏"
    }

    public static func fromLabel(_ text: String) -> PresetReaction? {
        allCases.first { $0.label == text }
    }
}

public struct SeatActionBadge: Sendable, Equatable {
    public let label: String
    public let kind: ActionKind
    public let seq: UInt64

    public init(label: String, kind: ActionKind, seq: UInt64) {
        self.label = label
        self.kind = kind
        self.seq = seq
    }
}

public struct LowCreditsAlert: Sendable, Equatable {
    public let remainingMinutes: Int
    public let balanceCentiCredits: Int64
    public var dismissed: Bool

    public init(
        remainingMinutes: Int,
        balanceCentiCredits: Int64,
        dismissed: Bool = false
    ) {
        self.remainingMinutes = remainingMinutes
        self.balanceCentiCredits = balanceCentiCredits
        self.dismissed = dismissed
    }
}

public enum PausedTableCardAction: Sendable, Equatable {
    case resumeFloor
    case waitingForHostResume
    case refillAndResume
    case waitingForHostRefill
}

public func resolvePausedTableCardAction(_ state: TableUiState) -> PausedTableCardAction {
    if state.pausedZeroBalance {
        return state.isFundingOwner ? .refillAndResume : .waitingForHostRefill
    }
    return state.canManageTable ? .resumeFloor : .waitingForHostResume
}

public struct TournamentBreakState: Sendable, Equatable {
    public var durationSecs: Int64
    public var remainingMs: Int64
    public var manual: Bool
    public var message: String

    public init(durationSecs: Int64, remainingMs: Int64, manual: Bool, message: String) {
        self.durationSecs = durationSecs
        self.remainingMs = remainingMs
        self.manual = manual
        self.message = message
    }
}

public struct QueuedOfflineAction: Sendable, Equatable {
    public let handId: UInt64
    public let turnToken: UInt64
    public let kind: ActionKind
    public let amount: Int64
    public let label: String

    public init(handId: UInt64, turnToken: UInt64, kind: ActionKind, amount: Int64, label: String) {
        self.handId = handId
        self.turnToken = turnToken
        self.kind = kind
        self.amount = amount
        self.label = label
    }
}

public enum QueuedActionResolution: Sendable, Equatable {
    case send
    case discard(reasonMessage: String)
}

public struct TableUiState: Sendable, Equatable {
    public var serverUrl: String
    public var tableIdOrCode: String
    public var numericTableId: Int64?
    public var roomCode: String?
    public var tableName: String
    public var ownerId: Int64?
    public var clubId: Int64?
    public var canTerminate: Bool
    public var serverCanManageFloor: Bool?
    public var serverCanManageCoHosts: Bool
    public var coHostUserIds: Set<Int64>
    public var launchedByUserId: Int64?
    public var launchedByName: String?
    public var clubManagerUserIds: Set<Int64>
    public var coHostBusyUserId: Int64?
    public var isQuickSeat: Bool
    public var isTerminating: Bool
    public var tableTerminated: Bool
    public var minBuyin: Int64
    public var maxBuyin: Int64
    public var variant: GameVariant
    public var maxSeats: Int
    public var smallBlind: Int64
    public var bigBlind: Int64
    public var ante: Int64
    public var handId: UInt64
    public var street: Street
    public var dealerSeat: Int
    public var actingSeat: Int?
    public var turnToken: UInt64
    public var turnRemainingMs: Int
    public var turnTotalMs: Int
    public var isDisconnectGrace: Bool
    public var isTimebankActive: Bool
    public var isRoe: Bool
    public var requireBuyinApproval: Bool
    public var pendingBuyinRequestCount: Int
    public var timebankChipMs: Int
    public var pendingBuyinRequests: [BuyinRequestItem]
    public var buyinRequestsLoading: Bool
    public var buyinRequestDecidingIds: Set<Int64>
    public var buyinRequestsError: String?
    public var postHandRemainingMs: Int
    public var postHandTotalMs: Int
    public var isPaused: Bool
    public var pauseReason: String?
    public var pausedZeroBalance: Bool
    public var lowCreditsAlert: LowCreditsAlert?
    public var refillSheetOpen: Bool
    public var refillCatalog: CreditCatalogResponse?
    public var refillWalletCenti: Int64?
    public var refillLoading: Bool
    public var refillSubmitting: Bool
    public var refillError: String?
    public var isDoubleBoard: Bool
    public var boardA: [PokerCard]
    public var boardB: [PokerCard]
    public var pots: [PotView]
    public var potTotalOverride: Int64?
    public var seats: [SeatView]
    public var currentBet: Int64
    public var minRaiseTo: Int64
    public var ritOffered: Bool
    public var ritRemainingMs: Int
    public var ritEligibleSeats: [Int]
    public var ritChoices: [Int: RitChoiceKind]
    public var ritDecision: RitDecisionKind
    public var ritResolvedAccepted: Bool?
    public var rabbitHuntAvailable: Bool
    public var rabbitHuntCards: [PokerCard]
    public var rabbitHuntNotDealt: Bool
    public var rabbitHuntRequestedBySeat: Int?
    public var allowUtgStraddle: Bool
    public var allowMississippiStraddle: Bool
    public var heroStraddleOptIn: Bool
    public var isAllInRunout: Bool
    public var lastAwards: [BoardPotAward]
    public var showdownRevealedSeats: Set<Int>
    public var revealedHandsBySeat: [Int: [PokerCard]]
    public var showMuckChoice: ShowMask?
    public var showMuckCustomMask: Int
    public var showMuckDecidedHandId: UInt64?
    public var lastActionBanner: String?
    public var noticeBanner: String?
    public var tableLoadError: String?
    public var tableNotFound: Bool
    public var takenOverByOtherDevice: Bool
    public var pendingActionMsgId: UInt64?
    public var queuedOfflineAction: QueuedOfflineAction?
    public var connectionState: WsConnectionState
    public var disconnectKind: WsDisconnectKind
    public var rttMs: Int
    public var networkQualityOverride: SignalQuality?
    public var lastServerSeq: UInt64
    public var heroUserId: Int64
    public var chatMessages: [ChatMessageUi]
    public var chatOpen: Bool
    public var chatMuted: Bool
    public var unreadChatCount: Int
    public var latestChatPreview: ChatMessageUi?
    public var seatReactions: [Int: SeatReactionUi]
    public var seatActionBadges: [Int: SeatActionBadge]
    public var viewerPreAction: PreActionKind
    public var viewerPreActionAmount: Int64
    public var fairnessHash: String
    public var seedCeremonyHandId: UInt64
    public var heroParticipatedInShuffle: Bool
    public var seedCeremonyContributorCount: Int
    public var serverSeedCommitHex: String
    public var heroClientCommitHex: String
    public var viewerRatholeMinBuyin: Int64
    public var viewerRatholeExpiresAtMs: Int64
    public var lastBuyInAmount: Int64?
    public var tableCreatedAtMs: Int64
    public var tournamentId: Int64?
    public var tournamentName: String?
    public var isTournamentMode: Bool
    public var tournamentHud: TournamentHudUpdatePayload?
    public var tournamentLobby: TournamentLobbyResponse?
    public var tournamentResults: TournamentResultsResponse?
    public var tournamentBreak: TournamentBreakState?
    public var tournamentAnnouncement: TournamentAnnouncementPayload?
    public var tournamentElimination: TournamentEliminatedPayload?
    public var tournamentFinished: TournamentFinishedPayload?
    public var showTournamentEndSheet: Bool
    public var tournamentActionBusy: Bool
    public var tableHud: TableHudResponse?

    public init(
        serverUrl: String = "",
        tableIdOrCode: String = "",
        numericTableId: Int64? = nil,
        roomCode: String? = nil,
        tableName: String = "Private Table",
        ownerId: Int64? = nil,
        clubId: Int64? = nil,
        canTerminate: Bool = false,
        serverCanManageFloor: Bool? = nil,
        serverCanManageCoHosts: Bool = false,
        coHostUserIds: Set<Int64> = [],
        launchedByUserId: Int64? = nil,
        launchedByName: String? = nil,
        clubManagerUserIds: Set<Int64> = [],
        coHostBusyUserId: Int64? = nil,
        isQuickSeat: Bool = false,
        isTerminating: Bool = false,
        tableTerminated: Bool = false,
        minBuyin: Int64 = 400,
        maxBuyin: Int64 = 2000,
        variant: GameVariant = .nlh,
        maxSeats: Int = 6,
        smallBlind: Int64 = 10,
        bigBlind: Int64 = 20,
        ante: Int64 = 0,
        handId: UInt64 = 0,
        street: Street = .waiting,
        dealerSeat: Int = 0,
        actingSeat: Int? = nil,
        turnToken: UInt64 = 0,
        turnRemainingMs: Int = 0,
        turnTotalMs: Int = 20_000,
        isDisconnectGrace: Bool = false,
        isTimebankActive: Bool = false,
        isRoe: Bool = false,
        requireBuyinApproval: Bool = false,
        pendingBuyinRequestCount: Int = 0,
        timebankChipMs: Int = 0,
        pendingBuyinRequests: [BuyinRequestItem] = [],
        buyinRequestsLoading: Bool = false,
        buyinRequestDecidingIds: Set<Int64> = [],
        buyinRequestsError: String? = nil,
        postHandRemainingMs: Int = 0,
        postHandTotalMs: Int = 0,
        isPaused: Bool = false,
        pauseReason: String? = nil,
        pausedZeroBalance: Bool = false,
        lowCreditsAlert: LowCreditsAlert? = nil,
        refillSheetOpen: Bool = false,
        refillCatalog: CreditCatalogResponse? = nil,
        refillWalletCenti: Int64? = nil,
        refillLoading: Bool = false,
        refillSubmitting: Bool = false,
        refillError: String? = nil,
        isDoubleBoard: Bool = false,
        boardA: [PokerCard] = [],
        boardB: [PokerCard] = [],
        pots: [PotView] = [],
        potTotalOverride: Int64? = nil,
        seats: [SeatView] = [],
        currentBet: Int64 = 0,
        minRaiseTo: Int64 = 0,
        ritOffered: Bool = false,
        ritRemainingMs: Int = 0,
        ritEligibleSeats: [Int] = [],
        ritChoices: [Int: RitChoiceKind] = [:],
        ritDecision: RitDecisionKind = .none,
        ritResolvedAccepted: Bool? = nil,
        rabbitHuntAvailable: Bool = false,
        rabbitHuntCards: [PokerCard] = [],
        rabbitHuntNotDealt: Bool = false,
        rabbitHuntRequestedBySeat: Int? = nil,
        allowUtgStraddle: Bool = false,
        allowMississippiStraddle: Bool = false,
        heroStraddleOptIn: Bool = false,
        isAllInRunout: Bool = false,
        lastAwards: [BoardPotAward] = [],
        showdownRevealedSeats: Set<Int> = [],
        revealedHandsBySeat: [Int: [PokerCard]] = [:],
        showMuckChoice: ShowMask? = nil,
        showMuckCustomMask: Int = 0,
        showMuckDecidedHandId: UInt64? = nil,
        lastActionBanner: String? = nil,
        noticeBanner: String? = nil,
        tableLoadError: String? = nil,
        tableNotFound: Bool = false,
        takenOverByOtherDevice: Bool = false,
        pendingActionMsgId: UInt64? = nil,
        queuedOfflineAction: QueuedOfflineAction? = nil,
        connectionState: WsConnectionState = .disconnected,
        disconnectKind: WsDisconnectKind = .none,
        rttMs: Int = 0,
        networkQualityOverride: SignalQuality? = nil,
        lastServerSeq: UInt64 = 0,
        heroUserId: Int64 = 0,
        chatMessages: [ChatMessageUi] = [],
        chatOpen: Bool = false,
        chatMuted: Bool = false,
        unreadChatCount: Int = 0,
        latestChatPreview: ChatMessageUi? = nil,
        seatReactions: [Int: SeatReactionUi] = [:],
        seatActionBadges: [Int: SeatActionBadge] = [:],
        viewerPreAction: PreActionKind = .none,
        viewerPreActionAmount: Int64 = 0,
        fairnessHash: String = "",
        seedCeremonyHandId: UInt64 = 0,
        heroParticipatedInShuffle: Bool = false,
        seedCeremonyContributorCount: Int = 0,
        serverSeedCommitHex: String = "",
        heroClientCommitHex: String = "",
        viewerRatholeMinBuyin: Int64 = 0,
        viewerRatholeExpiresAtMs: Int64 = 0,
        lastBuyInAmount: Int64? = nil,
        tableCreatedAtMs: Int64 = 0,
        tournamentId: Int64? = nil,
        tournamentName: String? = nil,
        isTournamentMode: Bool = false,
        tournamentHud: TournamentHudUpdatePayload? = nil,
        tournamentLobby: TournamentLobbyResponse? = nil,
        tournamentResults: TournamentResultsResponse? = nil,
        tournamentBreak: TournamentBreakState? = nil,
        tournamentAnnouncement: TournamentAnnouncementPayload? = nil,
        tournamentElimination: TournamentEliminatedPayload? = nil,
        tournamentFinished: TournamentFinishedPayload? = nil,
        showTournamentEndSheet: Bool = false,
        tournamentActionBusy: Bool = false,
        tableHud: TableHudResponse? = nil
    ) {
        self.serverUrl = serverUrl
        self.tableIdOrCode = tableIdOrCode
        self.numericTableId = numericTableId
        self.roomCode = roomCode
        self.tableName = tableName
        self.ownerId = ownerId
        self.clubId = clubId
        self.canTerminate = canTerminate
        self.serverCanManageFloor = serverCanManageFloor
        self.serverCanManageCoHosts = serverCanManageCoHosts
        self.coHostUserIds = coHostUserIds
        self.launchedByUserId = launchedByUserId
        self.launchedByName = launchedByName
        self.clubManagerUserIds = clubManagerUserIds
        self.coHostBusyUserId = coHostBusyUserId
        self.isQuickSeat = isQuickSeat
        self.isTerminating = isTerminating
        self.tableTerminated = tableTerminated
        self.minBuyin = minBuyin
        self.maxBuyin = maxBuyin
        self.variant = variant
        self.maxSeats = maxSeats
        self.smallBlind = smallBlind
        self.bigBlind = bigBlind
        self.ante = ante
        self.handId = handId
        self.street = street
        self.dealerSeat = dealerSeat
        self.actingSeat = actingSeat
        self.turnToken = turnToken
        self.turnRemainingMs = turnRemainingMs
        self.turnTotalMs = turnTotalMs
        self.isDisconnectGrace = isDisconnectGrace
        self.isTimebankActive = isTimebankActive
        self.isRoe = isRoe
        self.requireBuyinApproval = requireBuyinApproval
        self.pendingBuyinRequestCount = pendingBuyinRequestCount
        self.timebankChipMs = timebankChipMs
        self.pendingBuyinRequests = pendingBuyinRequests
        self.buyinRequestsLoading = buyinRequestsLoading
        self.buyinRequestDecidingIds = buyinRequestDecidingIds
        self.buyinRequestsError = buyinRequestsError
        self.postHandRemainingMs = postHandRemainingMs
        self.postHandTotalMs = postHandTotalMs
        self.isPaused = isPaused
        self.pauseReason = pauseReason
        self.pausedZeroBalance = pausedZeroBalance
        self.lowCreditsAlert = lowCreditsAlert
        self.refillSheetOpen = refillSheetOpen
        self.refillCatalog = refillCatalog
        self.refillWalletCenti = refillWalletCenti
        self.refillLoading = refillLoading
        self.refillSubmitting = refillSubmitting
        self.refillError = refillError
        self.isDoubleBoard = isDoubleBoard
        self.boardA = boardA
        self.boardB = boardB
        self.pots = pots
        self.potTotalOverride = potTotalOverride
        self.seats = seats
        self.currentBet = currentBet
        self.minRaiseTo = minRaiseTo
        self.ritOffered = ritOffered
        self.ritRemainingMs = ritRemainingMs
        self.ritEligibleSeats = ritEligibleSeats
        self.ritChoices = ritChoices
        self.ritDecision = ritDecision
        self.ritResolvedAccepted = ritResolvedAccepted
        self.rabbitHuntAvailable = rabbitHuntAvailable
        self.rabbitHuntCards = rabbitHuntCards
        self.rabbitHuntNotDealt = rabbitHuntNotDealt
        self.rabbitHuntRequestedBySeat = rabbitHuntRequestedBySeat
        self.allowUtgStraddle = allowUtgStraddle
        self.allowMississippiStraddle = allowMississippiStraddle
        self.heroStraddleOptIn = heroStraddleOptIn
        self.isAllInRunout = isAllInRunout
        self.lastAwards = lastAwards
        self.showdownRevealedSeats = showdownRevealedSeats
        self.revealedHandsBySeat = revealedHandsBySeat
        self.showMuckChoice = showMuckChoice
        self.showMuckCustomMask = showMuckCustomMask
        self.showMuckDecidedHandId = showMuckDecidedHandId
        self.lastActionBanner = lastActionBanner
        self.noticeBanner = noticeBanner
        self.tableLoadError = tableLoadError
        self.tableNotFound = tableNotFound
        self.takenOverByOtherDevice = takenOverByOtherDevice
        self.pendingActionMsgId = pendingActionMsgId
        self.queuedOfflineAction = queuedOfflineAction
        self.connectionState = connectionState
        self.disconnectKind = disconnectKind
        self.rttMs = rttMs
        self.networkQualityOverride = networkQualityOverride
        self.lastServerSeq = lastServerSeq
        self.heroUserId = heroUserId
        self.chatMessages = chatMessages
        self.chatOpen = chatOpen
        self.chatMuted = chatMuted
        self.unreadChatCount = unreadChatCount
        self.latestChatPreview = latestChatPreview
        self.seatReactions = seatReactions
        self.seatActionBadges = seatActionBadges
        self.viewerPreAction = viewerPreAction
        self.viewerPreActionAmount = viewerPreActionAmount
        self.fairnessHash = fairnessHash
        self.seedCeremonyHandId = seedCeremonyHandId
        self.heroParticipatedInShuffle = heroParticipatedInShuffle
        self.seedCeremonyContributorCount = seedCeremonyContributorCount
        self.serverSeedCommitHex = serverSeedCommitHex
        self.heroClientCommitHex = heroClientCommitHex
        self.viewerRatholeMinBuyin = viewerRatholeMinBuyin
        self.viewerRatholeExpiresAtMs = viewerRatholeExpiresAtMs
        self.lastBuyInAmount = lastBuyInAmount
        self.tableCreatedAtMs = tableCreatedAtMs
        self.tournamentId = tournamentId
        self.tournamentName = tournamentName
        self.isTournamentMode = isTournamentMode
        self.tournamentHud = tournamentHud
        self.tournamentLobby = tournamentLobby
        self.tournamentResults = tournamentResults
        self.tournamentBreak = tournamentBreak
        self.tournamentAnnouncement = tournamentAnnouncement
        self.tournamentElimination = tournamentElimination
        self.tournamentFinished = tournamentFinished
        self.showTournamentEndSheet = showTournamentEndSheet
        self.tournamentActionBusy = tournamentActionBusy
        self.tableHud = tableHud
    }

    public var statusBanner: String? { noticeBanner }
    public var chatFeed: [ChatMessageUi] { chatMessages }

    public var potTotal: Int64 {
        potTotalOverride ?? (pots.reduce(0) { $0 + $1.amount } + seats.reduce(0) { $0 + $1.streetBet })
    }

    public var heroSeat: SeatView? {
        seats.first { $0.userId == heroUserId && $0.status != .empty }
    }

    public var isHeroTurn: Bool {
        heroSeat != nil && actingSeat == heroSeat?.seat && !isPaused
    }

    public var canShowPreActions: Bool {
        guard let hero = heroSeat else { return false }
        guard !isPaused, !tableTerminated, handId != 0, !isAllInRunout else { return false }
        guard street == .preflop || street == .flop || street == .turn || street == .river else { return false }
        guard hero.status == .active else { return false }
        guard !hero.holeCards.isEmpty || hero.holeCardCount > 0 else { return false }
        guard let actingSeat, actingSeat != hero.seat else { return false }
        return true
    }

    public var seatedCount: Int {
        seats.filter { $0.status != .empty && $0.userId > 0 }.count
    }

    public var canDealNextHand: Bool {
        handId == 0 &&
            seatedCount >= 2 &&
            street == .waiting &&
            !isPaused &&
            !isTerminating &&
            !tableTerminated &&
            !isTournamentMode
    }

    public var isShowdownWithAwards: Bool {
        street == .showdown && !lastAwards.isEmpty
    }

    public var straddleEnabled: Bool {
        allowUtgStraddle || allowMississippiStraddle
    }

    public var isFundingOwner: Bool {
        !isQuickSeat && (ownerId ?? 0) > 0 && ownerId == heroUserId
    }

    public var canManageTable: Bool {
        !isQuickSeat && !isTournamentMode && (serverCanManageFloor ?? (canTerminate || isFundingOwner))
    }

    public var canEndTable: Bool {
        !isQuickSeat && !isTournamentMode && canTerminate
    }

    public var canManageCoHosts: Bool {
        !isQuickSeat && !isTournamentMode && serverCanManageCoHosts
    }

    public func isTableHostUser(_ userId: Int64) -> Bool {
        !isQuickSeat && !isTournamentMode && userId > 0 && launchedByUserId == userId
    }

    public func canToggleCoHost(for userId: Int64) -> Bool {
        canManageCoHosts &&
            userId > 0 &&
            userId != heroUserId &&
            !clubManagerUserIds.contains(userId) &&
            !(clubId == nil && isTableHostUser(userId))
    }

    public var showLowCreditsAlertPill: Bool {
        isFundingOwner &&
            (lowCreditsAlert.map { !$0.dismissed } ?? false) &&
            !tableTerminated &&
            !(isPaused && pausedZeroBalance)
    }

    public var tournamentBountyModeActive: Bool {
        guard isTournamentMode, let lobby = tournamentLobby else { return false }
        return lobby.config.bountyMode != .none
    }

    public var tournamentBountyByUserId: [Int64: Int64] {
        guard tournamentBountyModeActive, let lobby = tournamentLobby else { return [:] }
        var map: [Int64: Int64] = [:]
        for s in lobby.standings where s.currentBountyChips > 0 {
            map[s.userId] = s.currentBountyChips
        }
        return map
    }

    public var tournamentHeroRank: Int? {
        guard let lobby = tournamentLobby else { return nil }
        if let finish = lobby.myEntry?.finishRank { return finish }
        let active = lobby.standings
            .filter { $0.status == .seated || $0.status == .registered }
            .sorted {
                if $0.stackChips != $1.stackChips { return $0.stackChips > $1.stackChips }
                return $0.userId < $1.userId
            }
        if let idx = active.firstIndex(where: { $0.userId == heroUserId }) {
            return idx + 1
        }
        return nil
    }

    public var tournamentPlayersRemaining: Int {
        tournamentHud?.playersRemaining ?? tournamentLobby?.playersRemaining ?? seatedCount
    }

    public var canTournamentRebuy: Bool {
        guard isTournamentMode, let lobby = tournamentLobby else { return false }
        return lobby.canHeroRebuy
    }

    public var canTournamentAddon: Bool {
        guard isTournamentMode, let lobby = tournamentLobby else { return false }
        return lobby.canHeroAddon
    }

    public var canTournamentReenter: Bool {
        guard isTournamentMode else { return false }
        if let elim = tournamentElimination, elim.userId == heroUserId, elim.canReenter {
            return true
        }
        return tournamentLobby?.myEntry?.canReenter == true
    }

    public var winningCardsBoardA: Set<Int> {
        guard isShowdownWithAwards else { return [] }
        return Set(lastAwards.filter { $0.boardIndex == 0 }.flatMap(\.winningCards).map(\.raw))
    }

    public var winningCardsBoardB: Set<Int> {
        guard isShowdownWithAwards else { return [] }
        return Set(lastAwards.filter { $0.boardIndex == 1 }.flatMap(\.winningCards).map(\.raw))
    }

    public var winningCardsAll: Set<Int> {
        winningCardsBoardA.union(winningCardsBoardB)
    }

    public var winningSeatIndices: Set<Int> {
        guard isShowdownWithAwards else { return [] }
        return Set(lastAwards.flatMap(\.winnerSeats))
    }

    public var winningHandSummary: String? {
        guard isShowdownWithAwards else { return nil }
        let descA = lastAwards.first {
            $0.boardIndex == 0 && !$0.handDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }?.handDescription
        let descB = lastAwards.first {
            $0.boardIndex == 1 && !$0.handDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }?.handDescription
        switch (descA, descB) {
        case let (a?, b?):
            return "R1: \(a) • R2: \(b)"
        case let (a?, nil):
            return a
        case let (nil, b?):
            return b
        case (nil, nil):
            return nil
        }
    }

    public var signalQuality: SignalQuality {
        if connectionState != .connected { return .poor }
        if let override = networkQualityOverride { return override }
        if rttMs > 1000 { return .poor }
        if rttMs >= 450 { return .fair }
        return .good
    }

    public var connectivityBadge: ConnectivityBadgeState {
        switch connectionState {
        case .connected:
            switch signalQuality {
            case .good:
                return ConnectivityBadgeState(
                    label: "Live",
                    activeBars: 3,
                    tone: .good,
                    accessibilityLabel: rttMs > 0
                        ? "Connected, good signal, \(rttMs) milliseconds"
                        : "Connected, good signal"
                )
            case .fair:
                return ConnectivityBadgeState(
                    label: "Fair",
                    activeBars: 2,
                    tone: .fair,
                    accessibilityLabel: rttMs > 0
                        ? "Connected, fair signal, \(rttMs) milliseconds"
                        : "Connected, fair signal"
                )
            case .poor:
                return ConnectivityBadgeState(
                    label: "Weak",
                    activeBars: 1,
                    tone: .poor,
                    accessibilityLabel: rttMs > 0
                        ? "Connected, weak signal, \(rttMs) milliseconds"
                        : "Connected, weak signal"
                )
            }
        case .connecting:
            return ConnectivityBadgeState(
                label: "Connecting",
                activeBars: 1,
                tone: .fair,
                accessibilityLabel: "Connecting to table"
            )
        case .reconnecting:
            return ConnectivityBadgeState(
                label: "Reconnecting",
                activeBars: 1,
                tone: .fair,
                accessibilityLabel: "Reconnecting to table"
            )
        case .disconnected:
            return ConnectivityBadgeState(
                label: "Offline",
                activeBars: 0,
                tone: .poor,
                accessibilityLabel: "Offline, disconnected from table"
            )
        }
    }
}

public enum ConnectivityTone: Sendable, Equatable {
    case good
    case fair
    case poor
}

public struct ConnectivityBadgeState: Sendable, Equatable {
    public let label: String
    public let activeBars: Int
    public let tone: ConnectivityTone
    public let accessibilityLabel: String

    public init(
        label: String,
        activeBars: Int,
        tone: ConnectivityTone,
        accessibilityLabel: String
    ) {
        self.label = label
        self.activeBars = activeBars
        self.tone = tone
        self.accessibilityLabel = accessibilityLabel
    }
}

public struct PreActionOption: Sendable, Equatable {
    public let kind: PreActionKind
    public let label: String
    public let expectedBet: Int64

    public init(kind: PreActionKind, label: String, expectedBet: Int64 = 0) {
        self.kind = kind
        self.label = label
        self.expectedBet = expectedBet
    }
}

public func computePreActionOptions(state: TableUiState, displayInBigBlinds: Bool) -> [PreActionOption] {
    guard state.canShowPreActions, let hero = state.heroSeat else { return [] }
    let toCall = max(0, state.currentBet - hero.streetBet)
    if toCall == 0 {
        return [
            PreActionOption(kind: .fold, label: "Fold", expectedBet: 0),
            PreActionOption(kind: .checkOrFold, label: "Check / Fold", expectedBet: 0),
            PreActionOption(kind: .check, label: "Check", expectedBet: 0),
            PreActionOption(kind: .callAny, label: "Call Any", expectedBet: 0),
        ]
    }
    let callDisplay = min(toCall, hero.stack)
    let amtText = formatChipAmount(
        chips: callDisplay,
        bigBlind: max(1, state.bigBlind),
        displayInBigBlinds: displayInBigBlinds
    )
    return [
        PreActionOption(kind: .fold, label: "Fold", expectedBet: 0),
        PreActionOption(kind: .call, label: "Call \(amtText)", expectedBet: state.currentBet),
        PreActionOption(kind: .callAny, label: "Call Any", expectedBet: 0),
    ]
}

public func formatCountdownSeconds(_ ms: Int) -> Int {
    ms > 0 ? Int(ceil(Double(ms) / 1000.0)) : 0
}

public func computeShowMuckRevealedMask(state: TableUiState) -> Int {
    guard state.street == .showdown, state.showMuckDecidedHandId == state.handId else { return 0 }
    return state.showMuckCustomMask
}

public func computeShowMuckPending(state: TableUiState, hero: SeatView?) -> Bool {
    guard let hero, state.street == .showdown, hero.status != .sittingOut else { return false }
    let cardCount = !hero.holeCards.isEmpty ? hero.holeCards.count : Int(hero.holeCardCount)
    guard cardCount > 0 else { return false }
    guard !state.showdownRevealedSeats.contains(hero.seat) else { return false }
    if state.showMuckDecidedHandId == state.handId && state.showMuckChoice == .muck {
        return false
    }
    let allMask = (1 << min(cardCount, 5)) - 1
    let revealedMask = computeShowMuckRevealedMask(state: state)
    return (revealedMask & allMask) != allMask
}

public func canHeroFold(
    isHeroTurn: Bool,
    isFolded: Bool = false,
    isAllIn: Bool = false,
    isPending: Bool
) -> Bool {
    isHeroTurn && !isFolded && !isAllIn && !isPending
}

public func canHeroDragToFold(
    isHeroTurn: Bool,
    isFolded: Bool,
    isAllIn: Bool = false,
    isSittingOut: Bool = false,
    isPending: Bool
) -> Bool {
    _ = isSittingOut
    return isHeroTurn && !isFolded && !isAllIn && !isPending
}

public func isQueueableTurnAction(_ kind: ActionKind) -> Bool {
    switch kind {
    case .fold, .check, .call, .bet, .raiseTo, .allIn:
        return true
    case .postStraddle:
        return false
    }
}

public func formatQueuedActionLabel(kind: ActionKind, amount: Int64, state: TableUiState) -> String {
    switch kind {
    case .fold:
        return "Fold"
    case .check:
        return "Check"
    case .call:
        let toCall = state.heroSeat.map { max(0, state.currentBet - $0.streetBet) } ?? 0
        return toCall > 0 ? "Call \(toCall)" : "Call"
    case .bet:
        return "Bet \(amount)"
    case .raiseTo:
        return "Raise to \(amount)"
    case .allIn:
        return "All-In"
    case .postStraddle:
        return "Straddle"
    }
}

public func evaluateQueuedOfflineAction(
    _ queued: QueuedOfflineAction,
    state: TableUiState
) -> QueuedActionResolution {
    if state.tableTerminated {
        return .discard(reasonMessage: "Table ended — queued \(queued.label) discarded")
    }
    if state.isPaused {
        return .discard(reasonMessage: "Table paused — queued \(queued.label) discarded")
    }
    if state.handId != queued.handId {
        return .discard(reasonMessage: "Hand moved on — queued \(queued.label) discarded")
    }
    if !state.isHeroTurn || state.turnToken != queued.turnToken {
        return .discard(reasonMessage: "Turn expired — queued \(queued.label) discarded")
    }
    guard let hero = state.heroSeat else {
        return .discard(reasonMessage: "Turn expired — queued \(queued.label) discarded")
    }
    let toCall = max(0, state.currentBet - hero.streetBet)
    let maxTotalBet = hero.stack + hero.streetBet
    switch queued.kind {
    case .fold, .allIn:
        return .send
    case .check:
        return toCall == 0
            ? .send
            : .discard(reasonMessage: "Facing a bet — queued \(queued.label) discarded")
    case .call:
        return toCall > 0
            ? .send
            : .discard(reasonMessage: "No bet to call — queued \(queued.label) discarded")
    case .bet:
        let valid = toCall == 0 &&
            queued.amount > 0 &&
            queued.amount <= maxTotalBet &&
            (queued.amount >= state.bigBlind || queued.amount == maxTotalBet)
        return valid
            ? .send
            : .discard(reasonMessage: "Bet no longer valid — queued \(queued.label) discarded")
    case .raiseTo:
        let valid = toCall > 0 &&
            queued.amount > state.currentBet &&
            queued.amount <= maxTotalBet &&
            (queued.amount >= state.minRaiseTo || queued.amount == maxTotalBet)
        return valid
            ? .send
            : .discard(reasonMessage: "Raise no longer valid — queued \(queued.label) discarded")
    case .postStraddle:
        return .discard(reasonMessage: "Action no longer valid — queued \(queued.label) discarded")
    }
}

public enum TableStateReducer {
    private static let chatIdLock = OSAllocatedUnfairLock<UInt64>(initialState: 1)

    private static func nextChatId() -> UInt64 {
        chatIdLock.withLock { seed in
            seed &+= 1
            return seed
        }
    }

    public static func isTerminatedNotice(_ notice: SessionNotice) -> Bool {
        if case let .tablePaused(reason, _) = notice {
            return reason.localizedCaseInsensitiveContains("terminated")
        }
        return false
    }

    public static func isClosingNotice(_ notice: SessionNotice) -> Bool {
        if case let .moderation(message) = notice {
            return message.localizedCaseInsensitiveContains("closing after this hand")
        }
        return false
    }

    public static func reduce(_ state: TableUiState, _ env: ServerEnvelope) -> TableUiState {
        let nextSeq = max(state.lastServerSeq, env.serverSeq)
        guard let payload = env.payload else {
            var copy = state
            copy.lastServerSeq = nextSeq
            return copy
        }

        let reduced: TableUiState
        switch payload {
        case let .snapshot(s):
            let seatCount = max(2, s.maxSeats)
            let fullSeats: [SeatView] = (0..<seatCount).map { idx in
                s.seats.first { $0.seat == idx } ?? SeatView(seat: idx, status: .empty)
            }
            let isCleanIdleSnapshot = s.handId == 0 || (
                s.boardA.isEmpty &&
                s.actingSeat == nil &&
                s.seats.allSatisfy { $0.holeCards.isEmpty && $0.holeCardCount == 0 }
            )
            let clearStaleShowdown = isCleanIdleSnapshot || s.handId != state.handId || (s.street != .waiting && s.street != .showdown)
            let turnChanged = s.actingSeat != state.actingSeat ||
                s.turnToken != state.turnToken ||
                s.isDisconnectGrace != state.isDisconnectGrace
            let nextTurnTotal: Int
            if s.turnRemainingMs <= 0 {
                nextTurnTotal = state.turnTotalMs
            } else if turnChanged {
                nextTurnTotal = max(1_000, s.turnRemainingMs)
            } else {
                nextTurnTotal = max(state.turnTotalMs, s.turnRemainingMs)
            }

            var next = state
            next.numericTableId = Int64(s.tableId.trimmingCharacters(in: .whitespacesAndNewlines)) ?? state.numericTableId
            let cleanName = s.tableName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanName.isEmpty {
                next.tableName = s.tableName
            }
            next.variant = s.variant
            next.maxSeats = seatCount
            next.smallBlind = s.smallBlind
            next.bigBlind = s.bigBlind
            next.ante = s.ante
            next.handId = s.handId
            next.street = s.street
            next.dealerSeat = s.dealerSeat
            next.actingSeat = s.actingSeat
            next.turnToken = s.turnToken
            next.turnRemainingMs = s.turnRemainingMs
            next.turnTotalMs = nextTurnTotal
            next.isDisconnectGrace = s.isDisconnectGrace
            next.isTimebankActive = s.isTimebankActive
            next.isRoe = s.isRoe
            next.requireBuyinApproval = s.requireBuyinApproval
            next.pendingBuyinRequestCount = s.pendingBuyinRequestCount
            next.timebankChipMs = s.timebankChipMs
            next.postHandRemainingMs = s.postHandRemainingMs
            if s.postHandRemainingMs <= 0 {
                next.postHandTotalMs = 0
            } else if clearStaleShowdown || state.postHandTotalMs <= 0 {
                next.postHandTotalMs = s.postHandRemainingMs
            } else {
                next.postHandTotalMs = max(state.postHandTotalMs, s.postHandRemainingMs)
            }
            next.isPaused = s.isPaused
            next.pauseReason = s.isPaused ? state.pauseReason : nil
            next.pausedZeroBalance = s.isPaused ? state.pausedZeroBalance : false
            next.isDoubleBoard = s.isDoubleBoard
            next.boardA = s.boardA
            next.boardB = s.boardB
            next.pots = s.pots
            next.potTotalOverride = nil
            next.seats = fullSeats
            next.currentBet = s.currentBet
            next.minRaiseTo = s.minRaiseTo
            next.ritOffered = s.ritOffered
            next.ritRemainingMs = s.ritRemainingMs
            next.ritEligibleSeats = s.ritOffered ? (s.ritChoices.isEmpty ? state.ritEligibleSeats : s.ritChoices.map(\.seat)) : []
            next.ritChoices = s.ritOffered
                ? Dictionary(uniqueKeysWithValues: s.ritChoices.map { ($0.seat, $0.choice) })
                : [:]
            next.ritDecision = s.ritDecision
            if !s.ritOffered {
                next.ritResolvedAccepted = nil
            }
            next.rabbitHuntAvailable = s.rabbitHuntAvailable
            next.allowUtgStraddle = s.allowUtgStraddle
            next.allowMississippiStraddle = s.allowMississippiStraddle
            next.heroStraddleOptIn = s.viewerStraddleOptIn
            next.isAllInRunout = s.isAllInRunout
            let heroSeatIdx = fullSeats.first { $0.userId == state.heroUserId && $0.status != .empty }?.seat
            let clearPreAction = s.handId == 0 ||
                s.street == .waiting ||
                s.street == .showdown ||
                isCleanIdleSnapshot ||
                (heroSeatIdx != nil && s.actingSeat == heroSeatIdx)
            next.viewerPreAction = clearPreAction ? .none : s.viewerPreAction
            next.viewerPreActionAmount = clearPreAction ? 0 : s.viewerPreActionAmount
            next.fairnessHash = isCleanIdleSnapshot ? "" : s.fairnessHash
            next.viewerRatholeMinBuyin = s.viewerRatholeMinBuyin
            next.viewerRatholeExpiresAtMs = s.viewerRatholeExpiresAtMs
            next.tableCreatedAtMs = s.tableCreatedAtMs
            if clearStaleShowdown {
                next.lastAwards = []
                next.showdownRevealedSeats = []
                next.revealedHandsBySeat = [:]
                next.showMuckChoice = nil
                next.showMuckCustomMask = 0
                next.showMuckDecidedHandId = nil
                next.rabbitHuntCards = []
                next.rabbitHuntNotDealt = false
                next.rabbitHuntRequestedBySeat = nil
            }
            if isCleanIdleSnapshot {
                next.lastActionBanner = nil
                next.seatActionBadges = [:]
            }
            next.pendingActionMsgId = nil
            next.lastServerSeq = env.serverSeq
            reduced = next

        case let .delta(delta):
            if env.serverSeq > 0 && state.lastServerSeq > 0 && env.serverSeq <= state.lastServerSeq {
                return state
            }
            if delta.handId != 0 && state.handId != 0 && delta.handId < state.handId {
                return state
            }
            var seqUpdated = state
            seqUpdated.lastServerSeq = nextSeq
            reduced = reduceDelta(
                seqUpdated,
                handId: delta.handId,
                kind: delta.kind,
                serverTimeMs: Int64(env.serverTimeMs)
            )

        case let .ack(ack):
            let matchesPending = state.pendingActionMsgId == nil || ack.clientMsgId == state.pendingActionMsgId
            var next = state
            next.lastServerSeq = nextSeq
            if matchesPending {
                next.pendingActionMsgId = nil
                if !ack.accepted {
                    next.noticeBanner = "Action rejected: \(ack.reason.label)"
                }
            }
            reduced = next

        case .pong:
            var next = state
            next.lastServerSeq = nextSeq
            reduced = next

        case let .signalUpdate(update):
            var sigMap: [Int: SeatSignal] = [:]
            for entry in update.entries {
                sigMap[entry.seat] = entry
            }
            var next = state
            next.seats = state.seats.map { seat in
                guard let sig = sigMap[seat.seat] else { return seat }
                var copy = seat
                copy.signal = sig.quality
                return copy
            }
            next.lastServerSeq = nextSeq
            reduced = next

        case let .notice(notice):
            let terminated = isTerminatedNotice(notice)
            let closing = isClosingNotice(notice)
            var next = state
            next.lastServerSeq = nextSeq

            switch notice {
            case let .lowCredits(remainingMinutes, balanceCentiCredits):
                next.noticeBanner = nil
                next.lowCreditsAlert = LowCreditsAlert(
                    remainingMinutes: remainingMinutes,
                    balanceCentiCredits: balanceCentiCredits,
                    dismissed: false
                )
            case .takenOverByNewDevice:
                next.takenOverByOtherDevice = true
                next.noticeBanner = nil
            case .needsSnapshotResync:
                next.noticeBanner = nil
            case let .tablePaused(reason, zeroBalance):
                next.isPaused = true
                next.pauseReason = reason
                next.pausedZeroBalance = zeroBalance
                next.noticeBanner = nil
                if terminated {
                    next.isTerminating = true
                    next.tableTerminated = true
                    next.tableLoadError = "This table has been closed by the floor. All final stacks have been settled to the table ledger."
                    next.lastActionBanner = nil
                }
            case let .moderation(message):
                if closing {
                    next.isTerminating = true
                    next.lastActionBanner = "Table closing after this hand"
                    next.noticeBanner = nil
                } else {
                    next.noticeBanner = message
                }
            }
            reduced = next

        case .seedCeremony:
            reduced = state
        }

        var cleaned = clearFinishedHandIfPausedOrTerminated(reduced)
        let resetCeremony = cleaned.seedCeremonyHandId > 0 &&
            (cleaned.handId == 0 || (cleaned.handId != state.handId && cleaned.handId != cleaned.seedCeremonyHandId))
        if resetCeremony {
            cleaned.seedCeremonyHandId = 0
            cleaned.heroParticipatedInShuffle = false
            cleaned.seedCeremonyContributorCount = 0
            cleaned.serverSeedCommitHex = ""
            cleaned.heroClientCommitHex = ""
        }
        return cleaned
    }

    public static func recordSeedCeremony(
        _ state: TableUiState,
        event: SeedCeremonyEvent,
        response: SeedCeremonyResponse?
    ) -> TableUiState {
        guard event.handId > 0 else { return state }
        var next = state
        let serverHex: String
        if !event.serverCommit.isEmpty {
            serverHex = event.serverCommit.map { String(format: "%02x", $0) }.joined()
        } else {
            serverHex = state.seedCeremonyHandId == event.handId ? state.serverSeedCommitHex : ""
        }
        switch event.phase {
        case .commit:
            next.seedCeremonyHandId = event.handId
            next.serverSeedCommitHex = serverHex
            if case let .commit(_, clientCommit) = response {
                next.heroParticipatedInShuffle = true
                next.heroClientCommitHex = clientCommit.map { String(format: "%02x", $0) }.joined()
                next.seedCeremonyContributorCount = max(event.clientCommits.count, 1)
            } else {
                next.heroParticipatedInShuffle = false
                next.heroClientCommitHex = ""
                next.seedCeremonyContributorCount = event.clientCommits.count
            }
        case .reveal:
            let sameHand = state.seedCeremonyHandId == event.handId
            next.seedCeremonyHandId = event.handId
            next.serverSeedCommitHex = serverHex
            let didReveal: Bool
            if case .reveal = response {
                didReveal = true
            } else {
                didReveal = false
            }
            next.heroParticipatedInShuffle = (sameHand && state.heroParticipatedInShuffle) || didReveal
            next.seedCeremonyContributorCount = max(
                sameHand ? state.seedCeremonyContributorCount : 0,
                event.clientCommits.count,
                didReveal ? 1 : 0
            )
            if !sameHand {
                next.heroClientCommitHex = ""
            }
        case .unspecified:
            return state
        }
        return next
    }

    public static func clearFinishedHandIfPausedOrTerminated(_ state: TableUiState) -> TableUiState {
        let stopped = state.isPaused || state.tableTerminated
        let handFinished = state.street == .waiting || state.street == .showdown
        guard stopped && handFinished else { return state }

        var next = state
        next.seats = state.seats.map { seat in
            var copy = seat
            if copy.status == .folded || copy.status == .allIn {
                copy.status = .active
            }
            copy.streetBet = 0
            copy.holeCards = []
            copy.holeCardCount = 0
            copy.isStraddling = false
            copy.equityBps = nil
            return copy
        }
        next.street = .waiting
        next.actingSeat = nil
        next.turnRemainingMs = 0
        next.isDisconnectGrace = false
        next.isTimebankActive = false
        next.postHandRemainingMs = 0
        next.postHandTotalMs = 0
        next.isDoubleBoard = false
        next.isAllInRunout = false
        next.boardA = []
        next.boardB = []
        next.pots = []
        next.potTotalOverride = 0
        next.currentBet = 0
        next.minRaiseTo = 0
        next.ritOffered = false
        next.ritRemainingMs = 0
        next.ritEligibleSeats = []
        next.ritChoices = [:]
        next.ritDecision = .none
        next.ritResolvedAccepted = nil
        next.rabbitHuntAvailable = false
        next.rabbitHuntCards = []
        next.rabbitHuntNotDealt = false
        next.rabbitHuntRequestedBySeat = nil
        next.lastAwards = []
        next.showdownRevealedSeats = []
        next.revealedHandsBySeat = [:]
        next.showMuckChoice = nil
        next.showMuckCustomMask = 0
        next.showMuckDecidedHandId = nil
        next.lastActionBanner = nil
        next.seatActionBadges = [:]
        next.seatReactions = [:]
        next.viewerPreAction = .none
        next.viewerPreActionAmount = 0
        next.fairnessHash = ""
        return next
    }

    private static func reduceDelta(
        _ state: TableUiState,
        handId: UInt64,
        kind: TableDeltaKind?,
        serverTimeMs: Int64 = 0
    ) -> TableUiState {
        guard let kind else { return state }
        switch kind {
        case let .deal(d):
            let isNewHand = handId != state.handId || d.street == .preflop
            let streetChanged = isNewHand || d.street != state.street
            let updatedSeats: [SeatView] = state.seats.map { seat in
                var copy = seat
                if streetChanged {
                    copy.streetBet = 0
                }
                if seat.userId == state.heroUserId && !d.viewerHoleCards.isEmpty {
                    copy.holeCards = d.viewerHoleCards
                } else if isNewHand {
                    copy.holeCards = []
                }
                if isNewHand && seat.status != .empty && seat.status != .sittingOut {
                    if d.isBombPot {
                        copy.holeCardCount = 4
                    } else if seat.userId == state.heroUserId && !d.viewerHoleCards.isEmpty {
                        copy.holeCardCount = d.viewerHoleCards.count
                    } else {
                        copy.holeCardCount = state.variant == .plo5 ? 5 : (state.variant == .plo4 ? 4 : 2)
                    }
                }
                if isNewHand && copy.status == .folded {
                    copy.status = .active
                }
                return copy
            }

            let newBoardA = isNewHand ? d.boardACards : mergeUniqueCards(state.boardA, d.boardACards)
            let newBoardB = isNewHand ? d.boardBCards : mergeUniqueCards(state.boardB, d.boardBCards)

            var next = state
            next.handId = handId
            next.street = d.street
            next.dealerSeat = d.dealerSeat
            next.actingSeat = d.nextActorSeat
            if d.turnToken != 0 {
                next.turnToken = d.turnToken
            }
            next.turnRemainingMs = d.turnRemainingMs
            if d.turnRemainingMs > 0 {
                next.turnTotalMs = d.turnRemainingMs
            }
            next.isDisconnectGrace = false
            next.isTimebankActive = false
            next.postHandRemainingMs = 0
            next.postHandTotalMs = 0
            next.isDoubleBoard = d.isDoubleBoard
            next.boardA = newBoardA
            next.boardB = newBoardB
            next.potTotalOverride = d.potTotal
            next.currentBet = (d.street == .preflop) ? state.bigBlind : 0
            next.minRaiseTo = (d.street == .preflop) ? state.bigBlind * 2 : state.bigBlind
            next.seats = updatedSeats
            if streetChanged {
                next.seatActionBadges = [:]
            }
            if isNewHand {
                next.isAllInRunout = false
                next.lastAwards = []
                next.showdownRevealedSeats = []
                next.revealedHandsBySeat = [:]
                next.rabbitHuntCards = []
                next.rabbitHuntAvailable = false
                next.rabbitHuntNotDealt = false
                next.rabbitHuntRequestedBySeat = nil
                next.showMuckChoice = nil
                next.showMuckCustomMask = 0
                next.showMuckDecidedHandId = nil
            }
            next.ritOffered = false
            next.ritEligibleSeats = []
            next.ritChoices = [:]
            if isNewHand {
                next.ritDecision = .none
                next.ritResolvedAccepted = nil
            }
            next.lastActionBanner = d.isBombPot ? "Bomb Pot!" : "\(d.street.label) dealt"
            let heroSeatIdx = updatedSeats.first { $0.userId == state.heroUserId && $0.status != .empty }?.seat
            if isNewHand || d.street != state.street || (heroSeatIdx != nil && d.nextActorSeat == heroSeatIdx) {
                next.viewerPreAction = .none
                next.viewerPreActionAmount = 0
            }
            if !d.fairnessHash.isEmpty {
                next.fairnessHash = d.fairnessHash
            } else if isNewHand {
                next.fairnessHash = ""
            }
            return next

        case let .action(a):
            let updatedSeats: [SeatView] = state.seats.map { seat in
                guard seat.seat == a.seat else { return seat }
                var copy = seat
                switch a.actionKind {
                case .fold:
                    copy.status = .folded
                    copy.holeCardCount = 0
                    copy.holeCards = []
                case .allIn:
                    copy.status = .allIn
                default:
                    break
                }
                switch a.actionKind {
                case .fold, .check:
                    break
                case .raiseTo, .bet:
                    copy.streetBet = a.amount
                case .call, .allIn, .postStraddle:
                    copy.streetBet = seat.streetBet + a.amount
                }
                copy.stack = a.newStack
                return copy
            }

            let actingSeatObj = updatedSeats.first { $0.seat == a.seat }
            let newCurrentBet = max(state.currentBet, actingSeatObj?.streetBet ?? 0)
            let rawName = state.seats.first { $0.seat == a.seat }?.displayName ?? ""
            let actorName = rawName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "Seat \(a.seat + 1)"
                : rawName

            let verb: String
            let badgeLabel: String
            switch a.actionKind {
            case .fold:
                verb = "folded"
                badgeLabel = a.isAutoAction ? "AUTO FOLD" : "FOLD"
            case .check:
                verb = "checked"
                badgeLabel = a.isAutoAction ? "AUTO CHECK" : "CHECK"
            case .call:
                verb = "called \(a.amount)"
                badgeLabel = "CALL \(a.amount)"
            case .bet:
                verb = "bet \(a.amount)"
                badgeLabel = "BET \(a.amount)"
            case .raiseTo:
                verb = "raised to \(a.amount)"
                badgeLabel = "RAISE \(a.amount)"
            case .allIn:
                verb = "went ALL-IN (\(a.amount))"
                badgeLabel = "ALL-IN"
            case .postStraddle:
                verb = "straddled \(a.amount)"
                badgeLabel = "STRADDLE"
            }

            let badge = SeatActionBadge(label: badgeLabel, kind: a.actionKind, seq: state.lastServerSeq)
            let nextMinRaiseTo: Int64
            if newCurrentBet > state.currentBet {
                let raiseIncrement = max(state.bigBlind, newCurrentBet - state.currentBet)
                nextMinRaiseTo = max(state.minRaiseTo, newCurrentBet + raiseIncrement)
            } else {
                nextMinRaiseTo = max(state.minRaiseTo, newCurrentBet + state.bigBlind)
            }

            var next = state
            next.seats = updatedSeats
            next.potTotalOverride = a.potTotal
            next.currentBet = newCurrentBet
            next.minRaiseTo = nextMinRaiseTo
            next.actingSeat = a.nextActorSeat
            next.turnToken = state.turnToken &+ 1
            next.turnRemainingMs = a.turnRemainingMs
            if a.turnRemainingMs > 0 {
                next.turnTotalMs = a.turnRemainingMs
            }
            next.isDisconnectGrace = false
            next.isTimebankActive = false
            next.pendingActionMsgId = nil
            next.lastActionBanner = "\(actorName) \(verb)"
            next.seatActionBadges[a.seat] = badge
            let heroSeatIdx = state.heroSeat?.seat
            let isHeroTurnOrActed = heroSeatIdx != nil && (a.seat == heroSeatIdx || a.nextActorSeat == heroSeatIdx)
            let invalidatedByRaise = (state.viewerPreAction == .check && newCurrentBet > state.currentBet) ||
                (state.viewerPreAction == .call && newCurrentBet > state.viewerPreActionAmount)
            if isHeroTurnOrActed || invalidatedByRaise {
                next.viewerPreAction = .none
                next.viewerPreActionAmount = 0
            }
            return next

        case let .ritOffer(r):
            var next = state
            next.ritOffered = !r.isResolved
            next.ritRemainingMs = r.timeoutMs
            if r.isResolved {
                next.ritEligibleSeats = []
                next.ritChoices = [:]
                next.ritDecision = r.accepted ? .twice : .once
                next.ritResolvedAccepted = r.accepted
                next.lastActionBanner = r.accepted ? "Running It Twice!" : "Running It Once"
            } else {
                next.ritEligibleSeats = r.eligibleSeats
                next.ritChoices = Dictionary(uniqueKeysWithValues: r.choices.map { ($0.seat, $0.choice) })
                next.ritDecision = .none
                next.ritResolvedAccepted = nil
                if r.choices.allSatisfy({ $0.choice == .pending }) {
                    next.lastActionBanner = "Run It Twice offered"
                }
            }
            return next

        case let .award(ev):
            var revealedMap: [Int: [PokerCard]] = state.revealedHandsBySeat
            for hand in ev.revealedHands {
                revealedMap[hand.seat] = hand.cards
            }
            let updatedSeats: [SeatView] = state.seats.map { seat in
                guard let cards = revealedMap[seat.seat] else { return seat }
                var copy = seat
                copy.holeCards = cards
                return copy
            }
            func seatNames(_ seats: [Int]) -> String {
                seats.map { idx in
                    let raw = state.seats.first { $0.seat == idx }?.displayName ?? ""
                    return raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Seat \(idx + 1)" : raw
                }.joined(separator: ", ")
            }
            let topAward = ev.awards.first
            let boardBAward = ev.awards.first { $0.boardIndex == 1 }
            let winnerText: String?
            if let topAward, let boardBAward {
                winnerText = "R1: \(seatNames(topAward.winnerSeats)) won \(topAward.amountEach) • R2: \(seatNames(boardBAward.winnerSeats)) won \(boardBAward.amountEach)"
            } else if let topAward {
                winnerText = "\(seatNames(topAward.winnerSeats)) won \(topAward.amountEach)"
            } else {
                winnerText = nil
            }

            var next = state
            next.street = .showdown
            next.actingSeat = nil
            next.isTimebankActive = false
            next.isAllInRunout = false
            next.postHandRemainingMs = ev.postHandTimeoutMs
            next.postHandTotalMs = ev.postHandTimeoutMs
            next.seats = updatedSeats
            next.lastAwards = ev.awards
            next.revealedHandsBySeat = revealedMap
            next.showdownRevealedSeats.formUnion(ev.revealedHands.map(\.seat))
            next.lastActionBanner = winnerText ?? "Hand complete"
            next.viewerPreAction = .none
            next.viewerPreActionAmount = 0
            return next

        case let .rabbitHunt(rh):
            var next = state
            next.rabbitHuntCards = rh.cards
            next.rabbitHuntNotDealt = rh.notDealt
            next.rabbitHuntRequestedBySeat = rh.requestedBySeat
            next.rabbitHuntAvailable = false
            next.lastActionBanner = "Rabbit Hunt revealed"
            return next

        case let .chat(c):
            guard let content = c.content else { return state }
            let text: String
            let isReaction: Bool
            switch content {
            case let .text(t):
                text = t
                isReaction = false
            case let .presetReaction(reactionId):
                text = PresetReaction.labelFor(reactionId)
                isReaction = true
            }
            let rawName = c.senderName.trimmingCharacters(in: .whitespacesAndNewlines)
            let senderName = rawName.isEmpty ? "Seat \(c.senderSeat + 1)" : c.senderName
            let ts = serverTimeMs > 0 ? serverTimeMs : Int64(Date().timeIntervalSince1970 * 1000.0)
            let resolvedHandId = handId > 0 ? handId : state.handId
            let item = ChatMessageUi(
                id: nextChatId(),
                senderSeat: c.senderSeat,
                senderName: senderName,
                text: text,
                isReaction: isReaction,
                senderUserId: c.senderUserId,
                timestampMs: ts,
                handId: resolvedHandId,
                streetLabel: state.street.label
            )
            var next = state
            next.chatMessages = Array((state.chatMessages + [item]).suffix(50))
            next.seatReactions[c.senderSeat] = text
            let isFromOther: Bool
            if state.heroUserId != 0 {
                isFromOther = c.senderUserId != state.heroUserId
            } else {
                isFromOther = c.senderSeat != state.heroSeat?.seat
            }
            if isFromOther && !state.chatOpen && !state.chatMuted {
                next.unreadChatCount = min(99, state.unreadChatCount + 1)
                if !isReaction {
                    next.latestChatPreview = item
                }
            }
            return next
        }
    }

    public static func advanceCountdowns(_ state: TableUiState, deltaMs: Int = 100) -> TableUiState {
        guard !state.isPaused, deltaMs > 0 else { return state }
        var next = state
        if next.actingSeat != nil && next.turnRemainingMs > 0 {
            next.turnRemainingMs = max(0, next.turnRemainingMs - deltaMs)
        }
        if next.ritOffered && next.ritRemainingMs > 0 {
            next.ritRemainingMs = max(0, next.ritRemainingMs - deltaMs)
        }
        if next.postHandRemainingMs > 0 {
            next.postHandRemainingMs = max(0, next.postHandRemainingMs - deltaMs)
        }
        if var hud = next.tournamentHud,
           hud.levelRemainingMs > 0,
           (hud.status == .running || hud.status == .onBreak || hud.status == .handForHand)
        {
            hud.levelRemainingMs = max(0, hud.levelRemainingMs - Int64(deltaMs))
            next.tournamentHud = hud
        }
        if var brk = next.tournamentBreak, brk.remainingMs > 0 {
            brk.remainingMs = max(0, brk.remainingMs - Int64(deltaMs))
            next.tournamentBreak = brk
        }
        return next
    }

    private static func mergeUniqueCards(_ existing: [PokerCard], _ incoming: [PokerCard]) -> [PokerCard] {
        var result = existing
        var seen = Set(existing.map(\.raw))
        for card in incoming where !seen.contains(card.raw) {
            seen.insert(card.raw)
            result.append(card)
        }
        return result
    }
}

public func explainShowdownWin(
    awards: [BoardPotAward],
    variant: GameVariant,
    isDoubleBoard: Bool,
    isBombPot: Bool = false
) -> String? {
    guard !awards.isEmpty else { return nil }
    if awards.contains(where: { $0.winnerSeats.count > 1 }) {
        return "Exact 5-card tie — pot split evenly."
    }
    let hasDualBoards = isDoubleBoard || (
        awards.contains(where: { $0.boardIndex == 0 }) &&
        awards.contains(where: { $0.boardIndex == 1 })
    )
    if hasDualBoards {
        if isBombPot || variant == .plo4 {
            return "Double-board PLO4: each board awards half the pot using exactly 2 hole + 3 board cards."
        }
        if variant == .plo5 {
            return "Double-board PLO5: each board awards half the pot using exactly 2 hole + 3 board cards."
        }
        return "Double-board pot: each board awards half the pot to its best 5-card hand."
    }
    if variant == .plo5 {
        return "PLO5 rule: every player must use exactly 2 hole cards + 3 board cards (highlighted in gold)."
    }
    if variant == .plo4 {
        return "PLO4 rule: every player must use exactly 2 hole cards + 3 board cards (highlighted in gold)."
    }
    let firstDesc = awards.first?.handDescription.lowercased() ?? ""
    if firstDesc.contains("high card") || firstDesc.contains("pair") || firstDesc.contains("three of a kind") {
        return "Best 5-card combo wins — remaining highlighted cards play as kickers."
    }
    return "Best 5-card hand (highlighted in gold) takes the pot."
}

public struct RailModeSummary: Sendable, Equatable {
    public let leaderName: String
    public let leaderStack: Int64
    public let activePlayerCount: Int
    public let isFinalTable: Bool

    public init(
        leaderName: String,
        leaderStack: Int64,
        activePlayerCount: Int,
        isFinalTable: Bool
    ) {
        self.leaderName = leaderName
        self.leaderStack = leaderStack
        self.activePlayerCount = activePlayerCount
        self.isFinalTable = isFinalTable
    }
}

public func computeRailModeSummary(state: TableUiState) -> RailModeSummary? {
    guard state.isTournamentMode,
          state.heroSeat == nil,
          !state.tableTerminated
    else { return nil }
    let seated = state.seats.filter { $0.status != .empty && $0.userId > 0 }
    guard let leader = seated.max(by: { lhs, rhs in
        if lhs.stack != rhs.stack { return lhs.stack < rhs.stack }
        return lhs.seat > rhs.seat
    }) else { return nil }
    let count = seated.count
    let rawName = leader.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
    return RailModeSummary(
        leaderName: rawName.isEmpty ? "Leader" : rawName,
        leaderStack: leader.stack,
        activePlayerCount: count,
        isFinalTable: (2...9).contains(count)
    )
}

public func formatYourTurnAlertCopy(
    tableName: String,
    toCall: Int64,
    remainingSeconds: Int
) -> (title: String, body: String) {
    let trimmedName = tableName.trimmingCharacters(in: .whitespacesAndNewlines)
    let resolvedName = trimmedName.isEmpty ? "your table" : trimmedName
    let title = "Your Turn at \(resolvedName)"
    let actionHint: String
    if toCall > 0 {
        actionHint = "\(toCall.formatted()) Play Chips to call"
    } else {
        actionHint = "Check or bet"
    }
    let body: String
    if remainingSeconds > 0 {
        body = "\(actionHint) • \(remainingSeconds)s left to act."
    } else {
        body = "\(actionHint) — tap to return to the table."
    }
    return (title: title, body: body)
}

public func encodeLiveActivityCardCodes(_ cards: [PokerCard], maxCount: Int = 5) -> [String] {
    cards.prefix(maxCount).map(\.canonicalCode)
}

public func shouldKeepTableScreenAwake(
    isForegroundActive: Bool,
    tableTerminated: Bool,
    takenOverByOtherDevice: Bool,
    hasTableLoadError: Bool,
    biometricLocked: Bool = false
) -> Bool {
    isForegroundActive && !tableTerminated && !takenOverByOtherDevice && !hasTableLoadError && !biometricLocked
}
