import CryptoKit
import Foundation
import Security

// MARK: - Protobuf Wire Enums

public enum SignalQuality: UInt32, Sendable, Equatable, Hashable, CaseIterable {
    case good = 0
    case fair = 1
    case poor = 2

    public static func fromWire(_ raw: UInt32) -> SignalQuality {
        SignalQuality(rawValue: raw) ?? .good
    }
}

public enum GameVariant: UInt32, Sendable, Equatable, Hashable, CaseIterable {
    case nlh = 0
    case plo4 = 1
    case plo5 = 2

    public var isOmaha: Bool {
        self == .plo4 || self == .plo5
    }

    public var label: String {
        switch self {
        case .nlh: return "NLH"
        case .plo4: return "PLO4"
        case .plo5: return "PLO5"
        }
    }

    public static func fromWire(_ raw: UInt32) -> GameVariant {
        GameVariant(rawValue: raw) ?? .nlh
    }
}

public enum Street: UInt32, Sendable, Equatable, Hashable, CaseIterable {
    case waiting = 0
    case preflop = 1
    case flop = 2
    case turn = 3
    case river = 4
    case showdown = 5
    case ritConsent = 6

    public var label: String {
        switch self {
        case .waiting: return "Waiting"
        case .preflop: return "Preflop"
        case .flop: return "Flop"
        case .turn: return "Turn"
        case .river: return "River"
        case .showdown: return "Showdown"
        case .ritConsent: return "Run It Twice"
        }
    }

    public static func fromWire(_ raw: UInt32) -> Street {
        Street(rawValue: raw) ?? .waiting
    }
}

public enum SeatStatus: UInt32, Sendable, Equatable, Hashable, CaseIterable {
    case empty = 0
    case active = 1
    case folded = 2
    case allIn = 3
    case sittingOut = 4
    case disconnected = 5

    public static func fromWire(_ raw: UInt32) -> SeatStatus {
        SeatStatus(rawValue: raw) ?? .empty
    }
}

public enum ActionKind: UInt32, Sendable, Equatable, Hashable, CaseIterable {
    case fold = 0
    case check = 1
    case call = 2
    case bet = 3
    case raiseTo = 4
    case allIn = 5
    case postStraddle = 6

    public static func fromWire(_ raw: UInt32) -> ActionKind {
        ActionKind(rawValue: raw) ?? .fold
    }
}

public enum ShowMask: UInt32, Sendable, Equatable, Hashable, CaseIterable {
    case muck = 0
    case first = 1
    case second = 2
    case both = 3
    case custom = 4

    public static func fromWire(_ raw: UInt32) -> ShowMask {
        ShowMask(rawValue: raw) ?? .muck
    }
}

public enum ActionRejectReason: UInt32, Sendable, Equatable, Hashable, CaseIterable {
    case none = 0
    case staleTurn = 1
    case illegalAction = 2
    case invalidAmount = 3
    case notYourTurn = 4
    case tablePaused = 5

    public var label: String {
        switch self {
        case .none: return "OK"
        case .staleTurn: return "Turn expired"
        case .illegalAction: return "Illegal action"
        case .invalidAmount: return "Invalid bet amount"
        case .notYourTurn: return "Not your turn"
        case .tablePaused: return "Table is paused"
        }
    }

    public static func fromWire(_ raw: UInt32) -> ActionRejectReason {
        ActionRejectReason(rawValue: raw) ?? .none
    }
}

public enum PreActionKind: UInt32, Sendable, Equatable, Hashable, CaseIterable {
    case none = 0
    case checkOrFold = 1
    case check = 2
    case call = 3
    case callAny = 4
    case fold = 5

    public static func fromWire(_ raw: UInt32) -> PreActionKind {
        PreActionKind(rawValue: raw) ?? .none
    }
}

// MARK: - PokerCard

/// Compact 1-byte card (`0...51`) matching `crates/poker-eval/src/card.rs`:
/// `rank = raw % 13` (`0=2 .. 8=10, 9=J, 10=Q, 11=K, 12=A`)
/// `suit = raw / 13` (`0=Clubs, 1=Diamonds, 2=Hearts, 3=Spades`)
public struct PokerCard: Sendable, Equatable, Hashable, CustomStringConvertible {
    public let raw: Int

