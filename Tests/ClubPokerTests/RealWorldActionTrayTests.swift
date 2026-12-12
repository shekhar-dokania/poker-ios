import XCTest
@testable import ClubPokerCore

final class RealWorldActionTrayTests: XCTestCase {

    func testControlModeDefaultsToRealWorldAndRoundTrips() {
        XCTAssertEqual(.realWorld, GameplayDisplayPrefs().controlMode)
        XCTAssertEqual(.realWorld, TableControlMode.fromKey(nil))
        XCTAssertEqual(.realWorld, TableControlMode.fromKey("real_world"))
        XCTAssertEqual(.mobileButtons, TableControlMode.fromKey("mobile_buttons"))
    }

    func testChipTossThresholdRequiresUpwardDragPastLine() {
        XCTAssertFalse(isChipTossCommitted(dragY: 0, thresholdPx: 120))
        XCTAssertFalse(isChipTossCommitted(dragY: 40, thresholdPx: 120))
        XCTAssertFalse(isChipTossCommitted(dragY: -119, thresholdPx: 120))
        XCTAssertTrue(isChipTossCommitted(dragY: -120, thresholdPx: 120))
        XCTAssertTrue(isChipTossCommitted(dragY: -180, thresholdPx: 120))
        XCTAssertFalse(isChipTossCommitted(dragY: -180, thresholdPx: 0))
    }

    func testCardMuckThresholdRequiresFarUpwardDrag() {
        XCTAssertFalse(isCardMuckCommitted(dragY: 0, thresholdPx: 260))
        XCTAssertFalse(isCardMuckCommitted(dragY: -150, thresholdPx: 260))
        XCTAssertTrue(isCardMuckCommitted(dragY: -260, thresholdPx: 260))
        XCTAssertTrue(isCardMuckCommitted(dragY: -320, thresholdPx: 260))
    }

    func testComputeBlindSeatsHandlesHeadsUpAndMultiWay() {
        let hu1 = computeBlindSeats(dealerSeat: 0, activeSeatIndices: [3, 0])
        XCTAssertEqual(0, hu1.sb)
        XCTAssertEqual(3, hu1.bb)

        let hu2 = computeBlindSeats(dealerSeat: 3, activeSeatIndices: [3, 0])
        XCTAssertEqual(3, hu2.sb)
        XCTAssertEqual(0, hu2.bb)

        let mw1 = computeBlindSeats(dealerSeat: 0, activeSeatIndices: [0, 2, 5])
        XCTAssertEqual(2, mw1.sb)
        XCTAssertEqual(5, mw1.bb)

        let mw2 = computeBlindSeats(dealerSeat: 5, activeSeatIndices: [0, 2, 5])
        XCTAssertEqual(0, mw2.sb)
        XCTAssertEqual(2, mw2.bb)

        let single = computeBlindSeats(dealerSeat: 0, activeSeatIndices: [0])
        XCTAssertNil(single.sb)
        XCTAssertNil(single.bb)
    }

