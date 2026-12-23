import Foundation

public struct ReplaySeatState: Sendable, Equatable {
    public var seat: Int
    public var displayName: String
    public var userId: Int64?
    public var stack: Int64
    public var streetBet: Int64
    public var folded: Bool
    public var holeCards: [PokerCard?]
    public var actionLabel: String?
    public var wonAmount: Int64
    public var showdownCategory: String?

    public init(
        seat: Int,
        displayName: String,
        userId: Int64?,
        stack: Int64,
        streetBet: Int64,
        folded: Bool,
        holeCards: [PokerCard?],
        actionLabel: String?,
        wonAmount: Int64,
        showdownCategory: String?
    ) {
        self.seat = seat
        self.displayName = displayName
        self.userId = userId
        self.stack = stack
        self.streetBet = streetBet
        self.folded = folded
        self.holeCards = holeCards
        self.actionLabel = actionLabel
        self.wonAmount = wonAmount
        self.showdownCategory = showdownCategory
    }
}

public struct ReplayFrame: Sendable, Equatable {
    public var streetLabel: String
    public var caption: String
    public var potTotal: Int64
    public var boardA: [PokerCard?]
    public var boardB: [PokerCard?]
    public var rabbitHunt: [PokerCard]
    public var seats: [Int: ReplaySeatState]
    public var actingSeat: Int?

    public var hasBoardB: Bool {
        boardB.contains { $0 != nil }
    }

    public init(
        streetLabel: String,
        caption: String,
        potTotal: Int64,
        boardA: [PokerCard?],
        boardB: [PokerCard?],
        rabbitHunt: [PokerCard],
        seats: [Int: ReplaySeatState],
        actingSeat: Int?
    ) {
        self.streetLabel = streetLabel
        self.caption = caption
        self.potTotal = potTotal
        self.boardA = boardA
        self.boardB = boardB
        self.rabbitHunt = rabbitHunt
        self.seats = seats
        self.actingSeat = actingSeat
    }
}

public typealias HandReplayFrameState = ReplayFrame

public struct ReplayBlindSeats: Sendable, Equatable {
    public let sbSeat: Int?
    public let bbSeat: Int?
    public let straddleSeat: Int?

    public init(sbSeat: Int?, bbSeat: Int?, straddleSeat: Int?) {
        self.sbSeat = sbSeat
        self.bbSeat = bbSeat
        self.straddleSeat = straddleSeat
    }
}

public func computeReplayBlindSeats(_ replay: HandReplayView) -> ReplayBlindSeats {
    let sb = replay.timeline.first(where: { $0.kind == "post_sb" })?.seat
    let bb = replay.timeline.first(where: { $0.kind == "post_bb" })?.seat
    let str = replay.timeline.first(where: { $0.kind == "straddle" })?.seat
    return ReplayBlindSeats(sbSeat: sb, bbSeat: bb, straddleSeat: str)
}

public func placeBoardCardsByStreet(
    slots: inout [PokerCard?],
    street: String,
    cards: [PokerCard]
) {
    let startIdx: Int
    switch street.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
    case "flop": startIdx = 0
    case "turn": startIdx = 3
    case "river": startIdx = 4
    default: startIdx = -1
    }

    if startIdx >= 0 {
        for (offset, card) in cards.enumerated() {
            let idx = startIdx + offset
            if idx >= 0 && idx < min(5, slots.count) {
                slots[idx] = card
            }
        }
    } else {
        for card in cards {
            if let nextEmpty = slots.prefix(5).firstIndex(where: { $0 == nil }) {
                slots[nextEmpty] = card
            }
        }
    }
}

