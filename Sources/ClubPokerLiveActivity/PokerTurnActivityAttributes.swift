#if canImport(ActivityKit)
import ActivityKit
import Foundation

public struct PokerTurnActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public var isHeroTurn: Bool
        public var promptText: String
        public var potChips: Int64
        public var heroStack: Int64
        public var turnDeadline: Date?
        public var handNumber: Int64
        public var holeCards: [String]
        public var holeCardCount: Int
        public var boardCards: [String]
        public var isDoubleBoard: Bool
        public var fourColorDeck: Bool

        public init(
            isHeroTurn: Bool,
            promptText: String,
            potChips: Int64,
            heroStack: Int64,
            turnDeadline: Date?,
            handNumber: Int64,
            holeCards: [String] = [],
            holeCardCount: Int = 0,
            boardCards: [String] = [],
            isDoubleBoard: Bool = false,
            fourColorDeck: Bool = true
        ) {
            self.isHeroTurn = isHeroTurn
            self.promptText = promptText
            self.potChips = potChips
            self.heroStack = heroStack
            self.turnDeadline = turnDeadline
            self.handNumber = handNumber
            self.holeCards = holeCards
            self.holeCardCount = holeCardCount
            self.boardCards = boardCards
            self.isDoubleBoard = isDoubleBoard
            self.fourColorDeck = fourColorDeck
        }
    }

    public var tableId: Int64
    public var tableName: String
    public var blindsLabel: String

    public init(tableId: Int64, tableName: String, blindsLabel: String) {
        self.tableId = tableId
        self.tableName = tableName
        self.blindsLabel = blindsLabel
    }
}
#endif
