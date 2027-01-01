import XCTest
@testable import ClubPokerCore

final class PeekableHoleCardTrayTests: XCTestCase {

    func testHideHoleCardsDefaultsToFalse() {
        XCTAssertFalse(GameplayDisplayPrefs().hideHoleCardsByDefault)
    }

    func testComputePeelProgressClampsToUnitRange() {
        XCTAssertEqual(0, computePeelProgress(dragX: 0, dragY: 0, cardHeightPx: 200), accuracy: 1e-4)
        XCTAssertEqual(0, computePeelProgress(dragX: 0, dragY: 50, cardHeightPx: 200), accuracy: 1e-4)
        let half = computePeelProgress(dragX: 0, dragY: -115, cardHeightPx: 200)
        XCTAssertEqual(0.5, half, accuracy: 1e-3)
        XCTAssertEqual(1, computePeelProgress(dragX: -120, dragY: -260, cardHeightPx: 200), accuracy: 1e-4)
        XCTAssertEqual(0, computePeelProgress(dragX: 0, dragY: -100, cardHeightPx: 0), accuracy: 1e-4)
    }

    func testResolvePeelCornerFollowsDragDirection() {
        XCTAssertEqual(.bottomRight, resolvePeelCorner(dragX: 0))
        XCTAssertEqual(.bottomRight, resolvePeelCorner(dragX: -40))
        XCTAssertEqual(.bottomLeft, resolvePeelCorner(dragX: 30))
    }

    func testQuickTapDisambiguatesFromHoldToPeekAndDrag() {
        XCTAssertTrue(isQuickTap(durationMs: 80, maxTravelPx: 0, maxTravelThresholdPx: 35))
        XCTAssertTrue(isQuickTap(durationMs: 80, maxTravelPx: 4, maxTravelThresholdPx: 35))
        XCTAssertTrue(isQuickTap(durationMs: 200, maxTravelPx: 4, maxTravelThresholdPx: 35))
        XCTAssertTrue(isQuickTap(durationMs: QUICK_TAP_MAX_DURATION_MS, maxTravelPx: 35, maxTravelThresholdPx: 35))
        XCTAssertFalse(isQuickTap(durationMs: QUICK_TAP_MAX_DURATION_MS + 1, maxTravelPx: 0, maxTravelThresholdPx: 35))
        XCTAssertFalse(isQuickTap(durationMs: 60, maxTravelPx: 40, maxTravelThresholdPx: 35))
    }

    func testDoubleTapWindowAcceptsFastSecondTapAndRejectsSlow() {
        XCTAssertFalse(isDoubleTapWithinWindow(previousTapReleaseMs: 0, currentTapReleaseMs: 100))
        XCTAssertTrue(isDoubleTapWithinWindow(previousTapReleaseMs: 1000, currentTapReleaseMs: 1220))
        XCTAssertTrue(isDoubleTapWithinWindow(previousTapReleaseMs: 1000, currentTapReleaseMs: 1000 + DOUBLE_TAP_MAX_INTERVAL_MS))
        XCTAssertFalse(isDoubleTapWithinWindow(previousTapReleaseMs: 1000, currentTapReleaseMs: 1001 + DOUBLE_TAP_MAX_INTERVAL_MS))
    }

    func testCardMuckFlickAcceptsBriskUpwardFlickAndRejectsSlowOrDiagonalPeek() {
        XCTAssertTrue(
            isCardMuckFlick(
                dx: 15,
                dy: -120,
                upwardVelocityPxPerSec: 2600,
                velocityThresholdPxPerSec: 2000,
                minUpwardDistancePx: 80
            )
        )
        XCTAssertFalse(
            isCardMuckFlick(
                dx: 0,
                dy: -120,
                upwardVelocityPxPerSec: 500,
                velocityThresholdPxPerSec: 2000,
                minUpwardDistancePx: 80
            )
        )
        XCTAssertFalse(
            isCardMuckFlick(
                dx: 140,
                dy: -100,
                upwardVelocityPxPerSec: 2800,
                velocityThresholdPxPerSec: 2000,
                minUpwardDistancePx: 80
            )
        )
    }