    public init(_ raw: Int) {
        self.raw = raw
    }

    public var rankIndex: Int { raw % 13 }
    public var suitIndex: Int { raw / 13 }

    public var rankText: String {
        switch rankIndex {
        case 0: return "2"
        case 1: return "3"
        case 2: return "4"
        case 3: return "5"
        case 4: return "6"
        case 5: return "7"
        case 6: return "8"
        case 7: return "9"
        case 8: return "10"
        case 9: return "J"
        case 10: return "Q"
        case 11: return "K"
        case 12: return "A"
        default: return "?"
        }
    }

    public var suitSymbol: String {
        switch suitIndex {
        case 0: return "♣"
        case 1: return "♦"
        case 2: return "♥"
        case 3: return "♠"
        default: return "?"
        }
    }

    public var isRed: Bool {
        suitIndex == 1 || suitIndex == 2
    }

    public var canonicalCode: String {
        let rankChar: String
        switch rankIndex {
        case 0: rankChar = "2"
        case 1: rankChar = "3"
        case 2: rankChar = "4"
        case 3: rankChar = "5"
        case 4: rankChar = "6"
        case 5: rankChar = "7"
        case 6: rankChar = "8"
        case 7: rankChar = "9"
        case 8: rankChar = "T"
        case 9: rankChar = "J"
        case 10: rankChar = "Q"
        case 11: rankChar = "K"
        case 12: rankChar = "A"
        default: rankChar = "?"
        }
        let suitChar: String
        switch suitIndex {
        case 0: suitChar = "c"
        case 1: suitChar = "d"
        case 2: suitChar = "h"
        case 3: suitChar = "s"
        default: suitChar = "?"
        }
        return "\(rankChar)\(suitChar)"
    }

    public var description: String {
        "\(rankText)\(suitSymbol)"
    }

    public static func fromBytes(_ data: Data) -> [PokerCard] {
        data.compactMap { byte in
            let val = Int(byte)
            return (0...51).contains(val) ? PokerCard(val) : nil
        }
    }
}

// MARK: - Client -> Server Models

public struct ClientEnvelope: Sendable, Equatable {
    public var clientMsgId: UInt64
    public var payload: ClientPayload?

    public init(clientMsgId: UInt64 = 0, payload: ClientPayload? = nil) {
        self.clientMsgId = clientMsgId
        self.payload = payload
    }
}

public enum ClientPayload: Sendable, Equatable {
    case join(JoinOrResume)
    case action(PlayerAction)
    case rit(RitResponse)
    case showCards(ShowCardsCmd)
    case rabbitHunt(RabbitHuntCmd)
    case ack(AckSeq)
    case ping(Ping)
    case floorCmd(FloorCommand)
    case chat(ChatCommand)
    case activateTimebank(ActivateTimebankCmd)
    case setPreAction(SetPreActionCmd)
    case seedCommit(SeedCommitCmd)
    case seedReveal(SeedRevealCmd)
}

public struct SeedCommitCmd: Sendable, Equatable {
    public var handId: UInt64
    public var clientCommit: Data

    public init(handId: UInt64 = 0, clientCommit: Data = Data()) {
        self.handId = handId
        self.clientCommit = clientCommit
    }
}

public struct SeedRevealCmd: Sendable, Equatable {
    public var handId: UInt64
    public var clientSecret: Data

    public init(handId: UInt64 = 0, clientSecret: Data = Data()) {
        self.handId = handId
        self.clientSecret = clientSecret
    }
}

public struct SetPreActionCmd: Sendable, Equatable {
    public var handId: UInt64
    public var kind: PreActionKind
    public var expectedBet: Int64

    public init(handId: UInt64 = 0, kind: PreActionKind = .none, expectedBet: Int64 = 0) {
        self.handId = handId
        self.kind = kind
        self.expectedBet = expectedBet
    }
}

