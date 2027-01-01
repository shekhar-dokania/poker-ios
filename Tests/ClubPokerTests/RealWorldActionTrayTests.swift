import SwiftUI
import UIKit
import XCTest
@testable import ClubPoker
@testable import ClubPokerCore

final class RealWorldActionTrayTests: XCTestCase {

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
        XCTAssertEqual(pokerBetChipColor(amount: 20, bigBlind: 20, smallBlind: 10), Color(hex: 0x1E6BB8))
        XCTAssertEqual(pokerBetChipColor(amount: 40, bigBlind: 20, smallBlind: 10), Color(hex: 0x1E6BB8))
        XCTAssertEqual(pokerBetChipColor(amount: 49, bigBlind: 20, smallBlind: 10), Color(hex: 0x1E6BB8))
        XCTAssertEqual(pokerBetChipColor(amount: 50, bigBlind: 20, smallBlind: 10), Color(hex: 0xC62828))
        XCTAssertEqual(pokerBetChipColor(amount: 199, bigBlind: 20, smallBlind: 10), Color(hex: 0xC62828))
        XCTAssertEqual(pokerBetChipColor(amount: 200, bigBlind: 20, smallBlind: 10), Color(hex: 0xD99B26))
        XCTAssertEqual(pokerBetChipColor(amount: 1000, bigBlind: 20, smallBlind: 10), pokerOversizedAllInChipColor)

