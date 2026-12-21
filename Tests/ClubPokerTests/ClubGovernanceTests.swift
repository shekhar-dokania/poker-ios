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
            .openClubDetail(clubId: 5)
        )
        XCTAssertEqual(
            resolveNotificationDeepLink(kind: "LOW_HOSTING_CREDITS", clubId: nil, tableId: nil),
            .openBilling
        )
        XCTAssertEqual(
            resolveNotificationDeepLink(kind: "CLUB_MEMBER_REMOVED", clubId: 5, tableId: nil),
            .openClubs
        )
        XCTAssertEqual(
            resolveNotificationDeepLink(kind: "TABLE_RESUMED", clubId: nil, tableId: 88),
            .openTable(tableId: 88)
        )
        XCTAssertEqual(
            resolveNotificationDeepLink(kind: "TABLE_BUYIN_REQUEST", clubId: 5, tableId: 91),
            .openTable(tableId: 91)
        )
        XCTAssertEqual(
            resolveNotificationDeepLink(kind: "TABLE_BUYIN_DECISION", clubId: 5, tableId: 92),
            .openTable(tableId: 92)
        )
    }

    func testExtractTableRoomCode() {
        XCTAssertEqual("ABC123", extractTableRoomCode("clubpoker://t/abc123"))
        XCTAssertEqual("XYZ789", extractTableRoomCode("clubpoker://table/xyz789?src=sms"))
        XCTAssertEqual("ROOM42", extractTableRoomCode("https://acekicker.app/t/room42"))
        XCTAssertEqual("98765", extractTableRoomCode("http://127.0.0.1:8443/t/98765/"))
        XCTAssertNil(extractTableRoomCode("https://acekicker.app/join/ABCD1234"))
        XCTAssertNil(extractTableRoomCode("clubpoker://join/ABCD1234"))
        XCTAssertNil(extractTableRoomCode("https://acekicker.app/t/abc/extra"))
        XCTAssertNil(extractTableRoomCode("https://acekicker.app/t/"))
        XCTAssertNil(extractTableRoomCode(""))
    }

    func testExtractSharedHandSlug() {
        XCTAssertEqual("abc", extractSharedHandSlug("clubpoker://h/abc"))
        XCTAssertEqual("AbC_123-xyz", extractSharedHandSlug("https://acekicker.app/h/AbC_123-xyz"))
        XCTAssertEqual("abc", extractSharedHandSlug("http://127.0.0.1:8443/h/abc?src=share#top"))
        XCTAssertEqual("slug99", extractSharedHandSlug("https://example.com/h/slug99/"))
        XCTAssertNil(extractSharedHandSlug("https://acekicker.app/t/ROOM42"))
        XCTAssertNil(extractSharedHandSlug("https://acekicker.app/join/ABCD1234"))
        XCTAssertNil(extractSharedHandSlug("https://acekicker.app/h/abc/extra"))
        XCTAssertNil(extractSharedHandSlug("https://acekicker.app/h/"))
        XCTAssertNil(extractSharedHandSlug(""))
    }

    func testFormatAutoTableNameAndDisambiguation() {
        var comps = DateComponents()
        comps.year = 2026
        comps.month = 12
        comps.day = 18 // Friday
        comps.hour = 21
        comps.minute = 30
        let fridayNight = Calendar.current.date(from: comps)!
        let nlh = formatAutoTableName(variant: "NLH", date: fridayNight)
        XCTAssertEqual(nlh, "Friday Night Hold'em")
        let plo = formatAutoTableName(variant: "PLO4", date: fridayNight)
        XCTAssertEqual(plo, "Friday Night Omaha")
        let roe = formatAutoTableName(variant: "ROE", date: fridayNight)
        XCTAssertEqual(roe, "Friday Night Mixed")

        XCTAssertEqual(
            disambiguateTableName(baseName: "Friday Night Hold'em", existingNamesOnSameDay: []),
            "Friday Night Hold'em"
        )
        XCTAssertEqual(
            disambiguateTableName(baseName: "Friday Night Hold'em", existingNamesOnSameDay: ["Friday Night Hold'em"]),
            "Friday Night Hold'em #2"
        )
        XCTAssertEqual(
            disambiguateTableName(
                baseName: "Friday Night Hold'em",
                existingNamesOnSameDay: ["Friday Night Hold'em", "friday night hold'em #2"]
            ),
            "Friday Night Hold'em #3"
        )
    }

    func testGroupAndFilterClubTables() {
        let nowMs: Int64 = 1_797_900_000_000
        let dayMs: Int64 = 86_400_000
        let live = ClubTableSummary(
            tableId: 1, tableName: "Friday Night Hold'em", clubId: 10, status: "Running",
            variant: "NLH", smallBlind: 10, bigBlind: 20, minBuyin: 400, maxBuyin: 2000,
            maxSeats: 9, seatedPlayers: 4, playerCount: 4, totalBuyIn: 4000, handsPlayed: 12,
            createdAtMs: nowMs - 1000, terminatedAtMs: nil
        )
        let endedToday = ClubTableSummary(
            tableId: 2, tableName: "Friday Night Omaha", clubId: 10, status: "Terminated",
            variant: "PLO4", smallBlind: 25, bigBlind: 50, minBuyin: 1000, maxBuyin: 5000,
            maxSeats: 6, seatedPlayers: 0, playerCount: 5, totalBuyIn: 12000, handsPlayed: 40,
            createdAtMs: nowMs - 3_600_000, terminatedAtMs: nowMs - 1_800_000
        )
        let endedYesterday = ClubTableSummary(
            tableId: 3, tableName: "Thursday Night Hold'em", clubId: 10, status: "Terminated",
            variant: "NLH", smallBlind: 10, bigBlind: 20, minBuyin: 400, maxBuyin: 2000,
            maxSeats: 9, seatedPlayers: 0, playerCount: 6, totalBuyIn: 8000, handsPlayed: 55,
            createdAtMs: nowMs - dayMs, terminatedAtMs: nowMs - dayMs + 3_600_000
        )

        let allSections = groupAndFilterClubTables(
            tables: [live, endedToday, endedYesterday],
            filter: .all,
            query: "",
            nowMillis: nowMs
        )
        XCTAssertEqual(allSections.count, 3)
        XCTAssertEqual(allSections[0].title, "Live Now")
        XCTAssertEqual(allSections[1].title, "Today")
        XCTAssertEqual(allSections[2].title, "Yesterday")

        let omahaOnly = groupAndFilterClubTables(
            tables: [live, endedToday, endedYesterday],
            filter: .ended,
            query: "omaha",
            nowMillis: nowMs
        )
        XCTAssertEqual(omahaOnly.count, 1)
        XCTAssertEqual(omahaOnly[0].tables.map(\.tableId), [2])
    }

    func testFormatCombinedLedgerShareTextAndCsv() {
        let resp = CombinedLedgerResponse(
            clubId: 10,
            clubName: "Friday Crew",
            tableCount: 2,
            hasLiveTables: true,
            totalBuyIn: 2000,
            totalChipsOut: 2000,
            netCheck: 0,
            tables: [],
            rows: [
                CombinedLedgerPlayerRow(
                    userId: 1, displayName: "Alice, Pro", chipsIn: 1000, chipsOut: 1400,
                    netDelta: 400, handsPlayed: 25, sessionsCount: 2, tablesPlayed: 2, isSeated: true
                ),
                CombinedLedgerPlayerRow(
                    userId: 2, displayName: "Bob", chipsIn: 1000, chipsOut: 600,
                    netDelta: -400, handsPlayed: 20, sessionsCount: 2, tablesPlayed: 2, isSeated: false
                ),
            ]
        )
        let text = formatCombinedLedgerShareText(resp)
        XCTAssertTrue(text.contains("Friday Crew — Combined Ledger"))
        XCTAssertTrue(text.contains("Includes live stacks"))
        XCTAssertTrue(text.contains("Alice, Pro: +400"))
        XCTAssertTrue(text.contains("2t • 25h"))

        let csv = formatCombinedLedgerCsv(resp)
        XCTAssertTrue(csv.contains("Player,Tables Played,Hands Played,Buy-In,Out,Net"))
        XCTAssertTrue(csv.contains("\"Alice, Pro\",2,25,1000,1400,400"))
        XCTAssertTrue(csv.contains("Bob,2,20,1000,600,-400"))
    }
}