public struct ActivateTimebankCmd: Sendable, Equatable {
    public var handId: UInt64
    public var turnToken: UInt64

    public init(handId: UInt64 = 0, turnToken: UInt64 = 0) {
        self.handId = handId
        self.turnToken = turnToken
    }
}

public struct JoinOrResume: Sendable, Equatable {
    public var tableId: String
    public var authJwt: String
    public var lastSeenServerSeq: UInt64
    public var takeOver: Bool
    public var clientProtocolVersion: UInt32

    public init(
        tableId: String = "",
        authJwt: String = "",
        lastSeenServerSeq: UInt64 = 0,
        takeOver: Bool = true,
        clientProtocolVersion: UInt32 = 1
    ) {
        self.tableId = tableId
        self.authJwt = authJwt
        self.lastSeenServerSeq = lastSeenServerSeq
        self.takeOver = takeOver
        self.clientProtocolVersion = clientProtocolVersion
    }
}

public struct PlayerAction: Sendable, Equatable {
    public var handId: UInt64
    public var turnToken: UInt64
    public var actionKind: ActionKind
    public var amount: Int64

    public init(
        handId: UInt64 = 0,
        turnToken: UInt64 = 0,
        actionKind: ActionKind = .fold,
        amount: Int64 = 0
    ) {
        self.handId = handId
        self.turnToken = turnToken
        self.actionKind = actionKind
        self.amount = amount
    }
}

public struct RitResponse: Sendable, Equatable {
    public var handId: UInt64
    public var accept: Bool

    public init(handId: UInt64 = 0, accept: Bool = false) {
        self.handId = handId
        self.accept = accept
    }
}

public struct ShowCardsCmd: Sendable, Equatable {
    public var handId: UInt64
    public var mask: ShowMask
    public var customMask: UInt32

    public init(handId: UInt64 = 0, mask: ShowMask = .muck, customMask: UInt32 = 0) {
        self.handId = handId
        self.mask = mask
        self.customMask = customMask
    }
}

public struct RabbitHuntCmd: Sendable, Equatable {
    public var handId: UInt64

    public init(handId: UInt64 = 0) {
        self.handId = handId
    }
}

public struct AckSeq: Sendable, Equatable {
    public var lastReceivedServerSeq: UInt64

    public init(lastReceivedServerSeq: UInt64 = 0) {
        self.lastReceivedServerSeq = lastReceivedServerSeq
    }
}

public struct Ping: Sendable, Equatable {
    public var clientTsMs: UInt64

    public init(clientTsMs: UInt64 = 0) {
        self.clientTsMs = clientTsMs
    }
}

public enum FloorCommand: Sendable, Equatable {
    case approveBuyIn(ApproveBuyIn)
    case pause(PauseTable)
    case bombPot(QueueBombPot)
    case kick(KickPlayer)
    case forceSitOut(ForceSitOut)
    case adjustStack(AdjustStackCmd)
}

public struct ApproveBuyIn: Sendable, Equatable {
    public var requestId: String
    public var userId: Int64
    public var amount: Int64
    public var approved: Bool

    public init(requestId: String = "", userId: Int64 = 0, amount: Int64 = 0, approved: Bool = false) {
        self.requestId = requestId
        self.userId = userId
        self.amount = amount
        self.approved = approved
    }
}

public struct PauseTable: Sendable, Equatable {
    public var paused: Bool
    public var reason: String

    public init(paused: Bool = false, reason: String = "") {
        self.paused = paused
        self.reason = reason
    }
}

public struct QueueBombPot: Sendable, Equatable {
    public var ante: Int64
    public var doubleBoard: Bool

    public init(ante: Int64 = 0, doubleBoard: Bool = false) {
        self.ante = ante
        self.doubleBoard = doubleBoard
    }
}

public struct KickPlayer: Sendable, Equatable {
    public var userId: Int64
    public var seat: Int
    public var banFromClub: Bool
    public var reason: String

    public init(userId: Int64 = 0, seat: Int = 0, banFromClub: Bool = false, reason: String = "") {
        self.userId = userId
        self.seat = seat
        self.banFromClub = banFromClub
        self.reason = reason
    }
}