    func testResolveHeroShowdownCardVisibilityHidesOnMuckAndRevealsOnShow() {
        let muckPrefOff = resolveHeroShowdownCardVisibility(
            hideByDefaultPref: false,
            heroAlreadyShown: false,
            showMuckChoice: .muck,
            decidedThisHand: true,
            hasWinningCombo: false,
            userHideHoleCardsPref: false,
            isRabbitHuntRevealed: false
        )
        XCTAssertFalse(muckPrefOff.hideByDefault)
        XCTAssertTrue(muckPrefOff.shownIndices.isEmpty)

        let muckPrefOn = resolveHeroShowdownCardVisibility(
            hideByDefaultPref: false,
            heroAlreadyShown: false,
            showMuckChoice: .muck,
            decidedThisHand: true,
            hasWinningCombo: false,
            userHideHoleCardsPref: true,
            isRabbitHuntRevealed: false
        )
        XCTAssertTrue(muckPrefOn.hideByDefault)
        XCTAssertTrue(muckPrefOn.shownIndices.isEmpty)

        let muckRabbitHunt = resolveHeroShowdownCardVisibility(
            hideByDefaultPref: false,
            heroAlreadyShown: false,
            showMuckChoice: .muck,
            decidedThisHand: true,
            hasWinningCombo: false,
            userHideHoleCardsPref: true,
            isRabbitHuntRevealed: true
        )
        XCTAssertFalse(muckRabbitHunt.hideByDefault)
        XCTAssertTrue(muckRabbitHunt.shownIndices.isEmpty)

        let showBoth = resolveHeroShowdownCardVisibility(
            hideByDefaultPref: true,
            heroAlreadyShown: false,
            showMuckChoice: .both,
            decidedThisHand: true,
            hasWinningCombo: false
        )
        XCTAssertFalse(showBoth.hideByDefault)
        XCTAssertTrue(showBoth.shownIndices.isEmpty)

        let show1 = resolveHeroShowdownCardVisibility(
            hideByDefaultPref: true,
            heroAlreadyShown: false,
            showMuckChoice: .first,
            decidedThisHand: true,
            hasWinningCombo: false
        )
        XCTAssertTrue(show1.hideByDefault)
        XCTAssertEqual(Set([0]), show1.shownIndices)

        let show2 = resolveHeroShowdownCardVisibility(
            hideByDefaultPref: true,
            heroAlreadyShown: false,
            showMuckChoice: .second,
            decidedThisHand: true,
            hasWinningCombo: false
        )
        XCTAssertTrue(show2.hideByDefault)
        XCTAssertEqual(Set([1]), show2.shownIndices)

        let show3 = resolveHeroShowdownCardVisibility(
            hideByDefaultPref: true,
            heroAlreadyShown: false,
            showMuckChoice: .custom,
            decidedThisHand: true,
            hasWinningCombo: false,
            showMuckCustomMask: 0b0100
        )
        XCTAssertTrue(show3.hideByDefault)
        XCTAssertEqual(Set([2]), show3.shownIndices)

        let show4 = resolveHeroShowdownCardVisibility(
            hideByDefaultPref: true,
            heroAlreadyShown: false,
            showMuckChoice: .custom,
            decidedThisHand: true,
            hasWinningCombo: false,
            showMuckCustomMask: 0b1000
        )
        XCTAssertTrue(show4.hideByDefault)
        XCTAssertEqual(Set([3]), show4.shownIndices)
    }