public func computeReplayFrame(_ replay: HandReplayView, stepCount: Int) -> ReplayFrame {
    var seats: [Int: ReplaySeatState] = [:]
    for p in replay.participants {
        let cards: [PokerCard?] = p.holeCards.map { raw in
            guard let r = raw, (0...51).contains(r) else { return nil }
            return PokerCard(r)
        }
        let cleanName = p.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        seats[p.seat] = ReplaySeatState(
            seat: p.seat,
            displayName: cleanName.isEmpty ? "Seat \(p.seat + 1)" : p.displayName,
            userId: p.userId,
            stack: p.startingStack,
            streetBet: 0,
            folded: false,
            holeCards: cards,
            actionLabel: nil,
            wonAmount: 0,
            showdownCategory: nil
        )
    }

    var potTotal: Int64 = 0
    var boardA: [PokerCard?] = Array(repeating: nil, count: 5)
    var boardB: [PokerCard?] = Array(repeating: nil, count: 5)
    var rabbitHunt: [PokerCard] = []
    var currentStreet = "Preflop"
    var caption = "Hand Dealt"
    var actingSeat: Int?
    let isDualBoard = !(replay.boardB?.isEmpty ?? true)

    let limit = min(replay.timeline.count, max(0, stepCount))
    for idx in 0..<limit {
        let ev = replay.timeline[idx]
        let trimmedStreet = ev.street.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedStreet.isEmpty && ev.street != currentStreet {
            currentStreet = ev.street
            for k in Array(seats.keys) {
                seats[k]?.streetBet = 0
                seats[k]?.actionLabel = nil
            }
        }
        actingSeat = ev.seat
        let seatNum = ev.seat

        switch ev.kind {
        case "post_sb", "post_bb", "post_ante", "straddle", "bomb_ante", "bet", "call":
            if let seatNum, var cur = seats[seatNum] {
                let paid = min(ev.amount, cur.stack)
                potTotal += paid
                cur.stack = max(0, cur.stack - paid)
                cur.streetBet += paid
                cur.actionLabel = ev.label
                seats[seatNum] = cur
                caption = "\(cur.displayName): \(ev.label)"
            }
        case "raise_to":
            if let seatNum, var cur = seats[seatNum] {
                let delta = min(cur.stack, max(0, ev.amount - cur.streetBet))
                potTotal += delta
                cur.stack = max(0, cur.stack - delta)
                cur.streetBet += delta
                cur.actionLabel = ev.label
                seats[seatNum] = cur
                caption = "\(cur.displayName): \(ev.label)"
            }
        case "check":
            if let seatNum, var cur = seats[seatNum] {
                cur.actionLabel = ev.label
                seats[seatNum] = cur
                caption = "\(cur.displayName): \(ev.label)"
            }
        case "fold":
            if let seatNum, var cur = seats[seatNum] {
                cur.folded = true
                cur.actionLabel = ev.label
                seats[seatNum] = cur
                caption = "\(cur.displayName): \(ev.label)"
            }
        case "board_dealt":
            let dealt = ev.cards.filter { (0...51).contains($0) }.map { PokerCard($0) }
            if ev.boardIndex == 1 {
                placeBoardCardsByStreet(slots: &boardB, street: ev.street, cards: dealt)
                caption = "Run 2 \(ev.street) dealt"
            } else {
                placeBoardCardsByStreet(slots: &boardA, street: ev.street, cards: dealt)
                caption = isDualBoard ? "Run 1 \(ev.street) dealt" : "\(ev.street) dealt"
            }
            for k in Array(seats.keys) {
                seats[k]?.streetBet = 0
                seats[k]?.actionLabel = nil
            }
        case "showdown":
            for k in Array(seats.keys) {
                seats[k]?.streetBet = 0
                seats[k]?.actionLabel = nil
            }
            if let seatNum, var cur = seats[seatNum] {
                let desc = ev.category ?? ev.label
                cur.showdownCategory = desc
                seats[seatNum] = cur
                caption = "\(cur.displayName): \(desc)"
            }
        case "pot_award":
            for k in Array(seats.keys) {
                seats[k]?.streetBet = 0
                seats[k]?.actionLabel = nil
            }
            if let seatNum, var cur = seats[seatNum] {
                cur.stack += ev.amount
                cur.wonAmount += ev.amount
                cur.actionLabel = nil
                seats[seatNum] = cur
                potTotal = max(0, potTotal - ev.amount)
                caption = "\(cur.displayName) won \(ev.amount)"
            }
        case "rabbit_hunt":
            rabbitHunt = ev.cards.filter { (0...51).contains($0) }.map { PokerCard($0) }
            caption = "Rabbit Hunt revealed"
        default:
            break
        }
    }

    return ReplayFrame(
        streetLabel: currentStreet,
        caption: caption,
        potTotal: potTotal,
        boardA: boardA,
        boardB: boardB,
        rabbitHunt: rabbitHunt,
        seats: seats,
        actingSeat: actingSeat
    )
}
