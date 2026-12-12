import Foundation

public struct TopUpRange: Sendable, Equatable {
    public let minAdd: Int64
    public let maxAdd: Int64
    public let quarterAdd: Int64
    public let halfAdd: Int64

    public init(minAdd: Int64, maxAdd: Int64, quarterAdd: Int64, halfAdd: Int64) {
        self.minAdd = minAdd
        self.maxAdd = maxAdd
        self.quarterAdd = quarterAdd
        self.halfAdd = halfAdd
    }
}

public func computeTopUpRange(
    currentStack: Int64,
    maxBuyin: Int64,
    bigBlind: Int64
) -> TopUpRange? {
    guard maxBuyin > 0 else { return nil }
    let maxAdd = max(0, maxBuyin - currentStack)
    if maxAdd <= 0 { return nil }
    let safeBb = max(1, bigBlind)
    let minAdd = max(1, min(safeBb, maxAdd))
    let quarterAdd = min(maxAdd, max(minAdd, maxAdd / 4))
    let halfAdd = min(maxAdd, max(minAdd, maxAdd / 2))
    return TopUpRange(
        minAdd: minAdd,
        maxAdd: maxAdd,
        quarterAdd: quarterAdd,
        halfAdd: halfAdd
    )
}