    func testOrderHoleCardsKeepsPairsAndSuitsAdjacent() {
        let aS = PokerCard(3 * 13 + 12)
        let aH = PokerCard(2 * 13 + 12)
        let aD = PokerCard(1 * 13 + 12)
        let aC = PokerCard(0 * 13 + 12)
        let kS = PokerCard(3 * 13 + 11)
        let kH = PokerCard(2 * 13 + 11)
        let kD = PokerCard(1 * 13 + 11)
        let qS = PokerCard(3 * 13 + 10)
        let qH = PokerCard(2 * 13 + 10)
        let nineD = PokerCard(1 * 13 + 7)

        // Paired hands keep rank descending with adjacent-suit bridges within each rank group
        let singleSuited = orderHoleCardsForDisplay([aS, aH, qS, nineD])
        XCTAssertEqual(singleSuited.map(\.card), [aH, aS, qS, nineD])
        XCTAssertEqual(singleSuited.map(\.originalIndex), [1, 0, 2, 3])

        let doubleSuitedPair = orderHoleCardsForDisplay([aH, kS, aS, qH])
        XCTAssertEqual(doubleSuitedPair.map(\.card), [aH, aS, kS, qH])
        XCTAssertEqual(doubleSuitedPair.map(\.originalIndex), [0, 2, 1, 3])

        let doubleSuitedTwoPair = orderHoleCardsForDisplay([kH, aH, kS, aS])
        XCTAssertEqual(doubleSuitedTwoPair.map(\.card), [aH, aS, kS, kH])

        let singleSuitedTwoPair = orderHoleCardsForDisplay([kD, aC, kS, aS])
        XCTAssertEqual(singleSuitedTwoPair.map(\.card), [aC, aS, kS, kD])

        let tripsSuited = orderHoleCardsForDisplay([kS, aD, aH, aS])
        XCTAssertEqual(tripsSuited.map(\.card), [aH, aD, aS, kS])

        // T♠ 9♣ 2♥ 2♣ -> T♠ 9♣ 2♣ 2♥ (keeps clubs adjacent inside the pair of twos)
        let tS = PokerCard(3 * 13 + 8)
        let nineC = PokerCard(0 * 13 + 7)
        let twoH = PokerCard(2 * 13 + 0)
        let twoC = PokerCard(0 * 13 + 0)
        XCTAssertEqual(orderHoleCardsForDisplay([tS, nineC, twoH, twoC]).map(\.card), [tS, nineC, twoC, twoH])

        // Unpaired hands group suited cards together ordered by highest card in each suit:
        // J♠ T♥ 9♦ 8♠ -> J♠ 8♠ T♥ 9♦
        let jS = PokerCard(3 * 13 + 9)
        let tH = PokerCard(2 * 13 + 8)
        let eightS = PokerCard(3 * 13 + 6)
        let rundown = orderHoleCardsForDisplay([eightS, jS, nineD, tH])
        XCTAssertEqual(rundown.map(\.card), [jS, eightS, tH, nineD])

        // Double-suited unpaired keeps highest card leading and suits adjacent: A♠ 8♠ K♥ 4♥
        let fourH = PokerCard(2 * 13 + 2)
        let dsUnpaired = orderHoleCardsForDisplay([aS, kH, eightS, fourH])
        XCTAssertEqual(dsUnpaired.map(\.card), [aS, eightS, kH, fourH])

        // Q♦ J♣ T♦ 3♠ -> Q♦ T♦ J♣ 3♠
        let qD = PokerCard(1 * 13 + 10)
        let jC = PokerCard(0 * 13 + 9)
        let tD = PokerCard(1 * 13 + 8)
        let threeS = PokerCard(3 * 13 + 1)
        XCTAssertEqual(orderHoleCardsForDisplay([qD, jC, tD, threeS]).map(\.card), [qD, tD, jC, threeS])

        // Q♥ 8♥ A♠ 6♣ -> A♠ Q♥ 8♥ 6♣
        let sixC = PokerCard(0 * 13 + 4)
        let eightH = PokerCard(2 * 13 + 6)
        XCTAssertEqual(orderHoleCardsForDisplay([qH, eightH, aS, sixC]).map(\.card), [aS, qH, eightH, sixC])

        // NLH 2-card preserves deal order
        XCTAssertEqual(orderHoleCardsForDisplay([nineD, aS]).map(\.card), [nineD, aS])
    }

