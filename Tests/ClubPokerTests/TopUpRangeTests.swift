import XCTest
@testable import ClubPokerCore

final class TopUpRangeTests: XCTestCase {

    func testReturnsNullWhenAtOrAboveMaxBuyin() {
        XCTAssertNil(computeTopUpRange(currentStack: 2000, maxBuyin: 2000, bigBlind: 20))
        XCTAssertNil(computeTopUpRange(currentStack: 2500, maxBuyin: 2000, bigBlind: 20))
    }

    func testComputesValidRangeForPartialTopUp() {
        let range = computeTopUpRange(currentStack: 1200, maxBuyin: 2000, bigBlind: 20)
        XCTAssertNotNil(range)
        XCTAssertEqual(20, range?.minAdd)
        XCTAssertEqual(800, range?.maxAdd)
        XCTAssertEqual(200, range?.quarterAdd)
        XCTAssertEqual(400, range?.halfAdd)
    }

    func testClampsMinAddWhenRemainingRoomIsSmallerThanBigBlind() {
        let range = computeTopUpRange(currentStack: 1990, maxBuyin: 2000, bigBlind: 20)
        XCTAssertNotNil(range)
        XCTAssertEqual(10, range?.minAdd)
        XCTAssertEqual(10, range?.maxAdd)
    }

    func testComputesFullRebuyRangeWhenBusted() {
        let range = computeTopUpRange(currentStack: 0, maxBuyin: 2000, bigBlind: 20)
        XCTAssertNotNil(range)
        XCTAssertEqual(20, range?.minAdd)
        XCTAssertEqual(2000, range?.maxAdd)
        XCTAssertEqual(500, range?.quarterAdd)
        XCTAssertEqual(1000, range?.halfAdd)
    }
}
