import XCTest
@testable import ClubPokerCore

final class PokerFormattersTests: XCTestCase {

    func testFormatsChipsAndBigBlindsCleanly() {
        XCTAssertEqual("970", formatChipAmount(chips: 970, bigBlind: 20, displayInBigBlinds: false))
        XCTAssertEqual("48.5 BB", formatChipAmount(chips: 970, bigBlind: 20, displayInBigBlinds: true))
        XCTAssertEqual("50 BB", formatChipAmount(chips: 1000, bigBlind: 20, displayInBigBlinds: true))
    }

    func testPreflopPresetsUseRaiseMultipliersAndPostflopUsesPotFractions() {
        let pre = computeBetSizingPresets(
            street: .preflop,
            currentBet: 20,
            potTotal: 30,
            bigBlind: 20,
            minRaise: 40,
            maxTotal: 1000
        )
        XCTAssertEqual(["2.2x", "2.5x", "3x", "All-In"], pre.map(\.label))
        XCTAssertEqual([44, 50, 60, 1000], pre.map(\.amount))

        let post = computeBetSizingPresets(
            street: .flop,
            currentBet: 0,
            potTotal: 120,
            bigBlind: 20,
            minRaise: 20,
            maxTotal: 1000
        )
        XCTAssertEqual(["1/3", "1/2", "3/4", "Pot", "All-In"], post.map(\.label))
        XCTAssertEqual([40, 60, 90, 120, 1000], post.map(\.amount))
    }

    func testPloCapsMaxLegalBetToPotLimitAndOmitsIllegalAllIn() {
        XCTAssertEqual(
            70,
            computePloMaxStreetBet(currentBet: 20, playerStreetBet: 0, totalPotIncludingStreetBets: 30)
        )
        XCTAssertEqual(
            70,
            computeMaxLegalStreetBet(
                variant: .plo4,
                currentBet: 20,
                playerStreetBet: 0,
                heroStack: 2000,
                potTotal: 30
            )
        )
        XCTAssertEqual(
            2000,
            computeMaxLegalStreetBet(
                variant: .nlh,
                currentBet: 20,
                playerStreetBet: 0,
                heroStack: 2000,
                potTotal: 30
            )
        )

        let ploPost = computeBetSizingPresets(
            street: .flop,
            currentBet: 0,
            potTotal: 120,
            bigBlind: 20,
            minRaise: 20,
            maxTotal: 120,
            allowAllIn: false
        )
        XCTAssertFalse(ploPost.contains { $0.label == "All-In" })
        XCTAssertEqual(["1/3", "1/2", "3/4", "Pot"], ploPost.map(\.label))
        XCTAssertEqual([40, 60, 90, 120], ploPost.map(\.amount))

        let ploPre = computeBetSizingPresets(
            street: .preflop,
            currentBet: 20,
            potTotal: 30,
            bigBlind: 20,
            minRaise: 40,
            maxTotal: 70,
            allowAllIn: false,
            variant: .plo4,
            playerStreetBet: 0
        )
        XCTAssertFalse(ploPre.contains { $0.label == "All-In" })
        XCTAssertEqual(["1/3", "1/2", "3/4", "Pot"], ploPre.map(\.label))
        XCTAssertEqual([40, 45, 57, 70], ploPre.map(\.amount))
    }
}
