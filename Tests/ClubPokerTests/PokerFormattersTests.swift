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
            maxTotal: 1000,
            smallBlind: 10
        )
        XCTAssertEqual(["2x", "2.5x", "3x", "All-In"], pre.map(\.label))
        XCTAssertEqual([40, 50, 60, 1000], pre.map(\.amount))

        let post = computeBetSizingPresets(
            street: .flop,
            currentBet: 0,
            potTotal: 120,
            bigBlind: 20,
            minRaise: 20,
            maxTotal: 1000,
            smallBlind: 10
        )
        XCTAssertEqual(["1/3", "1/2", "3/4", "Pot", "All-In"], post.map(\.label))
        XCTAssertEqual([40, 60, 90, 120, 1000], post.map(\.amount))

        let post100 = computeBetSizingPresets(
            street: .flop,
            currentBet: 0,
            potTotal: 100,
            bigBlind: 20,
            minRaise: 20,
            maxTotal: 1000,
            smallBlind: 10
        )
        XCTAssertEqual([30, 50, 80, 100, 1000], post100.map(\.amount))

        let pre12 = computeBetSizingPresets(
            street: .preflop,
            currentBet: 2,
            potTotal: 3,
            bigBlind: 2,
            minRaise: 4,
            maxTotal: 200,
            smallBlind: 1
        )
        XCTAssertEqual(["2x", "2.5x", "3x", "All-In"], pre12.map(\.label))
        XCTAssertEqual([4, 5, 6, 200], pre12.map(\.amount))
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
            playerStreetBet: 0,
            smallBlind: 10
        )
        XCTAssertFalse(ploPre.contains { $0.label == "All-In" })
        XCTAssertEqual(["Min", "1/2", "3/4", "Pot"], ploPre.map(\.label))
        XCTAssertEqual([40, 50, 60, 70], ploPre.map(\.amount))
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

    func testPlo5PotLimitPresetsReadableNameAndHandEvaluator() {
        XCTAssertEqual(
            70,
            computeMaxLegalStreetBet(
                variant: .plo5,
                currentBet: 20,
                playerStreetBet: 0,
                heroStack: 2000,
                potTotal: 30
            )
        )
        let plo5Pre = computeBetSizingPresets(
            street: .preflop,
            currentBet: 20,
            potTotal: 30,
            bigBlind: 20,
            minRaise: 40,
            maxTotal: 70,
            allowAllIn: false,
            variant: .plo5,
            playerStreetBet: 0,
            smallBlind: 10
        )
        XCTAssertFalse(plo5Pre.contains { $0.label == "All-In" })
        XCTAssertEqual(["Min", "1/2", "3/4", "Pot"], plo5Pre.map(\.label))
        XCTAssertEqual([40, 50, 60, 70], plo5Pre.map(\.amount))

        XCTAssertEqual("5-Card Omaha", formatReadableVariantName("PLO5"))
        XCTAssertEqual("5-Card Omaha", formatReadableVariantName("plo5"))

        // Preflop: 3 Aces in 5-card hand still evaluates as Pocket Aces, unpaired evaluates highest rank
        let tripsHole = [PokerCard(51), PokerCard(38), PokerCard(25), PokerCard(11), PokerCard(23)] // As Ah Ad Kc Qd
        XCTAssertEqual("Pocket Aces", PokerHandEvaluator.evaluateLabel(holeCards: tripsHole, boardA: [], variant: .plo5))
        let unpairedHole = [PokerCard(51), PokerCard(37), PokerCard(23), PokerCard(9), PokerCard(7)] // As Kh Qd Jc 9c
        XCTAssertEqual("Ace High", PokerHandEvaluator.evaluateLabel(holeCards: unpairedHole, boardA: [], variant: .plo5))

        // Postflop exact 2-of-5 + 3-of-5: 4 spades in hand + 2 spades on board cannot make a flush
        let fourSpadesHole = [PokerCard(51), PokerCard(50), PokerCard(49), PokerCard(48), PokerCard(12)] // As Ks Qs Js Ac
        let twoSpadeBoard = [PokerCard(47), PokerCard(46), PokerCard(13), PokerCard(27), PokerCard(2)] // Ts 9s 2d 3h 4c
        let noFlushLabel = PokerHandEvaluator.evaluateLabel(holeCards: fourSpadesHole, boardA: twoSpadeBoard, variant: .plo5) ?? ""
        XCTAssertFalse(noFlushLabel.localizedCaseInsensitiveContains("Flush"), "Got unexpected flush: \(noFlushLabel)")

        // Postflop exact 2-of-5 + 3-of-5: 2 spades in hand + 3 spades on board makes Ace-high flush
        let twoSpadesHole = [PokerCard(51), PokerCard(50), PokerCard(36), PokerCard(22), PokerCard(8)] // As Ks Qh Jd Tc
        let threeSpadeBoard = [PokerCard(39), PokerCard(40), PokerCard(41), PokerCard(29), PokerCard(3)] // 2s 3s 4s 5h 5c
        XCTAssertEqual(
            "Ace-High Flush",
            PokerHandEvaluator.evaluateLabel(holeCards: twoSpadesHole, boardA: threeSpadeBoard, variant: .plo5)
        )

        // Bomb Pot on NLH table (variant: .nlh with 4 hole cards) & 5-card fallback must still enforce strict 2-hole Omaha rule
        let fourSpadesBombPot = [PokerCard(51), PokerCard(50), PokerCard(49), PokerCard(48)] // As Ks Qs Js
        let bombBoardA = [PokerCard(47), PokerCard(13), PokerCard(27), PokerCard(2), PokerCard(16)] // Ts 2d 3h 4c 5d (only 1 spade on board!)
        let bombEval = PokerHandEvaluator.evaluateLabel(
            holeCards: fourSpadesBombPot,
            boardA: bombBoardA,
            variant: .nlh
        ) ?? ""
        XCTAssertFalse(bombEval.localizedCaseInsensitiveContains("Flush"), "4-card NLH bomb pot must enforce Omaha 2-hole rule: \(bombEval)")

        // Preflop trips in 4/5-card hand with .nlh fallback still reports Pocket pair (strict 2-hole)
        XCTAssertEqual("Pocket Aces", PokerHandEvaluator.evaluateLabel(holeCards: tripsHole, boardA: [], variant: .nlh))
        let nlhFallback5 = PokerHandEvaluator.evaluateLabel(holeCards: fourSpadesHole, boardA: twoSpadeBoard, variant: .nlh) ?? ""
        XCTAssertFalse(nlhFallback5.localizedCaseInsensitiveContains("Flush"), "5-card unknown-variant fallback must enforce Omaha 2-hole rule: \(nlhFallback5)")
    }
}
