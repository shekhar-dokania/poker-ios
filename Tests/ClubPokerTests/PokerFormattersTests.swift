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
        XCTAssertEqual(["Min", "1/2", "3/4", "Pot"], ploPre.map(\.label))
        XCTAssertEqual([40, 45, 57, 70], ploPre.map(\.amount))
    }

    func testFormatAutoTableName() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        let morningDate = cal.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 0, minute: 43))!
        let eveningDate = cal.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 20, minute: 15))!

        XCTAssertEqual(
            "Saturday Night Hold'em",
            formatAutoTableName(variant: "NLH", smallBlind: 10, bigBlind: 20, date: morningDate)
        )
        XCTAssertEqual(
            "Saturday Evening Omaha",
            formatAutoTableName(variant: "plo4", smallBlind: 25, bigBlind: 50, date: eveningDate)
        )
        XCTAssertEqual(
            "Saturday Night Mixed",
            formatAutoTableName(variant: "ROE", smallBlind: 10, bigBlind: 20, date: morningDate)
        )
    }

    func testFairDealCopyProducesLaymanFriendlyCopyAndProtectsQuickSeat() {
        XCTAssertEqual("Fair Deal Protection", FairDealCopy.liveHeaderTitle(nil))
        XCTAssertEqual(
            ["Multi-Player Shuffle", "Board Sealed Pre-Flop", "Mucked Cards Private"],
            FairDealCopy.liveStatusPills(nil)
        )

        let betweenHands = FairDealLiveHandContext(
            handId: 0,
            fairnessHash: "",
            isQuickSeat: false,
            heroParticipatedInShuffle: false,
            contributorCount: 0,
            serverSeedCommitHex: "",
            heroClientCommitHex: ""
        )
        XCTAssertEqual("Fair Deal Protection", FairDealCopy.liveHeaderTitle(betweenHands))
        XCTAssertEqual(3, FairDealCopy.liveStatusPills(betweenHands).count)

        let privateCtx = FairDealLiveHandContext(
            handId: 42,
            fairnessHash: "abc123",
            isQuickSeat: false,
            heroParticipatedInShuffle: true,
            contributorCount: 3,
            serverSeedCommitHex: "srv",
            heroClientCommitHex: "cli"
        )
        XCTAssertEqual("Hand #42 is Sealed", FairDealCopy.liveHeaderTitle(privateCtx))
        XCTAssertEqual(
            ["Board Locked Pre-Flop", "Your Device + 2 Players Cut the Deck"],
            FairDealCopy.liveStatusPills(privateCtx)
        )

        let quickCtx = FairDealLiveHandContext(
            handId: 42,
            fairnessHash: "abc123",
            isQuickSeat: true,
            heroParticipatedInShuffle: true,
            contributorCount: 1,
            serverSeedCommitHex: "srv",
            heroClientCommitHex: "cli"
        )
        XCTAssertEqual(
            ["Board Locked Pre-Flop", "Your Device Cut the Deck"],
            FairDealCopy.liveStatusPills(quickCtx)
        )

        XCTAssertEqual("Fair Deal Verified ✓", FairDealCopy.replayHeadline(verified: true))
        XCTAssertEqual("Verification Failed", FairDealCopy.replayHeadline(verified: false))
        XCTAssertEqual(
            "Community cards matched pre-flop seal • 3 players helped cut the deck",
            FairDealCopy.replaySubtitle(verified: true, hasRunoutProof: true, hasSeedProof: true, verifiedContributors: 3, failureReason: nil)
        )
        XCTAssertEqual(
            "Community cards matched pre-flop seal • Deck shuffle verified",
            FairDealCopy.replaySubtitle(verified: true, hasRunoutProof: true, hasSeedProof: true, verifiedContributors: 1, failureReason: nil)
        )
        XCTAssertEqual(
            "Hash mismatch",
            FairDealCopy.replaySubtitle(verified: false, hasRunoutProof: true, hasSeedProof: true, verifiedContributors: 2, failureReason: "Hash mismatch")
        )
        let checklist = FairDealCopy.replayChecklist(runoutVerified: true, hasRunoutProof: true, seedVerified: true, hasSeedProof: true, verifiedContributors: 3)
        XCTAssertEqual(3, checklist.count)
        XCTAssertEqual("Deck cut by 3 players & dealer", checklist[0].label)
        XCTAssertTrue(checklist[0].ok)
        XCTAssertEqual("Flop, Turn & River matched the pre-flop seal", checklist[1].label)
        XCTAssertEqual("Folded & mucked cards stayed private", checklist[2].label)
    }

    func testBillingErrorFormatting() {
        let friendly = "You don't have enough hosting credits. Top up your wallet to join or launch a table."
        XCTAssertEqual(
            friendly,
            formatUserFriendlyError(
                "InsufficientCredits { required: 100, available: 0 }",
                statusCode: 402,
                errorCode: "billing_error"
            )
        )
        XCTAssertEqual(
            friendly,
            formatUserFriendlyError(
                "not enough",
                statusCode: 402,
                errorCode: "insufficient_credits"
            )
        )
        XCTAssertEqual(
            friendly,
            formatUserFriendlyError(
                "InsufficientCredits { required: 100, available: 0 }",
                statusCode: 402
            )
        )
        XCTAssertEqual(
            "Quick Seat tables are temporarily full. Please try again shortly.",
            formatUserFriendlyError(
                "Quick Seat tables are temporarily full. Please try again shortly.",
                statusCode: 402,
                errorCode: "billing_error"
            )
        )
    }
}
