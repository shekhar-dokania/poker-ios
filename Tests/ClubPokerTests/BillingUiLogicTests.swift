import XCTest
@testable import ClubPokerCore

final class BillingUiLogicTests: XCTestCase {

    func testCreditFormattingHandlesStarterGrantsTickDecrementsZeroAndNegatives() {
        XCTAssertEqual("4.00", formatCredits(400))
        XCTAssertEqual("3.75", formatCredits(375))
        XCTAssertEqual("0.25", formatCredits(25))
        XCTAssertEqual("0.00", formatCredits(0))
        XCTAssertEqual("125.00", formatCredits(12_500))
        XCTAssertEqual("-0.25", formatCredits(-25))
        XCTAssertEqual("-10.05", formatCredits(-1_005))
    }

    func testLedgerDeltaFormattingPrefixesPlusAndMinusAccurately() {
        XCTAssertEqual("+4.00 Credits", formatSignedCreditDelta(400))
        XCTAssertEqual("+10.00 Credits", formatSignedCreditDelta(1_000))
        XCTAssertEqual("-0.25 Credits", formatSignedCreditDelta(-25))
        XCTAssertEqual("-1.50 Credits", formatSignedCreditDelta(-150))
        XCTAssertEqual("0.00 Credits", formatSignedCreditDelta(0))
    }

    func testHourlyRateSubtitleFormatsFlatOneCreditPerHourRate() {
        XCTAssertEqual(
            "Rate: 1.00 Credit/hr (0.25 / 15m)",
            formatHourlyRateSubtitle(hourlyRateCentiCredits: 100, tickCostCentiCredits: 25)
        )
    }

    func testPromoCodeValidationNormalizesAndRejectsInvalidInputs() {
        XCTAssertEqual("HOMEGAME10", normalizePromoCodeInput("  homegame10 "))
        XCTAssertEqual("BETA-20_OK", normalizePromoCodeInput("beta-20_ok"))

        XCTAssertNil(validatePromoCodeInput("HOMEGAME10"))
        XCTAssertNil(validatePromoCodeInput("  friends_50-beta "))
        XCTAssertNil(validatePromoCodeInput(String(repeating: "A", count: 64)))

        XCTAssertNotNil(validatePromoCodeInput(""))
        XCTAssertNotNil(validatePromoCodeInput("   "))
        XCTAssertNotNil(validatePromoCodeInput(String(repeating: "A", count: 65)))
        XCTAssertNotNil(validatePromoCodeInput("BAD CODE!"))
        XCTAssertNotNil(validatePromoCodeInput("PROMO@2026"))
    }

    func testPackHostingHoursCalculationsMatchFlatRate() {
        XCTAssertEqual(10, computePackHostingHours(1_000, hourlyRateCentiCredits: 100))
        XCTAssertEqual(45, computePackHostingHours(4_500, hourlyRateCentiCredits: 100))
        XCTAssertEqual(125, computePackHostingHours(12_500, hourlyRateCentiCredits: 100))
        XCTAssertEqual(0, computePackHostingHours(0, hourlyRateCentiCredits: 100))
        XCTAssertEqual(0, computePackHostingHours(-100, hourlyRateCentiCredits: 100))
        XCTAssertEqual(10, computePackHostingHours(1_000, hourlyRateCentiCredits: 0))
    }

    func testTopUpIdempotencyTrackerReusesKeyUntilResolved() {
        var seq = 0
        let tracker = TopUpIdempotencyTracker {
            seq += 1
            return "uuid-\(seq)"
        }

        let firstAttemptKey = tracker.keyForAttempt("pack_starter_10")
        XCTAssertEqual("uuid-1", firstAttemptKey)

        let retryKey = tracker.keyForAttempt("pack_starter_10")
        XCTAssertEqual(firstAttemptKey, retryKey)

        let otherSkuKey = tracker.keyForAttempt("pack_regular_45")
        XCTAssertEqual("uuid-2", otherSkuKey)
        XCTAssertNotEqual(firstAttemptKey, otherSkuKey)

        tracker.markResolved("pack_starter_10")
        XCTAssertNil(tracker.peekKey("pack_starter_10"))
        XCTAssertEqual("uuid-2", tracker.peekKey("pack_regular_45"))

        let secondPurchaseKey = tracker.keyForAttempt("pack_starter_10")
        XCTAssertEqual("uuid-3", secondPurchaseKey)
    }

    func testBillingErrorFormatterAndHistoryFiltersAndTimestampsWorkCleanly() {
        XCTAssertTrue(
            formatBillingErrorMessage("HTTP 409 (promo_already_redeemed): already redeemed")
                .contains("already redeemed")
        )
        XCTAssertTrue(
            formatBillingErrorMessage("HTTP 404 (promo_not_found): unknown")
                .contains("not found")
        )
        XCTAssertTrue(
            formatBillingErrorMessage("HTTP 409 (promo_exhausted): max reached")
                .contains("redemption limit")
        )
        XCTAssertTrue(
            formatBillingErrorMessage("HTTP 403 (beta_purchase_disabled): disabled")
                .contains("disabled")
        )
        XCTAssertTrue(
            formatBillingErrorMessage("HTTP 409 (receipt_conflict): conflict")
                .contains("conflicts")
        )

        XCTAssertEqual(["all", "credits", "charges"], BillingHistoryFilter.allCases.map(\.apiKind))
        XCTAssertEqual("—", formatBillingTimestamp(0))
        let utc = TimeZone(secondsFromGMT: 0)!
        XCTAssertTrue(formatBillingTimestamp(1_765_468_800, timeZone: utc).contains("2025"))
    }

    func testResolvePurchaseModePrefersStoreIapAndOnlyFallsBackToBetaWhenEnabled() {
        XCTAssertEqual(.storeIap, resolvePurchaseMode(hasStoreProduct: true, betaPurchaseEnabled: false))
        XCTAssertEqual(.storeIap, resolvePurchaseMode(hasStoreProduct: true, betaPurchaseEnabled: true))
        XCTAssertEqual(.betaSandbox, resolvePurchaseMode(hasStoreProduct: false, betaPurchaseEnabled: true))
        XCTAssertEqual(.unavailable, resolvePurchaseMode(hasStoreProduct: false, betaPurchaseEnabled: false))
        XCTAssertEqual(.unavailable, resolvePurchaseMode(hasStoreProduct: false, betaPurchaseEnabled: true, allowDevBilling: false))
        XCTAssertEqual(.storeIap, resolvePurchaseMode(hasStoreProduct: true, betaPurchaseEnabled: true, allowDevBilling: false))
        XCTAssertEqual(.betaSandbox, resolvePurchaseMode(hasStoreProduct: false, betaPurchaseEnabled: true, allowDevBilling: true))
    }

    func testResolvePackDisplayPriceUsesLocalizedStorePriceWhenAvailable() {
        XCTAssertEqual("£3.99", resolvePackDisplayPrice(storeDisplayPrice: "£3.99", catalogDisplayPrice: "$4.99"))
        XCTAssertEqual("$4.99", resolvePackDisplayPrice(storeDisplayPrice: nil, catalogDisplayPrice: "$4.99"))
        XCTAssertEqual("$4.99", resolvePackDisplayPrice(storeDisplayPrice: "   ", catalogDisplayPrice: "$4.99"))
    }

    func testHostingCreditsDisclosureCopyMatchesStoreComplianceCopy() {
        XCTAssertEqual(
            "Hosting Credits pay for private table hosting time only; no cash value, cannot be exchanged for chips or cash",
            HOSTING_CREDITS_DISCLOSURE_COPY
        )
    }
}