    func testComputeRealWorldChipSpecTransitionsBetweenBetCallRaiseAndAllIn() {
        let bet = computeRealWorldChipSpec(
            toCall: 0,
            currentBet: 0,
            heroStack: 1000,
            selectedRaise: 60,
            maxTotal: 1000,
            bigBlind: 20,
            raiseMode: true,
            canRaise: true,
            displayInBigBlinds: false
        )
        XCTAssertNotNil(bet)
        XCTAssertEqual("Bet", bet?.title)
        XCTAssertEqual(.bet, bet?.actionKind)
        XCTAssertEqual(60, bet?.commitAmount)

        let bbLimpRaise = computeRealWorldChipSpec(
            toCall: 0,
            currentBet: 20,
            heroStack: 980,
            selectedRaise: 60,
            maxTotal: 1000,
            bigBlind: 20,
            raiseMode: true,
            canRaise: true,
            displayInBigBlinds: false
        )
        XCTAssertNotNil(bbLimpRaise)
        XCTAssertEqual("Raise", bbLimpRaise?.title)
        XCTAssertEqual(.raiseTo, bbLimpRaise?.actionKind)
        XCTAssertEqual(60, bbLimpRaise?.commitAmount)

        let noChip = computeRealWorldChipSpec(
            toCall: 0,
            currentBet: 0,
            heroStack: 0,
            selectedRaise: 0,
            maxTotal: 0,
            bigBlind: 20,
            raiseMode: true,
            canRaise: false,
            displayInBigBlinds: false
        )
        XCTAssertNil(noChip)

        let call = computeRealWorldChipSpec(
            toCall: 60,
            currentBet: 60,
            heroStack: 1000,
            selectedRaise: 120,
            maxTotal: 1000,
            bigBlind: 20,
            raiseMode: false,
            canRaise: true,
            displayInBigBlinds: false
        )
        XCTAssertNotNil(call)
        XCTAssertEqual("Call", call?.title)
        XCTAssertEqual(.call, call?.actionKind)
        XCTAssertEqual(60, call?.commitAmount)

        let raise = computeRealWorldChipSpec(
            toCall: 60,
            currentBet: 60,
            heroStack: 1000,
            selectedRaise: 180,
            maxTotal: 1000,
            bigBlind: 20,
            raiseMode: true,
            canRaise: true,
            displayInBigBlinds: false
        )
        XCTAssertNotNil(raise)
        XCTAssertEqual("Raise", raise?.title)
        XCTAssertEqual(.raiseTo, raise?.actionKind)
        XCTAssertEqual(180, raise?.commitAmount)

        let allIn = computeRealWorldChipSpec(
            toCall: 60,
            currentBet: 60,
            heroStack: 1000,
            selectedRaise: 1000,
            maxTotal: 1000,
            bigBlind: 20,
            raiseMode: true,
            canRaise: true,
            displayInBigBlinds: false
        )
        XCTAssertNotNil(allIn)
        XCTAssertEqual("All-In", allIn?.title)
        XCTAssertEqual(.allIn, allIn?.actionKind)
        XCTAssertEqual(1000, allIn?.commitAmount)

        // PLO4 pot-capped raise < maxStackTotal must NOT be labeled All-In
        let ploPotRaise = computeRealWorldChipSpec(
            toCall: 20,
            currentBet: 20,
            heroStack: 2000,
            selectedRaise: 70,
            maxTotal: 70,
            maxStackTotal: 2000,
            bigBlind: 20,
            raiseMode: true,
            canRaise: true,
            displayInBigBlinds: false
        )
        XCTAssertEqual("Raise", ploPotRaise?.title)
        XCTAssertEqual(.raiseTo, ploPotRaise?.actionKind)
    }

    func testRadialArcFractionMapsTopAnglesAndIgnoresBottom() {
        XCTAssertEqual(0, computeArcFractionFromAngle(RADIAL_ARC_START_DEG)!, accuracy: 1e-4)
        XCTAssertEqual(0.5, computeArcFractionFromAngle(270)!, accuracy: 1e-4)
        XCTAssertEqual(1, computeArcFractionFromAngle(RADIAL_ARC_START_DEG + RADIAL_ARC_SWEEP_DEG)!, accuracy: 1e-4)
        XCTAssertNil(computeArcFractionFromAngle(90))
    }

    func testRadialWedgeIndexMapsBottomArcLeftToRight() {
        XCTAssertEqual(0, computeRadialWedgeIndex(140, wedgeCount: 4))
        XCTAssertEqual(1, computeRadialWedgeIndex(105, wedgeCount: 4))
        XCTAssertEqual(2, computeRadialWedgeIndex(75, wedgeCount: 4))
        XCTAssertEqual(3, computeRadialWedgeIndex(40, wedgeCount: 4))
        XCTAssertEqual(-1, computeRadialWedgeIndex(270, wedgeCount: 4))
    }