public struct ForceSitOut: Sendable, Equatable {
    public var userId: Int64
    public var seat: Int

    public init(userId: Int64 = 0, seat: Int = 0) {
        self.userId = userId
        self.seat = seat
    }
}

public struct AdjustStackCmd: Sendable, Equatable {
    public var seat: Int
    public var delta: Int64
    public var reason: String

    public init(seat: Int = 0, delta: Int64 = 0, reason: String = "") {
        self.seat = seat
        self.delta = delta
        self.reason = reason
    }
}

public struct ChatCommand: Sendable, Equatable {
    public var content: ChatContent?
    public var targetSeat: Int?

    public init(content: ChatContent? = nil, targetSeat: Int? = nil) {
        self.content = content
        self.targetSeat = targetSeat
    }
}

// MARK: - Server -> Client Models

public struct ServerEnvelope: Sendable, Equatable {
    public var serverSeq: UInt64
    public var serverTimeMs: UInt64
    public var payload: ServerPayload?

    public init(serverSeq: UInt64 = 0, serverTimeMs: UInt64 = 0, payload: ServerPayload? = nil) {
        self.serverSeq = serverSeq
        self.serverTimeMs = serverTimeMs
        self.payload = payload
    }
}

public enum ServerPayload: Sendable, Equatable {
    case snapshot(TableSnapshot)
    case delta(TableDelta)
    case ack(ActionAck)
    case pong(Pong)
    case signalUpdate(SignalMapUpdate)
    case notice(SessionNotice)
    case seedCeremony(SeedCeremonyEvent)
}

public enum SeedCeremonyPhase: UInt32, Sendable, Equatable, Hashable {
    case unspecified = 0
    case commit = 1
    case reveal = 2

    public static func fromWire(_ raw: UInt32) -> SeedCeremonyPhase {
        SeedCeremonyPhase(rawValue: raw) ?? .unspecified
    }
}

public struct SeatSeedCommit: Sendable, Equatable {
    public var seat: Int
    public var clientCommit: Data

    public init(seat: Int = 0, clientCommit: Data = Data()) {
        self.seat = seat
        self.clientCommit = clientCommit
    }
}

public struct SeedCeremonyEvent: Sendable, Equatable {
    public var handId: UInt64
    public var phase: SeedCeremonyPhase
    public var serverCommit: Data
    public var clientCommits: [SeatSeedCommit]

    public init(
        handId: UInt64 = 0,
        phase: SeedCeremonyPhase = .unspecified,
        serverCommit: Data = Data(),
        clientCommits: [SeatSeedCommit] = []
    ) {
        self.handId = handId
        self.phase = phase
        self.serverCommit = serverCommit
        self.clientCommits = clientCommits
    }
}

public enum SeedCeremonyResponse: Sendable, Equatable {
    case commit(handId: UInt64, clientCommit: Data)
    case reveal(handId: UInt64, clientSecret: Data)
}

public final class SeedCeremonyResponder: @unchecked Sendable {
    private let lock = NSLock()
    private var secretsByHand: [UInt64: Data] = [:]
    private var handOrder: [UInt64] = []
    private let maxCachedHands: Int
    private let entropyGenerator: @Sendable () -> Data?

    public init(
        maxCachedHands: Int = 16,
        entropyGenerator: (@Sendable () -> Data?)? = nil
    ) {
        self.maxCachedHands = max(1, maxCachedHands)
        self.entropyGenerator = entropyGenerator ?? {
            var bytes = Data(count: 32)
            let status = bytes.withUnsafeMutableBytes { buf -> OSStatus in
                guard let base = buf.baseAddress else { return errSecAllocate }
                return SecRandomCopyBytes(kSecRandomDefault, 32, base)
            }
            guard status == errSecSuccess else { return nil }
            return bytes
        }
    }

