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

        let manager = ClubSummary(clubId: 1, name: "VIP", role: "Manager", status: "Active")
        XCTAssertTrue(manager.isActive)
        XCTAssertTrue(manager.isManager)
        XCTAssertFalse(manager.isOwner)
        XCTAssertTrue(manager.isAdminOrManager)
    }

    func testParseNotificationsResponseAndPreferences() throws {
        let json = """
        {
          "unread_count": 2,
          "notifications": [
            {
              "notification_id": 101,
              "kind": "CLUB_JOIN_REQUEST",
              "club_id": 12,
              "table_id": null,
              "title": "New join request",
              "body": "Alice requested to join VIP.",
              "is_read": false,
              "created_at_secs": 1700000100
            },
            {
              "notification_id": 102,
              "kind": "CLUB_TABLE_STARTED",
              "club_id": 12,
              "table_id": 88,
              "title": "New Table Open",
              "body": "NLH 10/20 started.",
              "is_read": true,
              "created_at_secs": 1700000200
            }
          ]
        }
        """.data(using: .utf8)!

        let resp = try PokerApiClient.parseNotificationsResponse(json)
        XCTAssertEqual(resp.unreadCount, 2)
        XCTAssertEqual(resp.notifications.count, 2)
        XCTAssertEqual(resp.notifications[0].kind, "CLUB_JOIN_REQUEST")
        XCTAssertEqual(resp.notifications[0].clubId, 12)
        XCTAssertFalse(resp.notifications[0].isRead)
        XCTAssertEqual(resp.notifications[1].tableId, 88)
        XCTAssertTrue(resp.notifications[1].isRead)

        let prefsJson = """
        {
          "club_table_started": false,
          "club_join_requests": true,
          "membership_updates": true,
          "ledger_updates": false,
          "table_alerts": true,
          "muted_club_ids": [12, 99]
        }
        """
        let prefsObj = try MiniJson.parseObject(prefsJson)
        let prefs = PokerApiClient.parseNotificationPreferences(prefsObj)
        XCTAssertFalse(prefs.clubTableStarted)
        XCTAssertTrue(prefs.clubJoinRequests)
        XCTAssertFalse(prefs.ledgerUpdates)
        XCTAssertEqual(prefs.mutedClubIds, [12, 99])
    }

    func testResolveNotificationDeepLink() {
        XCTAssertEqual(
            resolveNotificationDeepLink(kind: "CLUB_TABLE_STARTED", clubId: 5, tableId: 42),
            .openTable(tableId: 42)
        )
        XCTAssertEqual(
            resolveNotificationDeepLink(kind: "CLUB_JOIN_REQUEST", clubId: 5, tableId: nil),
            .openClubMembers(clubId: 5)
        )
        XCTAssertEqual(
            resolveNotificationDeepLink(kind: "CLUB_LEDGER_CLOSED", clubId: 5, tableId: nil),
            .openClubLedger(clubId: 5)
        )
        XCTAssertEqual(
            resolveNotificationDeepLink(kind: "LOW_HOSTING_CREDITS", clubId: nil, tableId: nil),
            .openBilling
        )
        XCTAssertEqual(
            resolveNotificationDeepLink(kind: "CLUB_MEMBER_REMOVED", clubId: 5, tableId: nil),
            .openClubs
        )
    }
}
