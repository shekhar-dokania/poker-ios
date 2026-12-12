import XCTest
@testable import ClubPokerCore

final class ClubGovernanceTests: XCTestCase {

    func testExtractClubInviteCodeParsesRawCodesAndLinks() {
        XCTAssertEqual("ABCD2345", extractClubInviteCode("abcd2345"))
        XCTAssertEqual("XY78ZQ99", extractClubInviteCode("https://example.com/join/xy78zq99"))
        XCTAssertEqual("XY78ZQ99", extractClubInviteCode("clubpoker://join/XY78ZQ99?src=wa"))
        XCTAssertEqual("MN34PQ56", extractClubInviteCode("http://127.0.0.1:8443/join/MN34PQ56/"))
        XCTAssertEqual("KL23MN45", extractClubInviteCode("/c/kl23mn45"))
        XCTAssertNil(extractClubInviteCode("123456"))
        XCTAssertNil(extractClubInviteCode(""))
    }

    func testClubSummaryRoleAndStatusHelpers() {
        let owner = ClubSummary(clubId: 1, name: "VIP", role: "Owner", status: "Active")
        XCTAssertTrue(owner.isOwner)
        XCTAssertTrue(owner.isAdminOrManager)
        XCTAssertFalse(owner.isPending)

        let pending = ClubSummary(clubId: 1, name: "VIP", role: "Member", status: "Pending")
        XCTAssertTrue(pending.isPending)
        XCTAssertFalse(pending.isActive)
        XCTAssertFalse(pending.isAdminOrManager)
    }
}