    public func onEvent(_ event: SeedCeremonyEvent) -> SeedCeremonyResponse? {
        guard event.handId > 0 else { return nil }
        switch event.phase {
        case .commit:
            guard let secret = entropyGenerator(), secret.count == 32 else { return nil }
            let commit = Data(SHA256.hash(data: secret))
            lock.lock()
            secretsByHand[event.handId] = secret
            handOrder.removeAll { $0 == event.handId }
            handOrder.append(event.handId)
            while handOrder.count > maxCachedHands {
                let evicted = handOrder.removeFirst()
                secretsByHand.removeValue(forKey: evicted)
            }
            lock.unlock()
            return .commit(handId: event.handId, clientCommit: commit)

        case .reveal:
            lock.lock()
            let secret = secretsByHand.removeValue(forKey: event.handId)
            handOrder.removeAll { $0 == event.handId }
            lock.unlock()
            guard let secret else { return nil }
            return .reveal(handId: event.handId, clientSecret: secret)

        case .unspecified:
            return nil
        }
    }
}

public struct TableSnapshot: Sendable, Equatable {
    public var tableId: String
    public var tableName: String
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
    public var isDisconnectGrace: Bool
    public var isPaused: Bool
    public var isDoubleBoard: Bool
    public var boardA: [PokerCard]
    public var boardB: [PokerCard]
    public var pots: [PotView]
    public var seats: [SeatView]
    public var currentBet: Int64
    public var minRaiseTo: Int64
    public var waitlistUserIds: [Int64]
    public var ritOffered: Bool
    public var ritRemainingMs: Int
    public var rabbitHuntAvailable: Bool
    public var allowUtgStraddle: Bool
    public var allowMississippiStraddle: Bool
    public var viewerStraddleOptIn: Bool
    public var isAllInRunout: Bool
    public var postHandRemainingMs: Int
    public var isTimebankActive: Bool
    public var isRoe: Bool
    public var requireBuyinApproval: Bool
    public var pendingBuyinRequestCount: Int
    public var timebankChipMs: Int
    public var viewerPreAction: PreActionKind
    public var viewerPreActionAmount: Int64
    public var fairnessHash: String
    public var viewerRatholeMinBuyin: Int64
    public var viewerRatholeExpiresAtMs: Int64
    public var tableCreatedAtMs: Int64
    public var ritChoices: [RitSeatChoice]
    public var ritDecision: RitDecisionKind

    public init(
        tableId: String = "",
        tableName: String = "",
        variant: GameVariant = .nlh,
        maxSeats: Int = 6,
        smallBlind: Int64 = 0,
        bigBlind: Int64 = 0,
        ante: Int64 = 0,
        handId: UInt64 = 0,
        street: Street = .waiting,
        dealerSeat: Int = 0,
        actingSeat: Int? = nil,
        turnToken: UInt64 = 0,
        turnRemainingMs: Int = 0,
        isDisconnectGrace: Bool = false,
        isPaused: Bool = false,
        isDoubleBoard: Bool = false,
        boardA: [PokerCard] = [],
        boardB: [PokerCard] = [],
        pots: [PotView] = [],
        seats: [SeatView] = [],
        currentBet: Int64 = 0,
        minRaiseTo: Int64 = 0,
        waitlistUserIds: [Int64] = [],
        ritOffered: Bool = false,
        ritRemainingMs: Int = 0,
        rabbitHuntAvailable: Bool = false,
        allowUtgStraddle: Bool = false,
        allowMississippiStraddle: Bool = false,
        viewerStraddleOptIn: Bool = false,
        isAllInRunout: Bool = false,
        postHandRemainingMs: Int = 0,
        isTimebankActive: Bool = false,
        isRoe: Bool = false,
        requireBuyinApproval: Bool = false,
        pendingBuyinRequestCount: Int = 0,
        timebankChipMs: Int = 0,
        viewerPreAction: PreActionKind = .none,
        viewerPreActionAmount: Int64 = 0,
        fairnessHash: String = "",
        viewerRatholeMinBuyin: Int64 = 0,
        viewerRatholeExpiresAtMs: Int64 = 0,
        tableCreatedAtMs: Int64 = 0,
        ritChoices: [RitSeatChoice] = [],
        ritDecision: RitDecisionKind = .none
    ) {
        self.tableId = tableId
        self.tableName = tableName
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
        self.isDisconnectGrace = isDisconnectGrace
        self.isPaused = isPaused
        self.isDoubleBoard = isDoubleBoard
        self.boardA = boardA
        self.boardB = boardB
        self.pots = pots
        self.seats = seats
        self.currentBet = currentBet
        self.minRaiseTo = minRaiseTo
        self.waitlistUserIds = waitlistUserIds
        self.ritOffered = ritOffered
        self.ritRemainingMs = ritRemainingMs
        self.rabbitHuntAvailable = rabbitHuntAvailable
        self.allowUtgStraddle = allowUtgStraddle
        self.allowMississippiStraddle = allowMississippiStraddle
        self.viewerStraddleOptIn = viewerStraddleOptIn
        self.isAllInRunout = isAllInRunout
        self.postHandRemainingMs = postHandRemainingMs
        self.isTimebankActive = isTimebankActive
        self.isRoe = isRoe
        self.requireBuyinApproval = requireBuyinApproval
        self.pendingBuyinRequestCount = pendingBuyinRequestCount
        self.timebankChipMs = timebankChipMs
        self.viewerPreAction = viewerPreAction
        self.viewerPreActionAmount = viewerPreActionAmount
        self.fairnessHash = fairnessHash
        self.viewerRatholeMinBuyin = viewerRatholeMinBuyin
        self.viewerRatholeExpiresAtMs = viewerRatholeExpiresAtMs
        self.tableCreatedAtMs = tableCreatedAtMs
        self.ritChoices = ritChoices
        self.ritDecision = ritDecision
    }
}