    func testBuildRadialPresetWedgesIncludesCallWhenFacingBet() {
        let presets = [
            BetSizingPreset(label: "⅓ Pot", amount: 80),
            BetSizingPreset(label: "½ Pot", amount: 120),
            BetSizingPreset(label: "Pot", amount: 200),
            BetSizingPreset(label: "All-In", amount: 1000),
        ]
        let facing = buildRadialPresetWedges(toCall: 60, presets: presets)
        XCTAssertEqual(4, facing.count)
        XCTAssertTrue(facing[0].isCall)
        XCTAssertEqual(["Call", "1/2", "Pot", "All"], facing.map(\.label))

        let free = buildRadialPresetWedges(toCall: 0, presets: presets)
        XCTAssertEqual(4, free.count)
        XCTAssertFalse(free[0].isCall)
        XCTAssertEqual(["1/3", "1/2", "Pot", "All"], free.map(\.label))
    }

    func testClampWheelNormalizedPosConfinesRestingWheelToActionFelt() {
        let c1 = clampWheelNormalizedPos(-0.4, -0.2)
        XCTAssertEqual(0, c1.x, accuracy: 1e-5)
        XCTAssertEqual(0, c1.y, accuracy: 1e-5)

        let c2 = clampWheelNormalizedPos(1.5, 2.0)
        XCTAssertEqual(1, c2.x, accuracy: 1e-5)
        XCTAssertEqual(1, c2.y, accuracy: 1e-5)

        let c3 = clampWheelNormalizedPos(0.35, 0.65)
        XCTAssertEqual(0.35, c3.x, accuracy: 1e-5)
        XCTAssertEqual(0.65, c3.y, accuracy: 1e-5)
    }

    func testWheelBetDraggedOntoTableOnlyTriggersAboveDivider() {
        XCTAssertFalse(isWheelBetDraggedOntoTable(wheelCenterY: 520, dividerY: 450))
        XCTAssertFalse(isWheelBetDraggedOntoTable(wheelCenterY: 450, dividerY: 450))
        XCTAssertTrue(isWheelBetDraggedOntoTable(wheelCenterY: 449, dividerY: 450))
        XCTAssertTrue(isWheelBetDraggedOntoTable(wheelCenterY: 380, dividerY: 450))
    }

    func testUpwardFlickCommitAcceptsQuickUpwardFlickAndRejectsSidewaysMove() {
        XCTAssertTrue(
            isUpwardFlickCommit(
                dx: 20,
                dy: -90,
                upwardVelocityPxPerSec: 2400,
                velocityThresholdPxPerSec: 1800,
                minUpwardDistancePx: 60
            )
        )
        XCTAssertFalse(
            isUpwardFlickCommit(
                dx: 180,
                dy: -70,
                upwardVelocityPxPerSec: 2400,
                velocityThresholdPxPerSec: 1800,
                minUpwardDistancePx: 60
            )
        )
        XCTAssertFalse(
            isUpwardFlickCommit(
                dx: 0,
                dy: -90,
                upwardVelocityPxPerSec: 600,
                velocityThresholdPxPerSec: 1800,
                minUpwardDistancePx: 60
            )
        )
    }

    func testFeltMatCardSizeExpandsFullAreaAndSqueezesForPrompts() {
        let (fullW, fullH) = computeFeltMatCardSize(
            matWidthDp: 384,
            matHeightDp: 310,
            cardCount: 2,
            hasContextualPrompt: false
        )
        let (squeezedW, squeezedH) = computeFeltMatCardSize(
            matWidthDp: 384,
            matHeightDp: 310,
            cardCount: 2,
            hasContextualPrompt: true
        )
        XCTAssertGreaterThanOrEqual(fullH, 200, "Full-area NLH cards should be tall (\(fullH))")
        XCTAssertGreaterThanOrEqual(fullW, 140, "Full-area NLH cards should be wide (\(fullW))")
        XCTAssertLessThan(squeezedH, fullH)
        XCTAssertLessThan(squeezedW, fullW)

        let (ploFullW, ploFullH) = computeFeltMatCardSize(
            matWidthDp: 384,
            matHeightDp: 310,
            cardCount: 4,
            hasContextualPrompt: false
        )
        XCTAssertLessThanOrEqual(ploFullW * 3.82, 384)
        XCTAssertGreaterThanOrEqual(ploFullH, 160)

        let (_, ploPromptH) = computeFeltMatCardSize(
            matWidthDp: 384,
            matHeightDp: 310,
            cardCount: 4,
            hasContextualPrompt: true
        )
        XCTAssertLessThan(ploPromptH, ploFullH)
    }

