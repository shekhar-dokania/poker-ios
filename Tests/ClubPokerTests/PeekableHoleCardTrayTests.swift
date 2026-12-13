import XCTest
@testable import ClubPokerCore

final class PeekableHoleCardTrayTests: XCTestCase {

    func testHideHoleCardsDefaultsToTrue() {
        XCTAssertTrue(GameplayDisplayPrefs().hideHoleCardsByDefault)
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
        let muck = resolveHeroShowdownCardVisibility(
            hideByDefaultPref: false,
            heroAlreadyShown: false,
            showMuckChoice: .muck,
            decidedThisHand: true,
            hasWinningCombo: false
        )
        XCTAssertTrue(muck.hideByDefault)
        XCTAssertTrue(muck.shownIndices.isEmpty)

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
}