public struct PotView: Sendable, Equatable {
    public var amount: Int64
    public var eligibleSeats: [Int]

    public init(amount: Int64 = 0, eligibleSeats: [Int] = []) {
        self.amount = amount
        self.eligibleSeats = eligibleSeats
    }
}

public struct SeatView: Sendable, Equatable {
    public var seat: Int
    public var userId: Int64
    public var displayName: String
    public var stack: Int64
    public var streetBet: Int64
    public var status: SeatStatus
    public var holeCards: [PokerCard]
    public var holeCardCount: Int
    public var signal: SignalQuality
    public var timebankRemainingMs: Int
    public var isStraddling: Bool
    public var avatarId: String
    public var equityBps: Int?
    public var timebankChips: Int

    public init(
        seat: Int = 0,
        userId: Int64 = 0,
        displayName: String = "",
        stack: Int64 = 0,
        streetBet: Int64 = 0,
        status: SeatStatus = .empty,
        holeCards: [PokerCard] = [],
        holeCardCount: Int = 0,
        signal: SignalQuality = .good,
        timebankRemainingMs: Int = 0,
        isStraddling: Bool = false,
        avatarId: String = "",
        equityBps: Int? = nil,
        timebankChips: Int = 0
    ) {
        self.seat = seat
        self.userId = userId
        self.displayName = displayName
        self.stack = stack
        self.streetBet = streetBet
        self.status = status
        self.holeCards = holeCards
        self.holeCardCount = holeCardCount
        self.signal = signal
        self.timebankRemainingMs = timebankRemainingMs
        self.isStraddling = isStraddling
        self.avatarId = avatarId
        self.equityBps = equityBps
        self.timebankChips = timebankChips
    }
}

public struct TableDelta: Sendable, Equatable {
    public var handId: UInt64
    public var kind: TableDeltaKind?

    public init(handId: UInt64 = 0, kind: TableDeltaKind? = nil) {
        self.handId = handId
        self.kind = kind
    }
}

public enum TableDeltaKind: Sendable, Equatable {
    case action(ActionApplied)
    case deal(DealEvent)
    case ritOffer(RitOfferEvent)
    case award(DoubleBoardAwardEvent)
    case rabbitHunt(RabbitHuntEvent)
    case chat(ChatEvent)
}

public struct ActionApplied: Sendable, Equatable {
    public var seat: Int
    public var actionKind: ActionKind
    public var amount: Int64
    public var newStack: Int64
    public var potTotal: Int64
    public var nextActorSeat: Int?
    public var turnRemainingMs: Int
    public var isAutoAction: Bool