    func testClassifyFoldGestureDistinguishesButtonSlideAngledAndPowerWhip() {
        let btn = classifyFoldGesture(dxDp: 0, dyDp: 0, vxDpPerSec: 0, vyDpPerSec: 0, fromButton: true)
        XCTAssertEqual(btn.style, .buttonTap)
        XCTAssertEqual(btn.angleNorm, 0, accuracy: 1e-4)
        XCTAssertEqual(resolveFoldFeedbackCue(btn), .foldMuck)

        let gentle = classifyFoldGesture(dxDp: 4, dyDp: -95, vxDpPerSec: 25, vyDpPerSec: -280)
        XCTAssertEqual(gentle.style, .gentleSlide)
        XCTAssertEqual(resolveFoldFeedbackCue(gentle), .foldMuck)

        let leftFlick = classifyFoldGesture(dxDp: -60, dyDp: -100, vxDpPerSec: -480, vyDpPerSec: -900)
        let rightFlick = classifyFoldGesture(dxDp: 60, dyDp: -100, vxDpPerSec: 480, vyDpPerSec: -900)
        XCTAssertEqual(leftFlick.style, .angledFlick)
        XCTAssertEqual(rightFlick.style, .angledFlick)
        XCTAssertLessThan(leftFlick.angleNorm, -0.4)
        XCTAssertGreaterThan(rightFlick.angleNorm, 0.4)

        let whip = classifyFoldGesture(dxDp: 85, dyDp: -130, vxDpPerSec: 980, vyDpPerSec: -1850)
        XCTAssertEqual(whip.style, .powerWhip)
        XCTAssertEqual(resolveFoldFeedbackCue(whip), .foldWhip)
        XCTAssertLessThan(whip.exitDurationMs, gentle.exitDurationMs)
        XCTAssertLessThan(whip.feltDurationMs, gentle.feltDurationMs)
    }

    func testComputeShowCashRebuyCtaCoversShowdownAndSittingOutWithoutTournamentOrAllIn() {
        XCTAssertTrue(
            computeShowCashRebuyCta(
                inTournamentMode: false,
                isQuickSeat: false,
                heroStack: 0,
                heroStatus: .allIn,
                isHeroTurn: false,
                isPaused: false,
                tableTerminated: false,
                street: .showdown
            )
        )
        XCTAssertTrue(
            computeShowCashRebuyCta(
                inTournamentMode: false,
                isQuickSeat: false,
                heroStack: 0,
                heroStatus: .sittingOut,
                isHeroTurn: false,
                isPaused: false,
                tableTerminated: false,
                street: .flop
            )
        )
        XCTAssertFalse(
            computeShowCashRebuyCta(
                inTournamentMode: false,
                isQuickSeat: false,
                heroStack: 0,
                heroStatus: .allIn,
                isHeroTurn: false,
                isPaused: false,
                tableTerminated: false,
                street: .turn
            )
        )
        XCTAssertFalse(
            computeShowCashRebuyCta(
                inTournamentMode: true,
                isQuickSeat: false,
                heroStack: 0,
                heroStatus: .sittingOut,
                isHeroTurn: false,
                isPaused: false,
                tableTerminated: false,
                street: .waiting
            )
        )
        XCTAssertTrue(
            computeShowCashRebuyCta(
                inTournamentMode: false,
                isQuickSeat: true,
                heroStack: 0,
                heroStatus: .sittingOut,
                isHeroTurn: false,
                isPaused: false,
                tableTerminated: false,
                street: .showdown
            )
        )
        XCTAssertFalse(
            computeShowCashRebuyCta(
                inTournamentMode: false,
                isQuickSeat: false,
                heroStack: 500,
                heroStatus: .sittingOut,
                isHeroTurn: false,
                isPaused: false,
                tableTerminated: false,
                street: .waiting
            )
        )
        // Busted out and next hand dealt (backend reports ACTIVE with no hole cards)
        XCTAssertTrue(
            computeShowCashRebuyCta(
                inTournamentMode: false,
                isQuickSeat: true,
                heroStack: 0,
                heroStatus: .active,
                isHeroTurn: false,
                isPaused: false,
                tableTerminated: false,
                street: .preflop,
                heroHasHoleCards: false
            )
        )
        // Live all-in runout still has hole cards -> must NOT show rebuy CTA
        XCTAssertFalse(
            computeShowCashRebuyCta(
                inTournamentMode: false,
                isQuickSeat: false,
                heroStack: 0,
                heroStatus: .allIn,
                isHeroTurn: false,
                isPaused: false,
                tableTerminated: false,
                street: .flop,
                heroHasHoleCards: true
            )
        )
    }

