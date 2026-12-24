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

        public init(
            isHeroTurn: Bool,
            promptText: String,
            potChips: Int64,
            heroStack: Int64,
            turnDeadline: Date?,
            handNumber: Int64
        ) {
            self.isHeroTurn = isHeroTurn
            self.promptText = promptText
            self.potChips = potChips
            self.heroStack = heroStack
            self.turnDeadline = turnDeadline
            self.handNumber = handNumber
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