    public init(
        seat: Int = 0,
        actionKind: ActionKind = .fold,
        amount: Int64 = 0,
        newStack: Int64 = 0,
        potTotal: Int64 = 0,
        nextActorSeat: Int? = nil,
        turnRemainingMs: Int = 0,
        isAutoAction: Bool = false
    ) {
        self.seat = seat
        self.actionKind = actionKind
        self.amount = amount
        self.newStack = newStack
        self.potTotal = potTotal
        self.nextActorSeat = nextActorSeat
        self.turnRemainingMs = turnRemainingMs
        self.isAutoAction = isAutoAction
    }
}

public struct DealEvent: Sendable, Equatable {
    public var street: Street
    public var boardACards: [PokerCard]
    public var boardBCards: [PokerCard]
    public var viewerHoleCards: [PokerCard]
    public var dealerSeat: Int
    public var nextActorSeat: Int?
    public var turnRemainingMs: Int
    public var turnToken: UInt64
    public var isBombPot: Bool
    public var isDoubleBoard: Bool
    public var potTotal: Int64
    public var fairnessHash: String

    public init(
        street: Street = .preflop,
        boardACards: [PokerCard] = [],
        boardBCards: [PokerCard] = [],
        viewerHoleCards: [PokerCard] = [],
        dealerSeat: Int = 0,
        nextActorSeat: Int? = nil,
        turnRemainingMs: Int = 0,
        turnToken: UInt64 = 0,
        isBombPot: Bool = false,
        isDoubleBoard: Bool = false,
        potTotal: Int64 = 0,
        fairnessHash: String = ""
    ) {
        self.street = street
        self.boardACards = boardACards
        self.boardBCards = boardBCards
        self.viewerHoleCards = viewerHoleCards
        self.dealerSeat = dealerSeat
        self.nextActorSeat = nextActorSeat
        self.turnRemainingMs = turnRemainingMs
        self.turnToken = turnToken
        self.isBombPot = isBombPot
        self.isDoubleBoard = isDoubleBoard
        self.potTotal = potTotal
        self.fairnessHash = fairnessHash
    }
}

public enum RitChoiceKind: Int, Sendable, Equatable {
    case pending = 0
    case twice = 1
    case once = 2

    public static func fromWire(_ raw: UInt32) -> RitChoiceKind {
        RitChoiceKind(rawValue: Int(raw)) ?? .pending
    }
}

public enum RitDecisionKind: Int, Sendable, Equatable {
    case none = 0
    case once = 1
    case twice = 2

    public static func fromWire(_ raw: UInt32) -> RitDecisionKind {
        RitDecisionKind(rawValue: Int(raw)) ?? .none
    }
}

public struct RitSeatChoice: Sendable, Equatable {
    public var seat: Int
    public var choice: RitChoiceKind

    public init(seat: Int = 0, choice: RitChoiceKind = .pending) {
        self.seat = seat
        self.choice = choice
    }
}

public struct RitOfferEvent: Sendable, Equatable {
    public var timeoutMs: Int
    public var eligibleSeats: [Int]
    public var isResolved: Bool
    public var accepted: Bool
    public var choices: [RitSeatChoice]

    public init(
        timeoutMs: Int = 0,
        eligibleSeats: [Int] = [],
        isResolved: Bool = false,
        accepted: Bool = false,
        choices: [RitSeatChoice] = []
    ) {
        self.timeoutMs = timeoutMs
        self.eligibleSeats = eligibleSeats
        self.isResolved = isResolved
        self.accepted = accepted
        self.choices = choices
    }
}

public struct DoubleBoardAwardEvent: Sendable, Equatable {
    public var awards: [BoardPotAward]
    public var revealedHands: [RevealedHand]
    public var postHandTimeoutMs: Int

    public init(
        awards: [BoardPotAward] = [],
        revealedHands: [RevealedHand] = [],
        postHandTimeoutMs: Int = 0
    ) {
        self.awards = awards
        self.revealedHands = revealedHands
        self.postHandTimeoutMs = postHandTimeoutMs
    }
}