    func testResolveQuickReloadAmountUsesLastBuyInClampedToTableLimits() {
        XCTAssertEqual(1200, resolveQuickReloadAmount(lastBuyInAmount: 1200, minBuyin: 400, maxBuyin: 4000, fallbackAmount: 2000))
        XCTAssertEqual(400, resolveQuickReloadAmount(lastBuyInAmount: 200, minBuyin: 400, maxBuyin: 4000, fallbackAmount: 2000))
        XCTAssertEqual(4000, resolveQuickReloadAmount(lastBuyInAmount: 5000, minBuyin: 400, maxBuyin: 4000, fallbackAmount: 2000))
        XCTAssertEqual(2000, resolveQuickReloadAmount(lastBuyInAmount: nil, minBuyin: 400, maxBuyin: 4000, fallbackAmount: 2000))
        XCTAssertEqual(2000, resolveQuickReloadAmount(lastBuyInAmount: 0, minBuyin: 400, maxBuyin: 4000, fallbackAmount: 2000))
    }

    func testPlo5CustomShowMaskAndFiveCardOrdering() {
        // 5th card custom mask (bit 4 = 0b10000) reveals index 4
        let show5 = resolveHeroShowdownCardVisibility(
            hideByDefaultPref: true,
            heroAlreadyShown: false,
            showMuckChoice: .custom,
            decidedThisHand: true,
            hasWinningCombo: false,
            showMuckCustomMask: 0b10000
        )
        XCTAssertTrue(show5.hideByDefault)
        XCTAssertEqual(Set([4]), show5.shownIndices)

        let qS = PokerCard(3 * 13 + 10)
        let jH = PokerCard(2 * 13 + 9)
        let tD = PokerCard(1 * 13 + 8)
        let nineC = PokerCard(0 * 13 + 7)
        let eightS = PokerCard(3 * 13 + 6)
        let rundown5 = orderHoleCardsForDisplay([eightS, qS, nineC, tD, jH])
        XCTAssertEqual(rundown5.map(\.card), [qS, eightS, jH, tD, nineC])
        XCTAssertEqual(Set(rundown5.map(\.originalIndex)), Set(0..<5))

        // 5-card wheel rundown groups suited aces/twos together: A♠ 2♠ 5♥ 4♦ 3♣
        let aS = PokerCard(3 * 13 + 12)
        let fiveH = PokerCard(2 * 13 + 3)
        let fourD = PokerCard(1 * 13 + 2)
        let threeC = PokerCard(0 * 13 + 1)
        let twoS = PokerCard(3 * 13 + 0)
        let wheel5 = orderHoleCardsForDisplay([twoS, aS, threeC, fourD, fiveH])
        XCTAssertEqual(wheel5.map(\.card), [aS, twoS, fiveH, fourD, threeC])

        // Paired 5-card hand keeps pair contiguous and preserves original indices
        let aH = PokerCard(2 * 13 + 12)
        let kS = PokerCard(3 * 13 + 11)
        let paired5 = orderHoleCardsForDisplay([twoS, aS, kS, aH, fourD])
        let acePositions = paired5.enumerated().filter { $0.element.card.rankIndex == 12 }.map(\.offset)
        XCTAssertEqual(2, acePositions.count)
        XCTAssertEqual(1, abs(acePositions[1] - acePositions[0]))
        XCTAssertEqual(Set(paired5.map(\.originalIndex)), Set(0..<5))
    }
}
