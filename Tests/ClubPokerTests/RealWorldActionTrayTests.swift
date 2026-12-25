import SwiftUI
import UIKit
import XCTest
@testable import ClubPoker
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

        let nlhPostflopFacing = [
            BetSizingPreset(label: "Min", amount: 200),
            BetSizingPreset(label: "3x", amount: 300),
            BetSizingPreset(label: "Pot", amount: 500),
            BetSizingPreset(label: "All-In", amount: 2000),
        ]
        XCTAssertEqual(
            ["Call", "Min", "3x", "All"],
            buildRadialPresetWedges(toCall: 100, presets: nlhPostflopFacing).map(\.label)
        )

        let ploFacing = [
            BetSizingPreset(label: "Min", amount: 40),
            BetSizingPreset(label: "1/2", amount: 45),
            BetSizingPreset(label: "3/4", amount: 57),
            BetSizingPreset(label: "Pot", amount: 70),
        ]
        XCTAssertEqual(
            ["Call", "1/2", "3/4", "Pot"],
            buildRadialPresetWedges(toCall: 20, presets: ploFacing).map(\.label)
        )

        let postflop5 = [
            BetSizingPreset(label: "1/3", amount: 80),
            BetSizingPreset(label: "1/2", amount: 120),
            BetSizingPreset(label: "3/4", amount: 160),
            BetSizingPreset(label: "Pot", amount: 200),
            BetSizingPreset(label: "All-In", amount: 1000),
        ]
        XCTAssertEqual(
            ["1/2", "3/4", "Pot", "All"],
            buildRadialPresetWedges(toCall: 0, presets: postflop5).map(\.label)
        )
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

    func testPokerBetChipColorMatchesCanonicalDenominationTiers() {
        XCTAssertEqual(pokerBetChipColor(amount: 20, bigBlind: 20), Color(hex: 0x1E6BB8))
        XCTAssertEqual(pokerBetChipColor(amount: 59, bigBlind: 20), Color(hex: 0x1E6BB8))
        XCTAssertEqual(pokerBetChipColor(amount: 60, bigBlind: 20), Color(hex: 0xC62828))
        XCTAssertEqual(pokerBetChipColor(amount: 199, bigBlind: 20), Color(hex: 0xC62828))
        XCTAssertEqual(pokerBetChipColor(amount: 200, bigBlind: 20), Color(hex: 0xD99B26))

        let betSpec = computeRealWorldChipSpec(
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
        XCTAssertEqual(betSpec?.chipColor, Color(hex: 0xC62828))

        let bigBetSpec = computeRealWorldChipSpec(
            toCall: 0,
            currentBet: 0,
            heroStack: 1000,
            selectedRaise: 240,
            maxTotal: 1000,
            bigBlind: 20,
            raiseMode: true,
            canRaise: true,
            displayInBigBlinds: false
        )
        XCTAssertEqual(bigBetSpec?.chipColor, Color(hex: 0xD99B26))
    }

    func testComputeContinuousArcDragFraction() {
        XCTAssertEqual(0.0, computeContinuousArcDragFraction(205), accuracy: 0.001)
        XCTAssertEqual(0.5, computeContinuousArcDragFraction(270), accuracy: 0.001)
        XCTAssertEqual(1.0, computeContinuousArcDragFraction(335), accuracy: 0.001)

        // Left overflow (90...205) clamps to 0.0
        XCTAssertEqual(0.0, computeContinuousArcDragFraction(90), accuracy: 0.001)
        XCTAssertEqual(0.0, computeContinuousArcDragFraction(150), accuracy: 0.001)
        XCTAssertEqual(0.0, computeContinuousArcDragFraction(200), accuracy: 0.001)

        // Right overflow (335...360 and 0...90) clamps to 1.0
        XCTAssertEqual(1.0, computeContinuousArcDragFraction(340), accuracy: 0.001)
        XCTAssertEqual(1.0, computeContinuousArcDragFraction(0), accuracy: 0.001)
        XCTAssertEqual(1.0, computeContinuousArcDragFraction(45), accuracy: 0.001)
        XCTAssertEqual(1.0, computeContinuousArcDragFraction(89), accuracy: 0.001)

        // Negative / wrapped angles normalize properly
        XCTAssertEqual(0.5, computeContinuousArcDragFraction(-90), accuracy: 0.001)
        XCTAssertEqual(1.0, computeContinuousArcDragFraction(-25), accuracy: 0.001)
    }

    func testCanShowPreActionsAndComputeOptionsForChipsAndBigBlinds() {
        let baseSeats = [
            SeatView(seat: 0, userId: 10, displayName: "Hero", stack: 1000, streetBet: 20, status: .active, holeCardCount: 2),
            SeatView(seat: 1, userId: 20, displayName: "Villain", stack: 940, streetBet: 60, status: .active),
        ]
        var state = TableUiState(
            bigBlind: 20,
            handId: 12,
            street: .preflop,
            actingSeat: 1,
            seats: baseSeats,
            currentBet: 60,
            heroUserId: 10
        )
        XCTAssertTrue(state.canShowPreActions)

        // Facing a bet (toCall = 40, currentBet = 60): chips & BB formatting, expectedBet = currentBet (60)
        let facingChips = computePreActionOptions(state: state, displayInBigBlinds: false)
        XCTAssertEqual([.fold, .call, .callAny], facingChips.map(\.kind))
        XCTAssertEqual(["Fold", "Call 40", "Call Any"], facingChips.map(\.label))
        XCTAssertEqual([0, 60, 0], facingChips.map(\.expectedBet))

        let facingBb = computePreActionOptions(state: state, displayInBigBlinds: true)
        XCTAssertEqual(["Fold", "Call 2 BB", "Call Any"], facingBb.map(\.label))
        XCTAssertEqual(60, facingBb[1].expectedBet)

        // Short-stack hero facing raise: label caps at hero stack while expectedBet stays currentBet
        state.seats[0].stack = 25
        let shortStack = computePreActionOptions(state: state, displayInBigBlinds: false)
        XCTAssertEqual("Call 25", shortStack[1].label)
        XCTAssertEqual(60, shortStack[1].expectedBet)
        state.seats[0].stack = 1000

        // toCall == 0 (BB with streetBet == currentBet == 20)
        state.currentBet = 20
        let freeOpts = computePreActionOptions(state: state, displayInBigBlinds: false)
        XCTAssertEqual([.fold, .checkOrFold, .check, .callAny], freeOpts.map(\.kind))
        XCTAssertEqual(["Fold", "Check / Fold", "Check", "Call Any"], freeOpts.map(\.label))
        XCTAssertEqual([0, 0, 0, 0], freeOpts.map(\.expectedBet))

        // Eligibility exclusions
        var heroTurn = state; heroTurn.actingSeat = 0
        XCTAssertFalse(heroTurn.canShowPreActions)
        XCTAssertTrue(computePreActionOptions(state: heroTurn, displayInBigBlinds: false).isEmpty)

        var paused = state; paused.isPaused = true
        XCTAssertFalse(paused.canShowPreActions)

        var runout = state; runout.isAllInRunout = true
        XCTAssertFalse(runout.canShowPreActions)

        var folded = state; folded.seats[0].status = .folded
        XCTAssertFalse(folded.canShowPreActions)

        var allIn = state; allIn.seats[0].status = .allIn
        XCTAssertFalse(allIn.canShowPreActions)

        var showdown = state; showdown.street = .showdown
        XCTAssertFalse(showdown.canShowPreActions)
    }

    @MainActor
    func testPreActionSelectionHighlightToggleRulesAndDisconnectedRevert() {
        let foldOpt = PreActionOption(kind: .fold, label: "Fold", expectedBet: 0)
        let checkOrFoldOpt = PreActionOption(kind: .checkOrFold, label: "Check / Fold", expectedBet: 0)
        let checkOpt = PreActionOption(kind: .check, label: "Check", expectedBet: 0)
        let callOpt = PreActionOption(kind: .call, label: "Call 40", expectedBet: 60)
        let callAnyOpt = PreActionOption(kind: .callAny, label: "Call Any", expectedBet: 0)

        // Selection rules
        XCTAssertTrue(isPreActionOptionSelected(option: foldOpt, viewerPreAction: .fold, viewerPreActionAmount: 0, currentBet: 60))
        XCTAssertTrue(isPreActionOptionSelected(option: foldOpt, viewerPreAction: .checkOrFold, viewerPreActionAmount: 0, currentBet: 60))
        XCTAssertFalse(isPreActionOptionSelected(option: checkOpt, viewerPreAction: .checkOrFold, viewerPreActionAmount: 0, currentBet: 0))
        XCTAssertTrue(isPreActionOptionSelected(option: checkOrFoldOpt, viewerPreAction: .checkOrFold, viewerPreActionAmount: 0, currentBet: 0))
        XCTAssertTrue(isPreActionOptionSelected(option: callOpt, viewerPreAction: .call, viewerPreActionAmount: 60, currentBet: 60))
        XCTAssertFalse(isPreActionOptionSelected(option: callOpt, viewerPreAction: .call, viewerPreActionAmount: 40, currentBet: 60))
        XCTAssertTrue(isPreActionOptionSelected(option: callAnyOpt, viewerPreAction: .callAny, viewerPreActionAmount: 0, currentBet: 120))

        // Toggle-off & cross-toggle rules (including fold <-> checkOrFold)
        let stateBase = TableUiState(
            bigBlind: 20,
            handId: 12,
            street: .preflop,
            actingSeat: 1,
            seats: [
                SeatView(seat: 0, userId: 10, displayName: "Hero", stack: 1000, streetBet: 20, status: .active, holeCardCount: 2),
                SeatView(seat: 1, userId: 20, displayName: "Villain", stack: 940, streetBet: 60, status: .active),
            ],
            currentBet: 60,
            heroUserId: 10
        )

        let selectCall = TableViewModel.resolvePreActionToggleTarget(requestedKind: .call, requestedBet: 60, state: stateBase)
        XCTAssertEqual(.call, selectCall?.kind)
        XCTAssertEqual(60, selectCall?.expectedBet)

        var activeCall = stateBase; activeCall.viewerPreAction = .call; activeCall.viewerPreActionAmount = 60
        let toggleOffCall = TableViewModel.resolvePreActionToggleTarget(requestedKind: .call, requestedBet: 60, state: activeCall)
        XCTAssertEqual(PreActionKind.none, toggleOffCall?.kind)
        XCTAssertEqual(0, toggleOffCall?.expectedBet)

        // Regression: stale .call (viewerPreActionAmount < currentBet) must re-select .call at new currentBet, not toggle off
        var staleCall = stateBase; staleCall.viewerPreAction = .call; staleCall.viewerPreActionAmount = 40
        let reselectCall = TableViewModel.resolvePreActionToggleTarget(requestedKind: .call, requestedBet: 60, state: staleCall)
        XCTAssertEqual(PreActionKind.call, reselectCall?.kind)
        XCTAssertEqual(60, reselectCall?.expectedBet)

        var activeCheckOrFold = stateBase; activeCheckOrFold.viewerPreAction = .checkOrFold
        let foldTogglesOffCheckOrFold = TableViewModel.resolvePreActionToggleTarget(requestedKind: .fold, requestedBet: 0, state: activeCheckOrFold)
        XCTAssertEqual(PreActionKind.none, foldTogglesOffCheckOrFold?.kind)

        var activeFold = stateBase; activeFold.viewerPreAction = .fold
        let checkOrFoldTogglesOffFold = TableViewModel.resolvePreActionToggleTarget(requestedKind: .checkOrFold, requestedBet: 0, state: activeFold)
        XCTAssertEqual(PreActionKind.none, checkOrFoldTogglesOffFold?.kind)

        // When toCall == 0, .fold and .checkOrFold are distinct options and switch rather than toggling off
        var freeCheckState = stateBase; freeCheckState.currentBet = 20; freeCheckState.viewerPreAction = .checkOrFold
        let switchToFold = TableViewModel.resolvePreActionToggleTarget(requestedKind: .fold, requestedBet: 0, state: freeCheckState)
        XCTAssertEqual(PreActionKind.fold, switchToFold?.kind)

        // Disconnected TableViewModel.setPreAction reverts optimistic update & displays transient notice
        let vm = TableViewModel(
            api: PokerApiClient(),
            session: UserSession(serverUrl: "http://127.0.0.1:8443", accessToken: "t", userId: 10, displayName: "Hero", ageVerified: true),
            tableIdOrCode: "1",
            roomCode: nil,
            autoConnect: false
        )
        defer { vm.cleanup() }
        vm.setUiStateForTesting(stateBase)
        vm.setPreAction(.call, expectedBet: 60)
        XCTAssertEqual(.none, vm.uiState.viewerPreAction)
        XCTAssertEqual(0, vm.uiState.viewerPreActionAmount)
        XCTAssertEqual("Not connected — pre-action not sent", vm.uiState.noticeBanner)
    }

    @MainActor
    func testHoleCardTouchSurfaceCapturesUpperAndLowerHalfAcrossLayouts() async throws {
        let cards2 = [PokerCard(51), PokerCard(38)]
        let cards4 = [PokerCard(51), PokerCard(38), PokerCard(25), PokerCard(12)]

        func buildLayoutState(isHeroTurn: Bool, cards: [PokerCard]) -> TableUiState {
            TableUiState(
                bigBlind: 20,
                handId: 77,
                street: .flop,
                actingSeat: isHeroTurn ? 0 : 1,
                turnRemainingMs: isHeroTurn ? 15_000 : 0,
                potTotalOverride: 60,
                seats: [
                    SeatView(
                        seat: 0,
                        userId: 10,
                        displayName: "Hero",
                        stack: 1000,
                        streetBet: 0,
                        status: .active,
                        holeCards: cards,
                        holeCardCount: cards.count
                    ),
                    SeatView(
                        seat: 1,
                        userId: 20,
                        displayName: "Villain",
                        stack: 1000,
                        streetBet: 20,
                        status: .active
                    ),
                ],
                currentBet: 20,
                minRaiseTo: 40,
                heroUserId: 10
            )
        }

        let scenarios: [(name: String, isHeroTurn: Bool, cards: [PokerCard])] = [
            ("idle_2cards_with_preaction", false, cards2),
            ("idle_4cards_with_preaction", false, cards4),
            ("hero_turn_2cards_wheel", true, cards2),
            ("hero_turn_4cards_wheel", true, cards4),
        ]

        for scenario in scenarios {
            let layout = RealWorldSplitTableLayout(
                state: buildLayoutState(isHeroTurn: scenario.isHeroTurn, cards: scenario.cards),
                displayPrefs: GameplayDisplayPrefs(hideHoleCardsByDefault: true),
                feedback: .shared,
                onAction: { _, _ in },
                onActivateTimebank: {},
                onSitBackIn: {},
                onOpenGuide: {},
                onRit: { _ in },
                onShowCards: { _, _ in },
                onRabbitHunt: {},
                onOpenTopUp: {},
                onSaveWheelPosition: { _, _ in },
                tableContent: { Color.clear }
            )

            let host = UIHostingController(rootView: layout)
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 393, height: 750))
            window.rootViewController = host
            window.makeKeyAndVisible()
            host.view.frame = window.bounds
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            try await Task.sleep(nanoseconds: 50_000_000)
            host.view.layoutIfNeeded()

            guard let touchView = findFirstView(ofType: HoleCardTouchUIView.self, in: window) else {
                XCTFail("Missing HoleCardTouchUIView for scenario \(scenario.name)")
                continue
            }

            let rectInWindow = touchView.convert(touchView.bounds, to: window)
            XCTAssertGreaterThan(rectInWindow.width, 60, "Width too small in \(scenario.name)")
            XCTAssertGreaterThan(rectInWindow.height, 45, "Height too small in \(scenario.name)")

            let probeX = scenario.isHeroTurn
                ? (rectInWindow.minX + rectInWindow.width * 0.78)
                : rectInWindow.midX
            for frac in [0.25, 0.50, 0.75, 0.90] as [CGFloat] {
                let pt = CGPoint(x: probeX, y: rectInWindow.minY + rectInWindow.height * frac)
                let hit = window.hitTest(pt, with: nil)
                XCTAssertTrue(
                    hit === touchView,
                    "Expected HoleCardTouchUIView hit at yFrac=\(frac) for \(scenario.name), got \(String(describing: hit)) (rect=\(rectInWindow), pt=\(pt))"
                )
            }
            window.isHidden = true
        }
    }

    func testComputeWheelFadeAlphaFadesOnPeekAndFold() {
        XCTAssertEqual(1.0, computeWheelFadeAlpha(peekProgress: 0.0, isFolding: false), accuracy: 1e-4)
        XCTAssertEqual(1.0, computeWheelFadeAlpha(peekProgress: 0.05, isFolding: false), accuracy: 1e-4)
        let mid = computeWheelFadeAlpha(peekProgress: 0.30, isFolding: false)
        XCTAssertEqual(0.5, mid, accuracy: 1e-4)
        XCTAssertEqual(0.0, computeWheelFadeAlpha(peekProgress: 0.55, isFolding: false), accuracy: 1e-4)
        XCTAssertEqual(0.0, computeWheelFadeAlpha(peekProgress: 0.88, isFolding: false), accuracy: 1e-4)
        XCTAssertEqual(0.0, computeWheelFadeAlpha(peekProgress: 0.0, isFolding: true), accuracy: 1e-4)
    }

    func testComputeActiveCardPeekInteractionOnlyFadesWheelWhenHoldingFaceDownCards() {
        // Face-up hole cards must NOT report active peek interaction even with peekProgress == 1.0
        let faceUpNotHolding = computeActiveCardPeekInteraction(
            hideByDefault: false,
            tapToggledOpen: false,
            isHoldingPeek: false,
            peekProgress: 1.0
        )
        XCTAssertEqual(0.0, faceUpNotHolding, accuracy: 1e-4)
        XCTAssertEqual(1.0, computeWheelFadeAlpha(peekProgress: faceUpNotHolding, isFolding: false), accuracy: 1e-4)

        let faceUpHolding = computeActiveCardPeekInteraction(
            hideByDefault: false,
            tapToggledOpen: false,
            isHoldingPeek: true,
            peekProgress: 1.0
        )
        XCTAssertEqual(0.0, faceUpHolding, accuracy: 1e-4)
        XCTAssertEqual(1.0, computeWheelFadeAlpha(peekProgress: faceUpHolding, isFolding: false), accuracy: 1e-4)

        // Tap-toggled open or released face-down cards must NOT hide the betting wheel
        let tapToggled = computeActiveCardPeekInteraction(
            hideByDefault: true,
            tapToggledOpen: true,
            isHoldingPeek: false,
            peekProgress: 1.0
        )
        XCTAssertEqual(0.0, tapToggled, accuracy: 1e-4)
        XCTAssertEqual(1.0, computeWheelFadeAlpha(peekProgress: tapToggled, isFolding: false), accuracy: 1e-4)

        let releasedFaceDown = computeActiveCardPeekInteraction(
            hideByDefault: true,
            tapToggledOpen: false,
            isHoldingPeek: false,
            peekProgress: 0.88
        )
        XCTAssertEqual(0.0, releasedFaceDown, accuracy: 1e-4)
        XCTAssertEqual(1.0, computeWheelFadeAlpha(peekProgress: releasedFaceDown, isFolding: false), accuracy: 1e-4)

        // Actively holding face-down cards fades out the wheel
        let activelyHolding = computeActiveCardPeekInteraction(
            hideByDefault: true,
            tapToggledOpen: false,
            isHoldingPeek: true,
            peekProgress: 0.88
        )
        XCTAssertEqual(0.88, activelyHolding, accuracy: 1e-4)
        XCTAssertEqual(0.0, computeWheelFadeAlpha(peekProgress: activelyHolding, isFolding: false), accuracy: 1e-4)

        // Dragging to fold still fades the wheel out even when cards are face up
        XCTAssertEqual(0.0, computeWheelFadeAlpha(peekProgress: faceUpNotHolding, isFolding: true), accuracy: 1e-4)
    }

    @MainActor
    func testHoleCardTouchUIViewFiresTouchDownAndEndCallbacks() {
        let view = HoleCardTouchUIView(frame: CGRect(x: 0, y: 0, width: 180, height: 220))
        var touchDownCount = 0
        var lastWidth: CGFloat = 0
        var lastCancelled = true
        view.onTouchDown = { _, width in
            touchDownCount += 1
            lastWidth = width
        }
        view.onTouchEnded = { _, _, _, _, _, cancelled in
            lastCancelled = cancelled
        }

        XCTAssertTrue(view.point(inside: CGPoint(x: 90, y: 200), with: nil))
        XCTAssertFalse(view.point(inside: CGPoint(x: 90, y: 230), with: nil))
        view.onTouchDown?(90, view.bounds.width)
        view.onTouchEnded?(0, 0, 0, 0, 120, false)
        XCTAssertEqual(1, touchDownCount)
        XCTAssertEqual(180, lastWidth)
        XCTAssertFalse(lastCancelled)
    }

    private func findFirstView<T: UIView>(ofType type: T.Type, in root: UIView) -> T? {
        if let typed = root as? T {
            return typed
        }
        for sub in root.subviews {
            if let found = findFirstView(ofType: type, in: sub) {
                return found
            }
        }
        return nil
    }

    func testPiecewiseWheelSizingMonotonicDeepStackAndPlo4Limits() {
        let bb: Int64 = 100
        let pot: Int64 = 600
        let minRaise: Int64 = 100
        let maxTotal: Int64 = 20_000
        let potRaise = computePotRaiseAmount(currentBet: 0, potTotal: pot, playerStreetBet: 0, bigBlind: bb)
        XCTAssertEqual(potRaise, 600)

        // 1. Monotonicity across 0.0 -> 1.0
        var prev: Int64 = 0
        for step in 0...100 {
            let frac = Float(step) / 100.0
            let amt = computeArcAmountFromFraction(
                fraction: frac,
                minRaise: minRaise,
                maxTotal: maxTotal,
                potRaiseAmount: potRaise,
                currentBet: 0,
                bigBlind: bb,
                isPlo4: false,
                street: .flop,
                enableMagneticSnap: false
            )
            XCTAssertGreaterThanOrEqual(amt, prev, "must be monotonic at step \(step)")
            prev = amt
        }

        // 2. Deep-stack precision: 0.45 hits Pot (600), 0.65 lands inside overbet zone (not 13,000!)
        let atPot = computeArcAmountFromFraction(
            fraction: 0.45,
            minRaise: minRaise,
            maxTotal: maxTotal,
            potRaiseAmount: potRaise,
            currentBet: 0,
            bigBlind: bb,
            isPlo4: false,
            street: .flop
        )
        XCTAssertEqual(atPot, 600)

        let atOverbet = computeArcAmountFromFraction(
            fraction: 0.65,
            minRaise: minRaise,
            maxTotal: maxTotal,
            potRaiseAmount: potRaise,
            currentBet: 0,
            bigBlind: bb,
            isPlo4: false,
            street: .flop
        )
        XCTAssertGreaterThan(atOverbet, 600)
        XCTAssertLessThan(atOverbet, 2_000)

        // 3. Round-trip inverse accuracy
        let frac15x = computeArcFractionFromAmount(
            amount: 900,
            minRaise: minRaise,
            maxTotal: maxTotal,
            potRaiseAmount: potRaise,
            currentBet: 0,
            bigBlind: bb,
            isPlo4: false
        )
        let roundTrip = computeArcAmountFromFraction(
            fraction: frac15x,
            minRaise: minRaise,
            maxTotal: maxTotal,
            potRaiseAmount: potRaise,
            currentBet: 0,
            bigBlind: bb,
            isPlo4: false,
            street: .flop
        )
        XCTAssertEqual(roundTrip, 900)

        // 4. Adaptive +/- stepping above Pot hops cleanly across landmarks
        let s1 = computeAdaptiveStepAmount(currentAmount: 600, direction: 1, minRaise: minRaise, maxTotal: maxTotal, potRaiseAmount: potRaise, currentBet: 0, bigBlind: bb, isPlo4: false)
        let s2 = computeAdaptiveStepAmount(currentAmount: s1, direction: 1, minRaise: minRaise, maxTotal: maxTotal, potRaiseAmount: potRaise, currentBet: 0, bigBlind: bb, isPlo4: false)
        let s3 = computeAdaptiveStepAmount(currentAmount: s2, direction: 1, minRaise: minRaise, maxTotal: maxTotal, potRaiseAmount: potRaise, currentBet: 0, bigBlind: bb, isPlo4: false)
        XCTAssertEqual(s1, 750)  // 1.25x
        XCTAssertEqual(s2, 900)  // 1.5x
        XCTAssertEqual(s3, 1050) // 1.75x

        // 5. Overbet wedges emitted for NLH deep stack, empty for PLO4
        let nlhOverbets = buildOverbetPresetWedges(minRaise: minRaise, maxTotal: maxTotal, potRaiseAmount: potRaise, currentBet: 0, bigBlind: bb, isPlo4: false)
        XCTAssertEqual(nlhOverbets.map(\.label), ["1.25x", "1.5x", "2x", "All"])

        let ploOverbets = buildOverbetPresetWedges(minRaise: minRaise, maxTotal: potRaise, potRaiseAmount: potRaise, currentBet: 0, bigBlind: bb, isPlo4: true)
        XCTAssertTrue(ploOverbets.isEmpty)
    }

    func testRadialWedgeSelectionDoesNotLinkEqualAmounts() {
        let callWedge = RadialPresetWedge(label: "Call", isCall: true, amount: 20)
        let threeXWedge = RadialPresetWedge(label: "3x", isCall: false, amount: 150)
        let potWedge = RadialPresetWedge(label: "Pot", isCall: false, amount: 150)
        let allWedge = RadialPresetWedge(label: "All", isCall: false, amount: 2000)

        // Selecting 3x (index 1) highlights ONLY index 1, never Pot (index 2)
        XCTAssertFalse(isRadialWedgeSelected(index: 0, wedge: callWedge, raiseMode: true, selectedWedgeIndex: 1))
        XCTAssertTrue(isRadialWedgeSelected(index: 1, wedge: threeXWedge, raiseMode: true, selectedWedgeIndex: 1))
        XCTAssertFalse(isRadialWedgeSelected(index: 2, wedge: potWedge, raiseMode: true, selectedWedgeIndex: 1))
        XCTAssertFalse(isRadialWedgeSelected(index: 3, wedge: allWedge, raiseMode: true, selectedWedgeIndex: 1))

        // Selecting Pot (index 2) highlights ONLY index 2
        XCTAssertFalse(isRadialWedgeSelected(index: 1, wedge: threeXWedge, raiseMode: true, selectedWedgeIndex: 2))
        XCTAssertTrue(isRadialWedgeSelected(index: 2, wedge: potWedge, raiseMode: true, selectedWedgeIndex: 2))

        // Clearing selectedWedgeIndex (arc drag / stepper / Exact) highlights neither preset
        XCTAssertFalse(isRadialWedgeSelected(index: 1, wedge: threeXWedge, raiseMode: true, selectedWedgeIndex: nil))
        XCTAssertFalse(isRadialWedgeSelected(index: 2, wedge: potWedge, raiseMode: true, selectedWedgeIndex: nil))

        // Call wedge highlights iff !raiseMode
        XCTAssertTrue(isRadialWedgeSelected(index: 0, wedge: callWedge, raiseMode: false, selectedWedgeIndex: nil))
        XCTAssertFalse(isRadialWedgeSelected(index: 1, wedge: threeXWedge, raiseMode: false, selectedWedgeIndex: 1))
    }

    func testPreActionCompactChipModeAndSizing() {
        XCTAssertTrue(isPreActionCompactChipMode(isHeroTurn: false, preActionActive: true, toCall: 20))
        XCTAssertFalse(isPreActionCompactChipMode(isHeroTurn: false, preActionActive: true, toCall: 0))
        XCTAssertFalse(isPreActionCompactChipMode(isHeroTurn: true, preActionActive: true, toCall: 20))
        XCTAssertFalse(isPreActionCompactChipMode(isHeroTurn: false, preActionActive: false, toCall: 20))

        XCTAssertEqual(computePreActionChipSizeDp(wheelSizeDp: 168), 120.96, accuracy: 0.01)
        XCTAssertEqual(computePreActionChipSizeDp(wheelSizeDp: 176), 126.72, accuracy: 0.01)
        XCTAssertEqual(computePreActionChipSizeDp(wheelSizeDp: 200), 128, accuracy: 0.01)
        XCTAssertEqual(computePreActionChipSizeDp(wheelSizeDp: 110), 110, accuracy: 0.01)
        XCTAssertEqual(computePreActionChipSizeDp(wheelSizeDp: 80), 80, accuracy: 0.01)
    }

    func testClassifyChipGestureDistinguishesButtonSlidePlacedPushArcedTossAndSplash() {
        let btn = classifyChipGesture(
            dxDp: 0,
            dyDp: 0,
            vxDpPerSec: 0,
            vyDpPerSec: 0,
            wasButtonOrQuickTap: true,
            draggedOverTable: false,
            isAllIn: false
        )
        XCTAssertEqual(btn.style, .smoothSlide)
        XCTAssertEqual(resolveChipFeedbackCue(actionKind: .call, kinematics: btn), .chipCall)
        XCTAssertEqual(resolveChipFeedbackCue(actionKind: .bet, kinematics: btn), .chipBet)

        let slowPush = classifyChipGesture(
            dxDp: 12,
            dyDp: -120,
            vxDpPerSec: 40,
            vyDpPerSec: -260,
            wasButtonOrQuickTap: false,
            draggedOverTable: true,
            isAllIn: false
        )
        XCTAssertEqual(slowPush.style, .placedPush)
        XCTAssertEqual(resolveChipFeedbackCue(actionKind: .call, kinematics: slowPush), .chipCall)

        let toss = classifyChipGesture(
            dxDp: 50,
            dyDp: -110,
            vxDpPerSec: 320,
            vyDpPerSec: -780,
            wasButtonOrQuickTap: false,
            draggedOverTable: false,
            isAllIn: false
        )
        XCTAssertEqual(toss.style, .arcedToss)
        XCTAssertGreaterThan(toss.angleNorm, 0.25)

        let splash = classifyChipGesture(
            dxDp: 140,
            dyDp: -120,
            vxDpPerSec: 1400,
            vyDpPerSec: -1500,
            wasButtonOrQuickTap: false,
            draggedOverTable: true,
            isAllIn: false
        )
        XCTAssertEqual(splash.style, .chipSplash)
        XCTAssertEqual(splash.angleNorm, 1, accuracy: 1e-4)
        XCTAssertEqual(resolveChipFeedbackCue(actionKind: .call, kinematics: splash), .chipSplash)

        let allInSplash = classifyChipGesture(
            dxDp: 0,
            dyDp: -160,
            vxDpPerSec: 0,
            vyDpPerSec: -1800,
            wasButtonOrQuickTap: false,
            draggedOverTable: true,
            isAllIn: true
        )
        XCTAssertEqual(allInSplash.style, .chipSplash)
        XCTAssertEqual(resolveChipFeedbackCue(actionKind: .allIn, kinematics: allInSplash), .allIn)

        let briskThrow = classifyChipGesture(
            dxDp: 45,
            dyDp: -105,
            vxDpPerSec: 350,
            vyDpPerSec: -980,
            wasButtonOrQuickTap: false,
            draggedOverTable: false,
            isAllIn: false
        )
        XCTAssertEqual(briskThrow.style, .chipSplash)
        XCTAssertEqual(resolveChipFeedbackCue(actionKind: .call, kinematics: briskThrow), .chipSplash)

        let oppBet = ChipGestureKinematics.opponentBet()
        XCTAssertEqual(oppBet.style, .arcedToss)
        XCTAssertEqual(oppBet.feltDurationMs, 540)

        let oppAllIn = ChipGestureKinematics.opponentAllIn()
        XCTAssertEqual(oppAllIn.style, .chipSplash)
        XCTAssertEqual(oppAllIn.feltDurationMs, 720)
    }

    func testPreActionCasinoChipPaletteMatchesCanonicalDenominationTiers() {
        let tiers: [Color] = [
            Color(hex: 0x1E6BB8),
            Color(hex: 0xC62828),
            Color(hex: 0xD99B26),
        ]
        for tierColor in tiers {
            let unarmed = preActionCasinoChipPalette(chipColor: tierColor, isArmed: false)
            let armed = preActionCasinoChipPalette(chipColor: tierColor, isArmed: true)
            XCTAssertEqual(unarmed.bodyColors.count, 3)
            XCTAssertEqual(armed.bodyColors.count, 3)
            XCTAssertEqual(unarmed.bodyColors[1], tierColor)
            XCTAssertEqual(armed.bodyColors[1], tierColor)
            XCTAssertEqual(unarmed.medallionColors.count, 3)
            XCTAssertEqual(armed.medallionColors.count, 3)
            XCTAssertNotEqual(unarmed.medallionColors, armed.medallionColors)
        }
    }

    func testPlo5FeltMatAndTier2FiveCardGeometryAvoidOverlapAndClipping() {
        let narrowMat = computeFeltMatCardSize(matWidthDp: 360, matHeightDp: 180, cardCount: 5, hasContextualPrompt: false)
        XCTAssertGreaterThanOrEqual(narrowMat.width, 52)
        XCTAssertGreaterThan(narrowMat.height, narrowMat.width)

        let roomyMat = computeFeltMatCardSize(matWidthDp: 393, matHeightDp: 210, cardCount: 5, hasContextualPrompt: false)
        XCTAssertGreaterThanOrEqual(roomyMat.width, 52)

        for width: CGFloat in [375, 393] {
            let geo = computeRealWorldTier2Geometry(
                totalWidth: width,
                tier2Height: 200,
                tier2TopY: 320,
                tier2BottomY: 520,
                normX: 0.04,
                normY: 0.5,
                cardCount: 5,
                wheelActive: true,
                avoidWheelOverlap: true,
                targetCardSize: roomyMat
            )
            let cardsLeftEdge = geo.cardsCenterX - geo.totalCardsWidth / 2
            let cardsRightEdge = geo.cardsCenterX + geo.totalCardsWidth / 2
            let wheelRightEdge = geo.restingWheelX + geo.wheelSize
            XCTAssertGreaterThanOrEqual(cardsLeftEdge, wheelRightEdge + 4, "5 cards overlapped wheel on \(width)pt")
            XCTAssertLessThanOrEqual(cardsRightEdge, width - 6, "5 cards clipped right edge on \(width)pt")
            XCTAssertGreaterThanOrEqual(geo.cardWidth + geo.cardSpacing, 20, "Exposed 5-card index strip too narrow on \(width)pt")

            let hiddenGeo = computeRealWorldTier2Geometry(
                totalWidth: width,
                tier2Height: 200,
                tier2TopY: 320,
                tier2BottomY: 520,
                normX: 0.04,
                normY: 0.5,
                cardCount: 5,
                wheelActive: false,
                avoidWheelOverlap: false,
                targetCardSize: roomyMat
            )
            XCTAssertLessThanOrEqual(hiddenGeo.totalCardsWidth, width - 12)
        }
    }
}