        let betSpec = computeRealWorldChipSpec(
            toCall: 0,
            currentBet: 0,
            heroStack: 1000,
            selectedRaise: 50,
            maxTotal: 1000,
            bigBlind: 20,
            raiseMode: true,
            canRaise: true,
            displayInBigBlinds: false,
            smallBlind: 10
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

    func testResolveChipFlightAmountAndPotSweepColorAndWheelRingPalette() {
        XCTAssertEqual(
            resolveChipFlightAmount(seatStreetBet: 0, actionAmount: 120, currentBet: 0, bigBlind: 20, isAllIn: false),
            120
        )
        XCTAssertEqual(
            resolveChipFlightAmount(seatStreetBet: 240, actionAmount: 160, currentBet: 240, bigBlind: 20, isAllIn: false),
            240
        )
        XCTAssertEqual(
            resolveChipFlightAmount(seatStreetBet: 0, actionAmount: 0, currentBet: 80, bigBlind: 20, isAllIn: false),
            80
        )
        XCTAssertEqual(
            resolveChipFlightAmount(seatStreetBet: 0, actionAmount: 0, currentBet: 0, bigBlind: 20, isAllIn: true),
            200
        )
        XCTAssertEqual(
            resolveChipFlightAmount(seatStreetBet: 0, actionAmount: 0, currentBet: 0, bigBlind: 20, isAllIn: false),
            20
        )

        XCTAssertEqual(
            resolvePotSweepChipColor(winnerAwardAmount: 40, potTotal: 40, bigBlind: 20),
            Color(hex: 0x1E6BB8)
        )
        XCTAssertEqual(
            resolvePotSweepChipColor(winnerAwardAmount: 100, potTotal: 100, bigBlind: 20),
            Color(hex: 0xC62828)
        )
        XCTAssertEqual(
            resolvePotSweepChipColor(winnerAwardAmount: 200, potTotal: 200, bigBlind: 20),
            Color(hex: 0xD99B26)
        )
        XCTAssertEqual(
            resolvePotSweepChipColor(winnerAwardAmount: 0, potTotal: 80, bigBlind: 20),
            Color(hex: 0xC62828)
        )

        let blueWheel = radialWheelRingPalette(chipColor: Color(hex: 0x1E6BB8))
        let crimsonWheel = radialWheelRingPalette(chipColor: Color(hex: 0xC62828))
        let goldWheel = radialWheelRingPalette(chipColor: Color(hex: 0xD99B26))
        XCTAssertEqual(blueWheel.casingColors.count, 3)
        XCTAssertEqual(crimsonWheel.casingColors.count, 3)
        XCTAssertEqual(goldWheel.casingColors.count, 3)
        XCTAssertNotEqual(blueWheel, crimsonWheel)
        XCTAssertNotEqual(crimsonWheel, goldWheel)
        XCTAssertNotEqual(blueWheel, goldWheel)
    }

    func testOversizedAllInUsesRoyalImperialPurpleTierAcrossChipAndWheel() {
        XCTAssertFalse(isOversizedAllIn(amount: 1000, potTotal: 100, bigBlind: 20, isAllIn: false))
        XCTAssertFalse(isOversizedAllIn(amount: 1000, potTotal: 0, bigBlind: 20, isAllIn: true))
        XCTAssertFalse(isOversizedAllIn(amount: 300, potTotal: 200, bigBlind: 20, isAllIn: true))
        XCTAssertTrue(isOversizedAllIn(amount: 400, potTotal: 200, bigBlind: 20, isAllIn: true))
        XCTAssertTrue(isOversizedAllIn(amount: 2000, potTotal: 100, bigBlind: 20, isAllIn: true))
        XCTAssertFalse(isOversizedAllIn(amount: 79, potTotal: 30, bigBlind: 20, isAllIn: true))
        XCTAssertTrue(isOversizedAllIn(amount: 80, potTotal: 30, bigBlind: 20, isAllIn: true))

        XCTAssertEqual(
            pokerBetChipColor(amount: 40, bigBlind: 20, isOversizedAllIn: true),
            pokerOversizedAllInChipColor
        )

        let oversizedSpec = computeRealWorldChipSpec(
            toCall: 0,
            currentBet: 0,
            heroStack: 1000,
            selectedRaise: 1000,
            maxTotal: 1000,
            bigBlind: 20,
            raiseMode: true,
            canRaise: true,
            displayInBigBlinds: false,
            potTotal: 200
        )
        XCTAssertEqual(oversizedSpec?.actionKind, .allIn)
        XCTAssertEqual(oversizedSpec?.chipColor, pokerOversizedAllInChipColor)

        let normalAllInSpec = computeRealWorldChipSpec(
            toCall: 0,
            currentBet: 0,
            heroStack: 300,
            selectedRaise: 300,
            maxTotal: 300,
            bigBlind: 20,
            raiseMode: true,
            canRaise: true,
            displayInBigBlinds: false,
            potTotal: 200
        )
        XCTAssertEqual(normalAllInSpec?.actionKind, .allIn)
        XCTAssertEqual(normalAllInSpec?.chipColor, Color(hex: 0xD99B26))

        let nonAllInOverbetSpec = computeRealWorldChipSpec(
            toCall: 0,
            currentBet: 0,
            heroStack: 2000,
            selectedRaise: 800,
            maxTotal: 2000,
            bigBlind: 20,
            raiseMode: true,
            canRaise: true,
            displayInBigBlinds: false,
            potTotal: 200,
            minBuyin: 400,
            maxBuyin: 2000,
            smallBlind: 10
        )
        XCTAssertEqual(nonAllInOverbetSpec?.actionKind, .bet)
        XCTAssertEqual(nonAllInOverbetSpec?.chipColor, Color(hex: 0xD99B26))

        let purpleWheel = radialWheelRingPalette(chipColor: pokerOversizedAllInChipColor)
        XCTAssertNotEqual(purpleWheel, radialWheelRingPalette(chipColor: Color(hex: 0x1E6BB8)))
        XCTAssertNotEqual(purpleWheel, radialWheelRingPalette(chipColor: Color(hex: 0xC62828)))
        XCTAssertNotEqual(purpleWheel, radialWheelRingPalette(chipColor: Color(hex: 0xD99B26)))

        let purpleUnarmed = preActionCasinoChipPalette(chipColor: pokerOversizedAllInChipColor, isArmed: false)
        let purpleArmed = preActionCasinoChipPalette(chipColor: pokerOversizedAllInChipColor, isArmed: true)
        XCTAssertEqual(purpleUnarmed.bodyColors[1], pokerOversizedAllInChipColor)
        XCTAssertEqual(purpleArmed.bodyColors[1], pokerOversizedAllInChipColor)
        XCTAssertNotEqual(purpleUnarmed.medallionColors, purpleArmed.medallionColors)
    }

    func testTableChipThresholdsScaleWithBlindsAndBuyinRange() {
        XCTAssertEqual(
            computeTableChipThresholds(bigBlind: 20, minBuyin: 400, maxBuyin: 2000, smallBlind: 10),
            TableChipThresholds(crimsonMin: 50, goldMin: 200, purpleMin: 1000)
        )
        XCTAssertEqual(
            computeTableChipThresholds(bigBlind: 10, minBuyin: 200, maxBuyin: 1000, smallBlind: 5),
            TableChipThresholds(crimsonMin: 25, goldMin: 100, purpleMin: 500)
        )
        XCTAssertEqual(
            computeTableChipThresholds(bigBlind: 50, minBuyin: 1000, maxBuyin: 5000, smallBlind: 25),
            TableChipThresholds(crimsonMin: 100, goldMin: 500, purpleMin: 2500)
        )
        XCTAssertEqual(
            computeTableChipThresholds(bigBlind: 20, minBuyin: 1000, maxBuyin: 12000, smallBlind: 10),
            TableChipThresholds(crimsonMin: 50, goldMin: 200, purpleMin: 5000)
        )
        XCTAssertEqual(
            computeTableChipThresholds(bigBlind: 1000, minBuyin: 0, maxBuyin: 0, smallBlind: 500),
            TableChipThresholds(crimsonMin: 2500, goldMin: 10000, purpleMin: 50000)
        )

        XCTAssertEqual(pokerBetChipColor(amount: 40, bigBlind: 20, minBuyin: 400, maxBuyin: 2000, smallBlind: 10), Color(hex: 0x1E6BB8))
        XCTAssertEqual(pokerBetChipColor(amount: 50, bigBlind: 20, minBuyin: 400, maxBuyin: 2000, smallBlind: 10), Color(hex: 0xC62828))
        XCTAssertEqual(pokerBetChipColor(amount: 200, bigBlind: 20, minBuyin: 400, maxBuyin: 2000, smallBlind: 10), Color(hex: 0xD99B26))
        XCTAssertEqual(pokerBetChipColor(amount: 1000, bigBlind: 20, minBuyin: 400, maxBuyin: 2000, smallBlind: 10), pokerOversizedAllInChipColor)

        XCTAssertEqual(
            resolvePotSweepChipColor(winnerAwardAmount: 40, potTotal: 40, bigBlind: 20, minBuyin: 400, maxBuyin: 2000, smallBlind: 10),
            Color(hex: 0x1E6BB8)
        )
        XCTAssertEqual(
            resolvePotSweepChipColor(winnerAwardAmount: 200, potTotal: 200, bigBlind: 20, minBuyin: 400, maxBuyin: 2000, smallBlind: 10),
            Color(hex: 0xD99B26)
        )
        XCTAssertEqual(
            resolvePotSweepChipColor(winnerAwardAmount: 5000, potTotal: 5000, bigBlind: 20, minBuyin: 1000, maxBuyin: 12000, smallBlind: 10),
            pokerOversizedAllInChipColor
        )

        let base2000 = computeHeroChipStackColumns(stack: 2000, bigBlind: 20, minBuyin: 400, maxBuyin: 2000, smallBlind: 10)

        let bet50Spec = computeRealWorldChipSpec(
            toCall: 0, currentBet: 0, heroStack: 2000, selectedRaise: 50, maxTotal: 2000,
            bigBlind: 20, raiseMode: true, canRaise: true, displayInBigBlinds: false,
            minBuyin: 400, maxBuyin: 2000, smallBlind: 10, heroStreetBet: 0
        )
        let bet50Split = computeHeroStackSplitForBet(baseColumns: base2000, heroStack: 2000, isHeroTurn: true, isSizingOrDragging: true, previewCommitAmount: bet50Spec!.chipsFromStack, smallBlind: 10, bigBlind: 20, maxBuyin: 2000)
        XCTAssertEqual(bet50Spec?.chipColor, Color(hex: 0xC62828))
        XCTAssertEqual(bet50Spec?.stackLayers, 2)
        XCTAssertEqual(bet50Split.betOutColumns.first?.chipColor, Color(hex: 0xC62828))
        XCTAssertEqual(bet50Split.betOutColumns.first?.discCount, 1)

        let callBbSpec = computeRealWorldChipSpec(
            toCall: 30, currentBet: 50, heroStack: 2000, selectedRaise: 80, maxTotal: 2000,
            bigBlind: 20, raiseMode: false, canRaise: true, displayInBigBlinds: false,
            minBuyin: 400, maxBuyin: 2000, smallBlind: 10, heroStreetBet: 20
        )
        let callBbSplit = computeHeroStackSplitForBet(baseColumns: base2000, heroStack: 2000, isHeroTurn: true, isSizingOrDragging: true, previewCommitAmount: callBbSpec!.chipsFromStack, smallBlind: 10, bigBlind: 20, maxBuyin: 2000)
        XCTAssertEqual(callBbSpec?.chipsFromStack, 30)
        XCTAssertEqual(callBbSpec?.chipColor, Color(hex: 0x1E6BB8))
        XCTAssertEqual(callBbSpec?.stackLayers, 1)
        XCTAssertEqual(callBbSplit.betOutColumns.first?.chipColor, Color(hex: 0x1E6BB8))
        XCTAssertEqual(callBbSplit.betOutColumns.first?.discCount, 3)

        let raiseSbSpec = computeRealWorldChipSpec(
            toCall: 10, currentBet: 20, heroStack: 2000, selectedRaise: 60, maxTotal: 2000,
            bigBlind: 20, raiseMode: true, canRaise: true, displayInBigBlinds: false,
            minBuyin: 400, maxBuyin: 2000, smallBlind: 10, heroStreetBet: 10
        )
        let raiseSbSplit = computeHeroStackSplitForBet(baseColumns: base2000, heroStack: 2000, isHeroTurn: true, isSizingOrDragging: true, previewCommitAmount: raiseSbSpec!.chipsFromStack, smallBlind: 10, bigBlind: 20, maxBuyin: 2000)
        XCTAssertEqual(raiseSbSpec?.chipsFromStack, 50)
        XCTAssertEqual(raiseSbSpec?.chipColor, Color(hex: 0xC62828))
        XCTAssertEqual(raiseSbSplit.betOutColumns.first?.chipColor, Color(hex: 0xC62828))
        XCTAssertEqual(raiseSbSplit.betOutColumns.first?.discCount, 1)
    }

    func testHeroChipStackColumnsDisplayStackAndAnchorWorkAcrossTableTypes() {
        XCTAssertEqual(computeTableChipDenominations(smallBlind: 10, bigBlind: 20, maxBuyin: 2000), TableChipDenominations(blue: 10, crimson: 50, gold: 200, purple: 1000))
        XCTAssertEqual(computeTableChipDenominations(smallBlind: 5, bigBlind: 10, maxBuyin: 1000), TableChipDenominations(blue: 5, crimson: 25, gold: 100, purple: 500))
        XCTAssertEqual(computeTableChipDenominations(smallBlind: 25, bigBlind: 50, maxBuyin: 5000), TableChipDenominations(blue: 25, crimson: 100, gold: 500, purple: 2500))
        XCTAssertEqual(computeTableChipDenominations(smallBlind: 1, bigBlind: 2, maxBuyin: 200), TableChipDenominations(blue: 1, crimson: 5, gold: 20, purple: 100))
        XCTAssertEqual(formatChipDenomLabel(10), "10")
        XCTAssertEqual(formatChipDenomLabel(200), "200")
        XCTAssertEqual(formatChipDenomLabel(1000), "1K")
        XCTAssertEqual(formatChipDenomLabel(2500), "2.5K")

        XCTAssertTrue(computeHeroChipStackColumns(stack: 0, bigBlind: 20, minBuyin: 400, maxBuyin: 2000, smallBlind: 10).isEmpty)

        for stack: Int64 in [400, 1000, 1450, 2000, 5000] {
            let cols = computeHeroChipStackColumns(stack: stack, bigBlind: 20, minBuyin: 400, maxBuyin: 2000, smallBlind: 10)
            let totalValue = cols.reduce(Int64(0)) { $0 + Int64($1.discCount) * $1.denomValue }
            XCTAssertEqual(totalValue, stack, "Stack \(stack) must be exactly countable from physical chips")
        }

        XCTAssertEqual(computeHeroDisplayStack(heroStack: 1000, isHeroTurn: false, isSizingOrDragging: true, previewCommitAmount: 400), 1000)
        XCTAssertEqual(computeHeroDisplayStack(heroStack: 1000, isHeroTurn: true, isSizingOrDragging: false, previewCommitAmount: 400), 1000)
        XCTAssertEqual(computeHeroDisplayStack(heroStack: 1000, isHeroTurn: true, isSizingOrDragging: true, previewCommitAmount: 400), 600)
        XCTAssertEqual(computeHeroDisplayStack(heroStack: 1000, isHeroTurn: true, isSizingOrDragging: true, previewCommitAmount: 1500), 0)
    }

    func testHeroStackSplitForBetConservesChipsAndShrinksMonotonically() {
        let base = computeHeroChipStackColumns(stack: 2000, bigBlind: 20, minBuyin: 400, maxBuyin: 2000, smallBlind: 10)
        XCTAssertEqual(base.reduce(Int64(0)) { $0 + Int64($1.discCount) * $1.denomValue }, 2000)

        let restSplit = computeHeroStackSplitForBet(
            baseColumns: base,
            heroStack: 2000,
            isHeroTurn: true,
            isSizingOrDragging: false,
            previewCommitAmount: 60,
            smallBlind: 10,
            bigBlind: 20,
            maxBuyin: 2000
        )
        XCTAssertEqual(restSplit.remainingColumns, base)
        XCTAssertTrue(restSplit.betOutColumns.isEmpty)

        for commit: Int64 in [60, 250, 500, 1250, 2000] {
            let split = computeHeroStackSplitForBet(
                baseColumns: base,
                heroStack: 2000,
                isHeroTurn: true,
                isSizingOrDragging: true,
                previewCommitAmount: commit,
                smallBlind: 10,
                bigBlind: 20,
                maxBuyin: 2000
            )
            let betVal = split.betOutColumns.reduce(Int64(0)) { $0 + Int64($1.discCount) * $1.denomValue }
            let remVal = split.remainingColumns.reduce(Int64(0)) { $0 + Int64($1.discCount) * $1.denomValue }
            XCTAssertEqual(betVal, commit, "betOut value must equal commit=\(commit)")
            XCTAssertEqual(remVal, 2000 - commit, "remaining value must equal 2000-\(commit)")
        }

        let changeBase: [HeroChipStackColumn] = [
            HeroChipStackColumn(chipColor: pokerOversizedAllInChipColor, discCount: 1, denomValue: 1000),
            HeroChipStackColumn(chipColor: Color(hex: 0xC62828), discCount: 1, denomValue: 50),
            HeroChipStackColumn(chipColor: Color(hex: 0x1E6BB8), discCount: 2, denomValue: 10),
        ]
        let changeSplit = computeHeroStackSplitForBet(
            baseColumns: changeBase,
            heroStack: 1070,
            isHeroTurn: true,
            isSizingOrDragging: true,
            previewCommitAmount: 300,
            smallBlind: 10,
            bigBlind: 20,
            maxBuyin: 2000
        )
        XCTAssertEqual(changeSplit.betOutColumns.reduce(Int64(0)) { $0 + Int64($1.discCount) * $1.denomValue }, 300)
        XCTAssertEqual(changeSplit.remainingColumns.reduce(Int64(0)) { $0 + Int64($1.discCount) * $1.denomValue }, 770)
    }

    func testHeroChipStackAnchorMatchesOptionAPokerSeatLayout() {

        XCTAssertEqual(snapWheelDockSide(0.0).x, 0.0, accuracy: 0.0001)
        XCTAssertEqual(snapWheelDockSide(0.49).x, 0.0, accuracy: 0.0001)
        XCTAssertEqual(snapWheelDockSide(0.49).y, 1.0, accuracy: 0.0001)
        XCTAssertEqual(snapWheelDockSide(0.5).x, 1.0, accuracy: 0.0001)
        XCTAssertEqual(snapWheelDockSide(1.0).x, 1.0, accuracy: 0.0001)
        XCTAssertEqual(snapWheelDockSide(1.0).y, 1.0, accuracy: 0.0001)

        let fullAnchor = computeHeroChipStackAnchor(
            totalWidth: 393,
            tier2TopY: 460,
            tier2BottomY: 690,
            wheelCenterX: 300,
            wheelCenterY: 580,
            wheelSize: 166,
            isWheelOrPreActionVisible: false,
            cardsLeftX: 120,
            cardsRightX: 270
        )
        XCTAssertFalse(fullAnchor.isCompact)
        XCTAssertEqual(fullAnchor.centerX, 196.5, accuracy: 0.1)
        XCTAssertGreaterThanOrEqual(fullAnchor.scale, 0.84)
        XCTAssertLessThanOrEqual(fullAnchor.scale, 1.0)
        XCTAssertGreaterThanOrEqual(fullAnchor.centerY - 42 * fullAnchor.scale, 460)

        let wheelRightAnchor = computeHeroChipStackAnchor(
            totalWidth: 393,
            tier2TopY: 460,
            tier2BottomY: 690,
            wheelCenterX: 302,
            wheelCenterY: 580,
            wheelSize: 166,
            isWheelOrPreActionVisible: true,
            cardsLeftX: 30,
            cardsRightX: 190
        )
        XCTAssertFalse(wheelRightAnchor.isCompact)
        XCTAssertLessThanOrEqual(wheelRightAnchor.centerX + 40, 302 - 166 / 2)

        let wheelLeftAnchor = computeHeroChipStackAnchor(
            totalWidth: 393,
            tier2TopY: 460,
            tier2BottomY: 690,
            wheelCenterX: 91,
            wheelCenterY: 580,
            wheelSize: 166,
            isWheelOrPreActionVisible: true,
            cardsLeftX: 200,
            cardsRightX: 360
        )
        XCTAssertFalse(wheelLeftAnchor.isCompact)
        XCTAssertGreaterThanOrEqual(wheelLeftAnchor.centerX - 40, 91 + 166 / 2)

        let compactAnchor = computeHeroChipStackAnchor(
            totalWidth: 393,
            tier2TopY: 520,
            tier2BottomY: 660,
            wheelCenterX: 302,
            wheelCenterY: 590,
            wheelSize: 132,
            isWheelOrPreActionVisible: true,
            cardsLeftX: 30,
            cardsRightX: 190
        )
        XCTAssertTrue(compactAnchor.isCompact)
        XCTAssertGreaterThanOrEqual(compactAnchor.scale, 0.68)
        XCTAssertLessThanOrEqual(compactAnchor.scale, 0.85)
    }

    func testPlo5FeltMatAndTier2FiveCardGeometryAvoidOverlapAndClipping() {
        let narrowMat = computeFeltMatCardSize(matWidthDp: 360, matHeightDp: 180, cardCount: 5, hasContextualPrompt: false)
        XCTAssertGreaterThanOrEqual(narrowMat.width, 52)
        XCTAssertGreaterThan(narrowMat.height, narrowMat.width)

        let roomyMat = computeFeltMatCardSize(matWidthDp: 393, matHeightDp: 210, cardCount: 5, hasContextualPrompt: false)
        XCTAssertGreaterThanOrEqual(roomyMat.width, 52)

        for width: CGFloat in [360, 375, 393, 430] {
            for height: CGFloat in [140, 200, 230, 265] {
                for cardCount in [2, 4, 5] {
                    let chipZoneH = computeHeroChipStackZoneHeightDp(playHeightDp: height, reserveChipStackSpace: true)
                    let idleGeo = computeRealWorldTier2Geometry(
                        totalWidth: width,
                        tier2Height: height,
                        tier2TopY: 320,
                        tier2BottomY: 320 + height,
                        normX: 0.04,
                        normY: 0.5,
                        cardCount: cardCount,
                        wheelActive: false,
                        avoidWheelOverlap: true,
                        reserveChipStackSpace: true,
                        targetCardSize: roomyMat
                    )
                    XCTAssertEqual(idleGeo.cardsCenterX, width / 2, accuracy: 0.01)
                    XCTAssertLessThanOrEqual(idleGeo.totalCardsWidth, width - 12)
                    let idleCardsTop = idleGeo.cardsCenterY - idleGeo.cardHeight / 2
                    XCTAssertGreaterThanOrEqual(idleCardsTop, chipZoneH - 0.5, "Off-turn cards overlapped chip zone on \(width)x\(height) c=\(cardCount)")
                    if cardCount <= 2 {
                        XCTAssertLessThanOrEqual(idleGeo.cardHeight, 128.01)
                    }

                    let noStackGeo = computeRealWorldTier2Geometry(
                        totalWidth: width,
                        tier2Height: height,
                        tier2TopY: 320,
                        tier2BottomY: 320 + height,
                        normX: 0.04,
                        normY: 0.5,
                        cardCount: cardCount,
                        wheelActive: false,
                        reserveChipStackSpace: false,
                        targetCardSize: roomyMat
                    )
                    XCTAssertEqual(noStackGeo.cardsCenterY, height / 2, accuracy: 0.01)

                    for sideNormX: Float in [0.0, 1.0] {
                        let geo = computeRealWorldTier2Geometry(
                            totalWidth: width,
                            tier2Height: height,
                            tier2TopY: 320,
                            tier2BottomY: 320 + height,
                            normX: sideNormX,
                            normY: 0.2,
                            cardCount: cardCount,
                            wheelActive: true,
                            avoidWheelOverlap: false,
                            reserveChipStackSpace: true,
                            targetCardSize: roomyMat
                        )
                        let cardsLeft = geo.cardsCenterX - geo.totalCardsWidth / 2
                        let cardsRight = geo.cardsCenterX + geo.totalCardsWidth / 2
                        let cardsTop = geo.cardsCenterY - geo.cardHeight / 2
                        let wheelRight = geo.restingWheelX + geo.wheelSize
                        let wheelCenterX = geo.restingWheelX + geo.wheelSize / 2

                        XCTAssertGreaterThanOrEqual(cardsTop, chipZoneH - 0.5, "On-turn cards overlapped chip zone on \(width)x\(height) c=\(cardCount) s=\(sideNormX)")
                        XCTAssertGreaterThanOrEqual(cardsLeft, 7.9, "Cards clipped left on \(width)x\(height) c=\(cardCount) s=\(sideNormX)")
                        XCTAssertLessThanOrEqual(cardsRight, width - 7.9, "Cards clipped right on \(width)x\(height) c=\(cardCount) s=\(sideNormX)")
                        XCTAssertTrue(cardsRight <= geo.restingWheelX + 0.5 || cardsLeft >= wheelRight - 0.5, "Cards overlapped wheel on \(width)x\(height) c=\(cardCount) s=\(sideNormX)")

                        let stackAnchor = computeHeroChipStackAnchor(
                            totalWidth: width,
                            tier2TopY: 320,
                            tier2BottomY: 320 + height,
                            wheelCenterX: wheelCenterX,
                            wheelCenterY: geo.restingWheelY + geo.wheelSize / 2,
                            wheelSize: geo.wheelSize,
                            isWheelOrPreActionVisible: true,
                            cardsLeftX: cardsLeft,
                            cardsRightX: cardsRight
                        )
                        if sideNormX >= 0.5 {
                            XCTAssertLessThanOrEqual(stackAnchor.centerX, geo.restingWheelX - 40, "Stacks too close to right wheel on \(width)x\(height)")
                        } else {
                            XCTAssertGreaterThanOrEqual(stackAnchor.centerX, wheelRight + 40, "Stacks too close to left wheel on \(width)x\(height)")
                        }
                    }
                }
            }
        }
    }

    func testPloShowdownCardsMaintainClearanceBelowHeroChipStack() {
        let width: CGFloat = 393
        for cardCount in [4, 5] {
            for playH in [CGFloat(120), 150, 180, 220] {
                let targetCardSize = computeFeltMatCardSize(
                    matWidthDp: Float(width),
                    matHeightDp: Float(playH),
                    cardCount: cardCount,
                    hasContextualPrompt: true
                )
                let geo = computeRealWorldTier2Geometry(
                    totalWidth: width,
                    tier2Height: playH,
                    tier2TopY: 0,
                    tier2BottomY: playH,
                    normX: 0.9,
                    normY: 0.9,
                    cardCount: cardCount,
                    wheelActive: false,
                    avoidWheelOverlap: false,
                    reserveChipStackSpace: true,
                    targetCardSize: targetCardSize
                )
                let anchor = computeHeroChipStackAnchor(
                    totalWidth: width,
                    tier2TopY: 0,
                    tier2BottomY: playH,
                    wheelCenterX: 0,
                    wheelCenterY: 0,
                    wheelSize: 0,
                    isWheelOrPreActionVisible: false,
                    cardsLeftX: geo.cardsCenterX - geo.totalCardsWidth / 2,
                    cardsRightX: geo.cardsCenterX + geo.totalCardsWidth / 2
                )
                let halfBox: CGFloat = (anchor.isCompact ? 33 : 42) * anchor.scale
                let stackBottomY = anchor.centerY + halfBox
                let cardsTopY = geo.cardsCenterY - geo.cardHeight / 2
                XCTAssertLessThanOrEqual(
                    stackBottomY,
                    cardsTopY - 10,
                    "PLO\(cardCount) playH=\(playH): stackBottomY=\(stackBottomY) must clear cardsTopY=\(cardsTopY) by >=10dp"
                )
            }
        }
    }

    func testBetLaunchChipTrainMatchesExactBetSizeAndTimingIsTrainStructured() {
        // 10/20 blinds -> denoms: 10 (Blue), 50 (Crimson), 200 (Gold), 1000 (Purple)
        let c20 = computeBetChipColumns(amount: 20, smallBlind: 10, bigBlind: 20, maxBuyin: 2000)
        XCTAssertEqual(c20.count, 1)
        XCTAssertEqual(c20[0].discCount, 2)
        XCTAssertEqual(c20[0].denomValue, 10)

        let c60 = computeBetChipColumns(amount: 60, smallBlind: 10, bigBlind: 20, maxBuyin: 2000)
        XCTAssertEqual(c60.map(\.denomValue), [50, 10])
        XCTAssertEqual(c60.map(\.discCount), [1, 1])

        let c200 = computeBetChipColumns(amount: 200, smallBlind: 10, bigBlind: 20, maxBuyin: 2000)
        XCTAssertEqual(c200.map(\.denomValue), [200])
        XCTAssertEqual(c200.map(\.discCount), [1])

        let c500 = computeBetChipColumns(amount: 500, smallBlind: 10, bigBlind: 20, maxBuyin: 2000)
        XCTAssertEqual(c500.map(\.denomValue), [200, 50])
        XCTAssertEqual(c500.map(\.discCount), [2, 2])

        let base2000 = computeHeroChipStackColumns(stack: 2000, bigBlind: 20, minBuyin: 400, maxBuyin: 2000, smallBlind: 10)

        let split60 = computeHeroStackSplitForBet(baseColumns: base2000, heroStack: 2000, isHeroTurn: true, isSizingOrDragging: true, previewCommitAmount: 60, smallBlind: 10, bigBlind: 20, maxBuyin: 2000)
        let train60 = buildBetLaunchChipTrain(betOutColumns: split60.betOutColumns, fallbackColor: Color(hex: 0x1E6BB8))
        XCTAssertEqual(train60.map(\.denomLabel), ["50", "10"])

        let split200 = computeHeroStackSplitForBet(baseColumns: base2000, heroStack: 2000, isHeroTurn: true, isSizingOrDragging: true, previewCommitAmount: 200, smallBlind: 10, bigBlind: 20, maxBuyin: 2000)
        let train200 = buildBetLaunchChipTrain(betOutColumns: split200.betOutColumns, fallbackColor: Color(hex: 0x1E6BB8))
        XCTAssertEqual(train200.map(\.denomLabel), ["200"])

        let split500 = computeHeroStackSplitForBet(baseColumns: base2000, heroStack: 2000, isHeroTurn: true, isSizingOrDragging: true, previewCommitAmount: 500, smallBlind: 10, bigBlind: 20, maxBuyin: 2000)
        let train500 = buildBetLaunchChipTrain(betOutColumns: split500.betOutColumns, fallbackColor: Color(hex: 0x1E6BB8))
        XCTAssertEqual(train500.count, 4)

        let splitAllIn = computeHeroStackSplitForBet(baseColumns: base2000, heroStack: 2000, isHeroTurn: true, isSizingOrDragging: true, previewCommitAmount: 2000, smallBlind: 10, bigBlind: 20, maxBuyin: 2000)
        let trainAllIn = buildBetLaunchChipTrain(betOutColumns: splitAllIn.betOutColumns, fallbackColor: Color(hex: 0x1E6BB8))
        XCTAssertEqual(trainAllIn.count, 13)

        let fallback = buildBetLaunchChipTrain(betOutColumns: [], fallbackColor: Color(hex: 0xD99B26))
        XCTAssertEqual(fallback.count, 1)
        XCTAssertEqual(fallback[0].chipColor, Color(hex: 0xD99B26))

        for n in [1, 2, 4, 13] {
            let timing = computeChipTrainTiming(chipCount: n)
            XCTAssertTrue((240...560).contains(timing.totalDurationMs), "totalDurationMs=\(timing.totalDurationMs) out of range for n=\(n)")
            var prevDelay: CGFloat = -1
            for i in 0..<n {
                let d = timing.chipDelayFraction(index: i)
                XCTAssertGreaterThan(d, prevDelay, "delay not monotonic for n=\(n) i=\(i)")
                prevDelay = d
            }
            let lastEnd = timing.chipDelayFraction(index: n - 1) + timing.flightSpanFraction
            XCTAssertLessThanOrEqual(lastEnd, 1.01, "lastEnd=\(lastEnd) > 1.01 for n=\(n)")
        }
    }

    func testChipShuffleHandAndRifflePosesPreserveRealChipsAndInterleaveCleanly() {
        let base2000 = computeHeroChipStackColumns(stack: 2000, bigBlind: 20, minBuyin: 400, maxBuyin: 2000, smallBlind: 10)
        let validLabels = Set(base2000.map { formatChipDenomLabel($0.denomValue) })
        let hand = buildChipShuffleHand(columns: base2000)
        XCTAssertTrue((1...5).contains(hand.left.count))
        XCTAssertTrue((1...5).contains(hand.right.count))
        XCTAssertLessThanOrEqual(hand.totalCount, 10)
        XCTAssertTrue(hand.left.allSatisfy { $0.denomLabel.map(validLabels.contains) ?? false })
        XCTAssertTrue(hand.right.allSatisfy { $0.denomLabel.map(validLabels.contains) ?? false })
        XCTAssertLessThanOrEqual(abs(hand.left.count - hand.right.count), 1)

        let singleCol = [HeroChipStackColumn(chipColor: Color(hex: 0x1E6BB8), discCount: 7, denomValue: 10)]
        let singleHand = buildChipShuffleHand(columns: singleCol)
        XCTAssertEqual(singleHand.left.count, 4)
        XCTAssertEqual(singleHand.right.count, 3)
        XCTAssertFalse(singleHand.isSingleChipRoll)

        let oneChip = [HeroChipStackColumn(chipColor: Color(hex: 0x1E6BB8), discCount: 1, denomValue: 10)]
        let rollHand = buildChipShuffleHand(columns: oneChip)
        XCTAssertTrue(rollHand.isSingleChipRoll)
        for p in [CGFloat(0), CGFloat(0.5), CGFloat(1)] {
            let poses = computeChipShuffleDiscPoses(hand: rollHand, cycleProgress: p, chipRadius: 19, stepY: 3.5)
            XCTAssertEqual(poses.count, 1)
        }

        let splitPoses = computeChipShuffleDiscPoses(hand: hand, cycleProgress: 0.20, chipRadius: 19, stepY: 3.5)
        XCTAssertEqual(splitPoses.count, hand.totalCount)
        XCTAssertTrue(splitPoses.contains { $0.offsetX < -10 })
        XCTAssertTrue(splitPoses.contains { $0.offsetX > 10 })

        let liftPoses = computeChipShuffleDiscPoses(hand: hand, cycleProgress: 0.38, chipRadius: 19, stepY: 3.5)
        XCTAssertTrue(liftPoses.allSatisfy { $0.liftAmount > 5 })

        let interleavePoses = computeChipShuffleDiscPoses(hand: hand, cycleProgress: 0.65, chipRadius: 19, stepY: 3.5)
        XCTAssertEqual(interleavePoses.count, hand.totalCount)

        let settlePoses = computeChipShuffleDiscPoses(hand: hand, cycleProgress: 0.95, chipRadius: 19, stepY: 3.5)
        XCTAssertTrue(settlePoses.allSatisfy { $0.offsetX == 0 })
        XCTAssertEqual(settlePoses.filter(\.showDenomLabel).count, 1)

        XCTAssertEqual(computeChipShufflePopFactor(cycleIndex: 0, cycleProgress: 0, isHolding: true), 0, accuracy: 0.0001)
        XCTAssertEqual(computeChipShufflePopFactor(cycleIndex: 0, cycleProgress: 0.5, isHolding: true), 1, accuracy: 0.0001)
        XCTAssertEqual(computeChipShufflePopFactor(cycleIndex: 1, cycleProgress: 0.05, isHolding: true), 1, accuracy: 0.0001)
        XCTAssertLessThan(computeChipShufflePopFactor(cycleIndex: 0, cycleProgress: 0.90, isHolding: false), 1)
        XCTAssertEqual(computeChipShufflePopFactor(cycleIndex: 0, cycleProgress: 1.0, isHolding: false), 0, accuracy: 0.0001)

        // In-place wheel/pre-bet hold shuffle never pops vertically
        for p in [CGFloat(0), 0.5, 0.9, 1.0] {
            XCTAssertEqual(computeChipShufflePopFactor(cycleIndex: 0, cycleProgress: p, isHolding: true, inPlace: true), 0, accuracy: 0.0001)
            XCTAssertEqual(computeChipShufflePopFactor(cycleIndex: 1, cycleProgress: p, isHolding: false, inPlace: true), 0, accuracy: 0.0001)
        }

        // Hold-to-shuffle gate for betting wheel & pre-bet chip
        XCTAssertFalse(shouldTriggerWheelHoldShuffle(holdDurationMs: WHEEL_HOLD_SHUFFLE_MS - 1, maxTravelPx: 0, slopPx: 14, isMoving: false, canShuffle: true))
        XCTAssertTrue(shouldTriggerWheelHoldShuffle(holdDurationMs: WHEEL_HOLD_SHUFFLE_MS, maxTravelPx: 4, slopPx: 14, isMoving: false, canShuffle: true))
        XCTAssertFalse(shouldTriggerWheelHoldShuffle(holdDurationMs: WHEEL_HOLD_SHUFFLE_MS, maxTravelPx: 15, slopPx: 14, isMoving: false, canShuffle: true))
        XCTAssertFalse(shouldTriggerWheelHoldShuffle(holdDurationMs: WHEEL_HOLD_SHUFFLE_MS, maxTravelPx: 4, slopPx: 14, isMoving: true, canShuffle: true))
        XCTAssertFalse(shouldTriggerWheelHoldShuffle(holdDurationMs: WHEEL_HOLD_SHUFFLE_MS, maxTravelPx: 4, slopPx: 14, isMoving: false, canShuffle: false))

        // Tier 1 reserved floor ensures Muck / Show All, RIT, and Rabbit Hunt clear Hero's chip stacks
        XCTAssertEqual(computeMinTier1HeightDp(showSittingOutCta: false, showMuckPending: false, showRitPrompt: false, showRabbitHunt: false, hasTier1: false), 0, accuracy: 0.0001)
        XCTAssertEqual(computeMinTier1HeightDp(showSittingOutCta: false, showMuckPending: false, showRitPrompt: false, showRabbitHunt: false, hasTier1: true), 44, accuracy: 0.0001)
        XCTAssertEqual(computeMinTier1HeightDp(showSittingOutCta: true, showMuckPending: false, showRitPrompt: false, showRabbitHunt: false, hasTier1: true), 52, accuracy: 0.0001)
        XCTAssertEqual(computeMinTier1HeightDp(showSittingOutCta: false, showMuckPending: true, showRitPrompt: false, showRabbitHunt: false, hasTier1: true), 74, accuracy: 0.0001)
        XCTAssertEqual(computeMinTier1HeightDp(showSittingOutCta: false, showMuckPending: false, showRitPrompt: true, showRabbitHunt: false, hasTier1: true), 74, accuracy: 0.0001)
        XCTAssertEqual(computeMinTier1HeightDp(showSittingOutCta: false, showMuckPending: true, showRitPrompt: false, showRabbitHunt: true, hasTier1: true), 108, accuracy: 0.0001)
    }

    func testProCardFaceMetricsPreventOverlapAcrossAllCardSizes() {
        // Mini opponent & community board cards use clean 2-element centered layout (zero duplicate suits)
        for (w, h) in [(CGFloat(24), CGFloat(34)), (46, 66)] {
            let centered = computeProCardFaceMetrics(width: w, height: h, isTen: false, style: .auto)
            XCTAssertTrue(centered.isCenteredTwoElement, "Expected centered 2-element layout on \(w)x\(h)")
            XCTAssertEqual(centered.heroSuitDp, 0, accuracy: 0.0001)
            let contentH = centered.rankFontSp + centered.indexGapDp + centered.indexSuitDp
            XCTAssertLessThanOrEqual(contentH, h - centered.padTopDp - centered.padBottomDp + 2, "Centered content overflows \(w)x\(h)")
        }

        // Hero hole cards use clean 2-element GGPoker/ClubGG style (top-left bold rank + single centered lower suit)
        for (w, h) in [(CGFloat(46), CGFloat(74)), (58, 84), (74, 106), (92, 122), (115, 156)] {
            let ace = computeProCardFaceMetrics(width: w, height: h, isTen: false, style: .holeJumbo)
            let ten = computeProCardFaceMetrics(width: w, height: h, isTen: true, style: .holeJumbo)
            XCTAssertFalse(ace.isCenteredTwoElement)
            XCTAssertFalse(ten.isCenteredTwoElement)
            XCTAssertLessThan(ten.rankFontSp, ace.rankFontSp)
            XCTAssertLessThan(ten.rankLetterSpacingEm, ace.rankLetterSpacingEm)
            for m in [ace, ten] {
                XCTAssertEqual(m.indexSuitDp, 0, accuracy: 0.0001, "No duplicate small suit on hole card \(w)x\(h)")
                XCTAssertGreaterThan(m.heroSuitDp, 0, "Expected non-zero hero suit on \(w)x\(h)")
                let leftRailRight = m.padStartDp + m.indexColumnWidthDp
                XCTAssertLessThanOrEqual(leftRailRight, w * 0.50, "Left index rail exceeds 50% on \(w)x\(h)")
                let rankBottom = m.padTopDp + m.rankFontSp
                let heroSuitTop = h - m.padBottomDp - m.heroSuitDp
                XCTAssertLessThanOrEqual(rankBottom + 4.0, heroSuitTop, "Insufficient vertical clearance on \(w)x\(h)")
            }
        }
    }

    func testRotaryWheel360DeltaVelocitySoftStopCallDetentAndCustomPresets() {
        XCTAssertEqual(normalizeSignedAngleDeltaDeg(prevDeg: 359, nextDeg: 1), 2, accuracy: 0.0001)
        XCTAssertEqual(normalizeSignedAngleDeltaDeg(prevDeg: 1, nextDeg: 359), -2, accuracy: 0.0001)
        XCTAssertEqual(normalizeSignedAngleDeltaDeg(prevDeg: 10, nextDeg: 25), 15, accuracy: 0.0001)

        let slow = computeRotaryWheelStep(
            currentAmount: 60,
            direction: 1,
            angularSpeedDegPerSec: 80,
            sensitivity: .balanced,
            minRaise: 40,
            maxTotal: 2000,
            potRaiseAmount: 200,
            currentBet: 20,
            bigBlind: 20,
            smallBlind: 10,
            isPlo4: false,
            toCall: 0,
            raiseMode: true,
            softStopConsumed: false
        )
        let fast = computeRotaryWheelStep(
            currentAmount: 60,
            direction: 1,
            angularSpeedDegPerSec: 500,
            sensitivity: .fast,
            minRaise: 40,
            maxTotal: 2000,
            potRaiseAmount: 600,
            currentBet: 20,
            bigBlind: 20,
            smallBlind: 10,
            isPlo4: false,
            toCall: 0,
            raiseMode: true,
            softStopConsumed: false
        )
        XCTAssertGreaterThan(fast.amount - 60, slow.amount - 60)

        let stop = computeRotaryWheelStep(
            currentAmount: 190,
            direction: 1,
            angularSpeedDegPerSec: 500,
            sensitivity: .fast,
            minRaise: 40,
            maxTotal: 2000,
            potRaiseAmount: 200,
            currentBet: 20,
            bigBlind: 20,
            smallBlind: 10,
            isPlo4: false,
            toCall: 0,
            raiseMode: true,
            softStopConsumed: false
        )
        XCTAssertTrue(stop.hitPotSoftStop)
        XCTAssertEqual(stop.amount, 200)

        let pastStop = computeRotaryWheelStep(
            currentAmount: 190,
            direction: 1,
            angularSpeedDegPerSec: 500,
            sensitivity: .fast,
            minRaise: 40,
            maxTotal: 2000,
            potRaiseAmount: 200,
            currentBet: 20,
            bigBlind: 20,
            smallBlind: 10,
            isPlo4: false,
            toCall: 0,
            raiseMode: true,
            softStopConsumed: true
        )
        XCTAssertFalse(pastStop.hitPotSoftStop)
        XCTAssertGreaterThan(pastStop.amount, 200)

        let toCallRes = computeRotaryWheelStep(
            currentAmount: 40,
            direction: -1,
            angularSpeedDegPerSec: 80,
            sensitivity: .balanced,
            minRaise: 40,
            maxTotal: 2000,
            potRaiseAmount: 200,
            currentBet: 20,
            bigBlind: 20,
            smallBlind: 10,
            isPlo4: false,
            toCall: 20,
            raiseMode: true,
            softStopConsumed: false
        )
        XCTAssertFalse(toCallRes.raiseMode)
        XCTAssertTrue(toCallRes.crossedToCall)

        let toRaiseRes = computeRotaryWheelStep(
            currentAmount: 40,
            direction: 1,
            angularSpeedDegPerSec: 80,
            sensitivity: .balanced,
            minRaise: 40,
            maxTotal: 2000,
            potRaiseAmount: 200,
            currentBet: 20,
            bigBlind: 20,
            smallBlind: 10,
            isPlo4: false,
            toCall: 20,
            raiseMode: false,
            softStopConsumed: false
        )
        XCTAssertTrue(toRaiseRes.raiseMode)
        XCTAssertEqual(toRaiseRes.amount, 40)

        XCTAssertEqual(formatCallPotOddsBadge(toCall: 50, potTotal: 200, bigBlind: 20, displayInBigBlinds: false), "Call 50 • 20% Odds")

        let customPre = computeBetSizingPresets(
            street: .preflop,
            currentBet: 20,
            potTotal: 30,
            bigBlind: 20,
            minRaise: 40,
            maxTotal: 2000,
            smallBlind: 10,
            customPreflopMultipliers: [2.5, 3.0, 4.0]
        )
        XCTAssertEqual(customPre.map(\.label), ["2.5x", "3x", "4x", "All-In"])

        let customPost = computeBetSizingPresets(
            street: .flop,
            currentBet: 0,
            potTotal: 200,
            bigBlind: 20,
            minRaise: 20,
            maxTotal: 2000,
            smallBlind: 10,
            customPostflopPotPcts: [25, 67, 125]
        )
        XCTAssertEqual(customPost.map(\.label), ["25%", "67%", "125%", "Pot", "All-In"])
    }

    func testPloWheelPresetsSteppingHalfPotDetentBadgesAndPrimaryLandmark() {
        // 1. PLO presets filter NLH overbets (>= 100%) and keep clean % wedges
        let ploOpen = computeBetSizingPresets(
            street: .flop,
            currentBet: 0,
            potTotal: 1000,
            bigBlind: 20,
            minRaise: 20,
            maxTotal: 1000,
            allowAllIn: false,
            variant: .plo4,
            smallBlind: 10,
            customPostflopPotPcts: [25, 67, 125]
        )
        XCTAssertEqual(ploOpen.map(\.label), ["25%", "67%", "Pot"])
        XCTAssertEqual(ploOpen.map(\.amount), [250, 670, 1000])

        let ploFacing = computeBetSizingPresets(
            street: .flop,
            currentBet: 100,
            potTotal: 300,
            bigBlind: 20,
            minRaise: 200,
            maxTotal: 500,
            allowAllIn: false,
            variant: .plo4,
            playerStreetBet: 0,
            smallBlind: 10
        )
        XCTAssertEqual(ploFacing.map(\.label), ["50%", "75%", "Pot"])
        let ploFacingWedges = buildRadialPresetWedges(toCall: 100, presets: ploFacing)
        XCTAssertEqual(ploFacingWedges.map(\.label), ["Call", "50%", "75%", "Pot"])

        let ploShortAllIn = computeBetSizingPresets(
            street: .flop,
            currentBet: 0,
            potTotal: 1000,
            bigBlind: 20,
            minRaise: 20,
            maxTotal: 600,
            allowAllIn: true,
            variant: .plo4,
            smallBlind: 10
        )
        XCTAssertEqual(ploShortAllIn.last?.label, "All-In")
        XCTAssertEqual(ploShortAllIn.last?.amount, 600)

        // 2. Pot-scaled +/- step: 1 BB for small pots (<= 10 BB), 5% Pot for large pots
        XCTAssertEqual(
            computeAdaptiveStepAmount(currentAmount: 20, direction: 1, minRaise: 20, maxTotal: 160, potRaiseAmount: 160, currentBet: 0, bigBlind: 20, isPlo4: true, smallBlind: 10),
            40
        )
        XCTAssertEqual(
            computeAdaptiveStepAmount(currentAmount: 20, direction: 1, minRaise: 20, maxTotal: 2000, potRaiseAmount: 2000, currentBet: 0, bigBlind: 20, isPlo4: true, smallBlind: 10),
            120
        )

        // 3. Half-Pot soft-stop detent in both directions
        let softUp = computeRotaryWheelStep(
            currentAmount: 450,
            direction: 1,
            angularSpeedDegPerSec: 500,
            sensitivity: .balanced,
            minRaise: 20,
            maxTotal: 1000,
            potRaiseAmount: 1000,
            currentBet: 0,
            bigBlind: 20,
            smallBlind: 10,
            isPlo4: true,
            toCall: 0,
            raiseMode: true,
            softStopConsumed: false
        )
        XCTAssertTrue(softUp.hitPotSoftStop)
        XCTAssertEqual(softUp.amount, 500)

        let softDown = computeRotaryWheelStep(
            currentAmount: 550,
            direction: -1,
            angularSpeedDegPerSec: 500,
            sensitivity: .balanced,
            minRaise: 20,
            maxTotal: 1000,
            potRaiseAmount: 1000,
            currentBet: 0,
            bigBlind: 20,
            smallBlind: 10,
            isPlo4: true,
            toCall: 0,
            raiseMode: true,
            softStopConsumed: false
        )
        XCTAssertTrue(softDown.hitPotSoftStop)
        XCTAssertEqual(softDown.amount, 500)

        // 4. MAX POT vs ALL-IN • X% Pot vs POT • ALL-IN badges
        XCTAssertEqual(
            formatLiveSizingBadge(amount: 1000, currentBet: 0, potTotal: 1000, playerStreetBet: 0, bigBlind: 20, street: .flop, maxTotal: 1000, isPlo4: true, maxStackTotal: 2000),
            "MAX POT"
        )
        XCTAssertEqual(
            formatLiveSizingBadge(amount: 600, currentBet: 0, potTotal: 1000, playerStreetBet: 0, bigBlind: 20, street: .flop, maxTotal: 600, isPlo4: true, maxStackTotal: 600),
            "ALL-IN • 60% Pot"
        )
        XCTAssertEqual(
            formatLiveSizingBadge(amount: 1000, currentBet: 0, potTotal: 1000, playerStreetBet: 0, bigBlind: 20, street: .flop, maxTotal: 1000, isPlo4: true, maxStackTotal: 1000),
            "POT • ALL-IN"
        )

        // 5. Half-Pot (1/2) landmark marked isPrimary in PLO
        let landmarks = computeArcLandmarks(minRaise: 20, maxTotal: 1000, potRaiseAmount: 1000, currentBet: 0, bigBlind: 20, street: .flop, isPlo4: true, smallBlind: 10)
        XCTAssertEqual(landmarks.first(where: { $0.label == "1/2" })?.isPrimary, true)
    }

    func testRotaryWheelSpinsBackToCallSmoothlyWithoutBounceOrOverbetDrag() {
        // 1. Spinning CCW while already in Call stays in Call (no bounce back to Raise)
        let stayInCall = computeRotaryWheelStep(
            currentAmount: 40,
            direction: -1,
            angularSpeedDegPerSec: 260,
            sensitivity: .balanced,
            minRaise: 40,
            maxTotal: 2000,
            potRaiseAmount: 140,
            currentBet: 20,
            bigBlind: 20,
            smallBlind: 10,
            isPlo4: false,
            toCall: 20,
            raiseMode: false,
            softStopConsumed: false
        )
        XCTAssertFalse(stayInCall.raiseMode)
        XCTAssertFalse(stayInCall.crossedToCall)

        // 2. Medium/fast CCW spin past minRaise crosses straight into Call in one step
        let directToCall = computeRotaryWheelStep(
            currentAmount: 60,
            direction: -1,
            angularSpeedDegPerSec: 500,
            sensitivity: .balanced,
            minRaise: 40,
            maxTotal: 2000,
            potRaiseAmount: 240,
            currentBet: 20,
            bigBlind: 20,
            smallBlind: 10,
            isPlo4: false,
            toCall: 20,
            raiseMode: true,
            softStopConsumed: false
        )
        XCTAssertFalse(directToCall.raiseMode)
        XCTAssertTrue(directToCall.crossedToCall)

        // 3. CCW sweep from All-In (2000) in NLH 100-pot scales overbet step and returns to Call quickly
        var amt: Int64 = 2000
        var rm = true
        var ticks = 0
        while rm && ticks < 25 {
            let res = computeRotaryWheelStep(
                currentAmount: amt,
                direction: -1,
                angularSpeedDegPerSec: 480,
                sensitivity: .balanced,
                minRaise: 40,
                maxTotal: 2000,
                potRaiseAmount: 140,
                currentBet: 20,
                bigBlind: 20,
                smallBlind: 10,
                isPlo4: false,
                toCall: 20,
                raiseMode: rm,
                softStopConsumed: false
            )
            amt = res.amount
            rm = res.raiseMode
            ticks += 1
        }
        XCTAssertFalse(rm, "Expected CCW sweep from All-In to reach Call within 20 ticks, got \(ticks) (amt=\(amt))")
        XCTAssertLessThanOrEqual(ticks, 20)
    }
}