    func testPausedOrTerminatedClearsFinishedHandButPreservesInProgressHand() {
        let sampleSeat = SeatView(
            seat: 0,
            userId: 1,
            displayName: "Hero",
            stack: 1000,
            streetBet: 60,
            status: .folded,
            holeCards: [PokerCard(0), PokerCard(1)],
            holeCardCount: 2
        )
        let finishedPaused = TableUiState(
            street: .showdown,
            isPaused: true,
            boardA: [PokerCard(10), PokerCard(11), PokerCard(12)],
            pots: [PotView(amount: 200)],
            seats: [sampleSeat],
            rabbitHuntAvailable: true,
            lastActionBanner: "Alice won 200"
        )
        let cleaned = TableStateReducer.clearFinishedHandIfPausedOrTerminated(finishedPaused)
        XCTAssertEqual(.waiting, cleaned.street)
        XCTAssertTrue(cleaned.boardA.isEmpty)
        XCTAssertTrue(cleaned.pots.isEmpty)
        XCTAssertFalse(cleaned.rabbitHuntAvailable)
        XCTAssertNil(cleaned.lastActionBanner)
        XCTAssertTrue(cleaned.seats[0].holeCards.isEmpty)
        XCTAssertEqual(0, cleaned.seats[0].holeCardCount)
        XCTAssertEqual(0, cleaned.seats[0].streetBet)
        XCTAssertEqual(.active, cleaned.seats[0].status)

        var midHandPaused = finishedPaused
        midHandPaused.street = .flop
        let preserved = TableStateReducer.clearFinishedHandIfPausedOrTerminated(midHandPaused)
        XCTAssertEqual(.flop, preserved.street)
        XCTAssertEqual(3, preserved.boardA.count)
        XCTAssertEqual(2, preserved.seats[0].holeCards.count)
    }

    func testStraddleSnapshotHydratesFlagsAndClearsStraddlingOnPause() {
        let snap = TableSnapshot(
            tableId: "99",
            tableName: "Straddle Table",
            maxSeats: 6,
            smallBlind: 10,
            bigBlind: 20,
            street: .preflop,
            seats: [
                SeatView(
                    seat: 2,
                    userId: 7,
                    displayName: "UTG",
                    stack: 960,
                    streetBet: 40,
                    status: .active,
                    isStraddling: true
                )
            ],
            currentBet: 40,
            minRaiseTo: 80,
            allowUtgStraddle: true,
            allowMississippiStraddle: false,
            viewerStraddleOptIn: true
        )
        let reduced = TableStateReducer.reduce(
            TableUiState(heroUserId: 7),
            ServerEnvelope(serverSeq: 1, serverTimeMs: 1000, payload: .snapshot(snap))
        )
        XCTAssertTrue(reduced.straddleEnabled)
        XCTAssertTrue(reduced.allowUtgStraddle)
        XCTAssertFalse(reduced.allowMississippiStraddle)
        XCTAssertTrue(reduced.heroStraddleOptIn)
        XCTAssertTrue(reduced.seats[2].isStraddling)

        var paused = reduced
        paused.isPaused = true
        paused.street = .showdown
        let cleaned = TableStateReducer.clearFinishedHandIfPausedOrTerminated(paused)
        XCTAssertFalse(cleaned.seats[2].isStraddling)
    }
}