public struct BoardPotAward: Sendable, Equatable {
    public var boardIndex: Int
    public var potIndex: Int
    public var winnerSeats: [Int]
    public var amountEach: Int64
    public var oddChipSeat: Int?
    public var handDescription: String
    public var winningCards: [PokerCard]

    public init(
        boardIndex: Int = 0,
        potIndex: Int = 0,
        winnerSeats: [Int] = [],
        amountEach: Int64 = 0,
        oddChipSeat: Int? = nil,
        handDescription: String = "",
        winningCards: [PokerCard] = []
    ) {
        self.boardIndex = boardIndex
        self.potIndex = potIndex
        self.winnerSeats = winnerSeats
        self.amountEach = amountEach
        self.oddChipSeat = oddChipSeat
        self.handDescription = handDescription
        self.winningCards = winningCards
    }
}

public struct RevealedHand: Sendable, Equatable {
    public var seat: Int
    public var cards: [PokerCard]

    public init(seat: Int = 0, cards: [PokerCard] = []) {
        self.seat = seat
        self.cards = cards
    }
}

public struct RabbitHuntEvent: Sendable, Equatable {
    public var fromStreet: Street
    public var cards: [PokerCard]
    public var notDealt: Bool
    public var requestedBySeat: Int

    public init(
        fromStreet: Street = .waiting,
        cards: [PokerCard] = [],
        notDealt: Bool = false,
        requestedBySeat: Int = 0
    ) {
        self.fromStreet = fromStreet
        self.cards = cards
        self.notDealt = notDealt
        self.requestedBySeat = requestedBySeat
    }
}

public enum ChatContent: Sendable, Equatable {
    case text(String)
    case presetReaction(Int)
}

public struct ChatEvent: Sendable, Equatable {
    public var senderSeat: Int
    public var senderUserId: Int64
    public var senderName: String
    public var content: ChatContent?

    public init(
        senderSeat: Int = 0,
        senderUserId: Int64 = 0,
        senderName: String = "",
        content: ChatContent? = nil
    ) {
        self.senderSeat = senderSeat
        self.senderUserId = senderUserId
        self.senderName = senderName
        self.content = content
    }
}

public struct ActionAck: Sendable, Equatable {
    public var clientMsgId: UInt64
    public var handId: UInt64
    public var turnToken: UInt64
    public var accepted: Bool
    public var duplicate: Bool
    public var reason: ActionRejectReason

    public init(
        clientMsgId: UInt64 = 0,
        handId: UInt64 = 0,
        turnToken: UInt64 = 0,
        accepted: Bool = false,
        duplicate: Bool = false,
        reason: ActionRejectReason = .none
    ) {
        self.clientMsgId = clientMsgId
        self.handId = handId
        self.turnToken = turnToken
        self.accepted = accepted
        self.duplicate = duplicate
        self.reason = reason
    }
}

public struct Pong: Sendable, Equatable {
    public var clientTsMs: UInt64
    public var serverTsMs: UInt64

    public init(clientTsMs: UInt64 = 0, serverTsMs: UInt64 = 0) {
        self.clientTsMs = clientTsMs
        self.serverTsMs = serverTsMs
    }
}

public struct SignalMapUpdate: Sendable, Equatable {
    public var entries: [SeatSignal]

    public init(entries: [SeatSignal] = []) {
        self.entries = entries
    }
}

public struct SeatSignal: Sendable, Equatable {
    public var seat: Int
    public var quality: SignalQuality
    public var rttMs: Int

    public init(seat: Int = 0, quality: SignalQuality = .good, rttMs: Int = 0) {
        self.seat = seat
        self.quality = quality
        self.rttMs = rttMs
    }
}

public enum SessionNotice: Sendable, Equatable {
    case lowCredits(remainingMinutes: Int, balanceCentiCredits: Int64)
    case takenOverByNewDevice(message: String)
    case needsSnapshotResync(expectedSeq: UInt64)
    case tablePaused(reason: String, zeroBalance: Bool)
    case moderation(message: String)
}
