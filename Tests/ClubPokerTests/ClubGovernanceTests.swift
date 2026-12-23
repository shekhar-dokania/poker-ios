import XCTest
@testable import ClubPokerCore

final class ClubGovernanceTests: XCTestCase {

    func testExtractClubInviteCodeParsesRawCodesAndLinks() {
        XCTAssertEqual("ABCD2345", extractClubInviteCode("abcd2345"))
        XCTAssertNil(extractClubInviteCode("https://example.com/join/xy78zq99"))
        XCTAssertEqual("XY78ZQ99", extractClubInviteCode("https://acekicker.app/join/xy78zq99"))
        XCTAssertEqual("XY78ZQ99", extractClubInviteCode("https://api.acekicker.app/join/xy78zq99"))
        XCTAssertEqual("XY78ZQ99", extractClubInviteCode("clubpoker://join/XY78ZQ99?src=wa"))
        XCTAssertEqual("XY78ZQ99", extractClubInviteCode("acekicker://join/XY78ZQ99?src=wa"))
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
        XCTAssertNil(extractSharedHandSlug("https://example.com/h/slug99/"))
        XCTAssertEqual("slug99", extractSharedHandSlug("https://api.acekicker.app/h/slug99/"))
        XCTAssertEqual("slug99", extractSharedHandSlug("acekicker://h/slug99"))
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

    func testExtractTournamentInviteCode() {
        XCTAssertEqual(extractTournamentInviteCode("https://acekicker.app/tourney/ABCD2345"), "ABCD2345")
        XCTAssertEqual(extractTournamentInviteCode("https://acekicker.app/tourney/abcd2345?src=wa#top"), "ABCD2345")
        XCTAssertEqual(extractTournamentInviteCode("clubpoker://tourney/xy78zq99?ref=share"), "XY78ZQ99")
        XCTAssertNil(extractTournamentInviteCode("https://acekicker.app/t/ABCD2345"))
        XCTAssertNil(extractTournamentInviteCode("https://acekicker.app/join/ABCD2345"))
        XCTAssertNil(extractTournamentInviteCode("clubpoker://tourney/"))
        XCTAssertNil(extractTournamentInviteCode(""))
    }

    func testResolveTournamentNotificationDeepLink() {
        XCTAssertEqual(
            resolveNotificationDeepLink(kind: "TOURNAMENT_ENTRY_REQUEST", clubId: 10, tableId: nil, tournamentId: 77),
            .openTournament(clubId: 10, tournamentId: 77, openPlayers: true)
        )
        XCTAssertEqual(
            resolveNotificationDeepLink(kind: "TOURNAMENT_ENTRY_APPROVED", clubId: 10, tableId: nil, tournamentId: 77),
            .openTournament(clubId: 10, tournamentId: 77, openPlayers: false)
        )
        XCTAssertEqual(
            resolveNotificationDeepLink(kind: "TOURNAMENT_STARTED", clubId: 10, tableId: 99, tournamentId: 77),
            .openTable(tableId: 99)
        )
        XCTAssertEqual(
            resolveNotificationDeepLink(kind: "TOURNAMENT_STARTED", clubId: 10, tableId: nil, tournamentId: 77),
            .openTournament(clubId: 10, tournamentId: 77)
        )
        XCTAssertEqual(
            resolveNotificationDeepLink(kind: "TOURNAMENT_CANCELLED", clubId: 10, tableId: nil, tournamentId: 77),
            .openTournament(clubId: 10, tournamentId: 77)
        )
    }

    func testRemoteStatsConfigDefaultsAndParsing() throws {
        let defaults = RemoteConfig.default.stats
        XCTAssertFalse(defaults.enabled)
        XCTAssertTrue(defaults.opponentHudEnabled)
        XCTAssertEqual(defaults.minHandsForArchetype, 30)
        XCTAssertEqual(defaults.minHandsForReliable, 100)
        XCTAssertEqual(defaults.proTrialDays, 7)
        XCTAssertEqual(defaults.creditPass24hCostCenti, 200)
        XCTAssertEqual(defaults.creditPass7dCostCenti, 500)
        XCTAssertEqual(defaults.creditPass30dCostCenti, 1500)
        XCTAssertEqual(defaults.proMonthlySku, "")
        XCTAssertEqual(defaults.proAnnualSku, "")

        let raw = """
        {
          "stats": {
            "enabled": true,
            "opponent_hud_enabled": false,
            "min_hands_for_archetype": 25,
            "min_hands_for_reliable": 120,
            "pro_trial_days": 14,
            "credit_pass_24h_cost_centi": 150,
            "credit_pass_7d_cost_centi": 400,
            "credit_pass_30d_cost_centi": 1200,
            "pro_monthly_sku": "pro_m",
            "pro_annual_sku": "pro_y"
          }
        }
        """.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(RemoteConfig.self, from: raw)
        XCTAssertTrue(decoded.stats.enabled)
        XCTAssertFalse(decoded.stats.opponentHudEnabled)
        XCTAssertEqual(decoded.stats.minHandsForArchetype, 25)
        XCTAssertEqual(decoded.stats.minHandsForReliable, 120)
        XCTAssertEqual(decoded.stats.proTrialDays, 14)
        XCTAssertEqual(decoded.stats.creditPass24hCostCenti, 150)
        XCTAssertEqual(decoded.stats.creditPass7dCostCenti, 400)
        XCTAssertEqual(decoded.stats.creditPass30dCostCenti, 1200)
        XCTAssertEqual(decoded.stats.proMonthlySku, "pro_m")
        XCTAssertEqual(decoded.stats.proAnnualSku, "pro_y")
    }

    func testClubSettingsAllowOpponentHudParsing() throws {
        XCTAssertTrue(ClubSettings().allowOpponentHud)

        let offObj = try MiniJson.parseObject(#"{"club_id": 7, "allow_opponent_hud": false}"#)
        let off = PokerApiClient.parseClubSettingsObject(offObj, clubId: 7)
        XCTAssertFalse(off.allowOpponentHud)

        let missingObj = try MiniJson.parseObject(#"{"club_id": 7}"#)
        let missing = PokerApiClient.parseClubSettingsObject(missingObj, clubId: 7)
        XCTAssertTrue(missing.allowOpponentHud)
    }

    func testParseStatsEntitlementAndErrors() throws {
        let json = """
        {
          "is_pro": true,
          "tier": "credit_pass",
          "source": "credit_pass",
          "expires_at_secs": 1800000000,
          "trial_available": false,
          "trial_used": true,
          "trial_active": false,
          "trial_started_at_secs": 1799000000,
          "pass_expires_at_secs": 1800000000,
          "sub_provider": null,
          "sub_status": null,
          "sub_expires_at_secs": null,
          "credit_passes": [
            { "pass_kind": "24h", "cost_centi": 200, "duration_secs": 86400 },
            { "pass_kind": "7d", "cost_centi": 500, "duration_secs": 604800 },
            { "pass_kind": "30d", "cost_centi": 1500, "duration_secs": 2592000 }
          ],
          "pro_monthly_sku": "",
          "pro_annual_sku": "",
          "compliance_notice": "Play Chips • No Cash Value"
        }
        """.data(using: .utf8)!
        let ent = try PokerApiClient.parseStatsEntitlement(json)
        XCTAssertTrue(ent.isPro)
        XCTAssertEqual(ent.tier, "credit_pass")
        XCTAssertEqual(ent.creditPasses.count, 3)
        XCTAssertEqual(ent.creditPasses[1].costCenti, 500)
        XCTAssertTrue(ent.trialUsed)
        XCTAssertFalse(ent.trialAvailable)
        XCTAssertEqual(ent.complianceNotice, "Play Chips • No Cash Value")

        XCTAssertEqual(
            formatUserFriendlyError("HTTP 403 (stats_disabled): disabled"),
            "Table Intel & Smart HUD is currently disabled."
        )
        XCTAssertTrue(
            formatUserFriendlyError("HTTP 403 (pro_required): ").localizedCaseInsensitiveContains("Pro")
        )
    }

    func testParseTableHudResponse() throws {
        let json = """
        {
          "table_id": 42,
          "club_id": 10,
          "variant": "Nlh",
          "format": "cash",
          "club_hud_enabled": true,
          "hud_allowed": true,
          "is_pro": true,
          "compliance_notice": "Play Chips • No Cash Value",
          "players": [
            {
              "seat": 1,
              "user_id": 202,
              "display_name": "Villain",
              "is_self": false,
              "stats_suppressed": false,
              "pro_locked": false,
              "note": { "color_tag": "red", "note_text": "3-bets light", "updated_at_ms": 1700000000000 },
              "hands_dealt": 55,
              "sample_confidence": "developing",
              "vpip": 34.5,
              "pfr": 24.0,
              "archetype": { "key": "lag", "label": "LAG", "summary": "Loose aggressive" },
              "af": 3.1,
              "threebet_pct": 11.2
            },
            {
              "seat": 2,
              "user_id": 303,
              "display_name": "Hidden",
              "is_self": false,
              "stats_suppressed": true,
              "note": { "color_tag": "blue", "updated_at_ms": 1700000000100 }
            }
          ]
        }
        """.data(using: .utf8)!
        let hud = try PokerApiClient.parseTableHudResponse(json)
        XCTAssertEqual(hud.tableId, 42)
        XCTAssertTrue(hud.hudAllowed)
        XCTAssertEqual(hud.players.count, 2)
        XCTAssertEqual(hud.players[0].vpip, 34.5)
        XCTAssertEqual(hud.players[0].archetype?.label, "LAG")
        XCTAssertEqual(hud.players[0].note?.colorTag, "red")
        XCTAssertEqual(hud.players[0].note?.noteText, "3-bets light")
        XCTAssertTrue(hud.players[1].statsSuppressed)
        XCTAssertNil(hud.players[1].vpip)
        XCTAssertEqual(hud.players[1].note?.colorTag, "blue")
    }

    func testParseOpponentIntelFreeAndProAndMyStats() throws {
        let freeJson = """
        {
          "target_user_id": 202,
          "club_id": 10,
          "variant": "all",
          "is_self": false,
          "hud_allowed": true,
          "stats_suppressed": false,
          "is_pro": false,
          "pro_locked": true,
          "note": { "color_tag": "green", "updated_at_ms": 100 },
          "hands_dealt": 40,
          "sample_confidence": "developing",
          "basics": { "vpip": 22.5, "pfr": 17.5, "wtsd": 26.0, "wsd": 52.0, "wwsf": 45.0, "bb_per_100": 4.2, "af": 2.1, "afq": 48.0 },
          "archetype": { "key": "tag", "label": "TAG", "summary": "Tight aggressive" },
          "compliance_notice": "Play Chips • No Cash Value"
        }
        """.data(using: .utf8)!
        let freeIntel = try PokerApiClient.parseOpponentIntelResponse(freeJson)
        XCTAssertTrue(freeIntel.proLocked)
        XCTAssertEqual(freeIntel.basics?.vpip, 22.5)
        XCTAssertNil(freeIntel.advanced)
        XCTAssertNil(freeIntel.h2h)
        XCTAssertNil(freeIntel.exploitTips)

        let proJson = """
        {
          "target_user_id": 202,
          "club_id": 10,
          "variant": "Nlh",
          "is_self": false,
          "hud_allowed": true,
          "stats_suppressed": false,
          "is_pro": true,
          "pro_locked": false,
          "note": { "color_tag": "yellow", "note_text": "Folds to c-bet", "updated_at_ms": 200 },
          "hands_dealt": 120,
          "sample_confidence": "reliable",
          "basics": { "vpip": 28.0, "pfr": 21.0, "bb_per_100": -6.5 },
          "archetype": { "key": "tag", "label": "TAG", "summary": "Balanced" },
          "advanced": { "threebet_pct": 9.5, "straddle_pct": 2.0, "saw_flop_pct": 31.0, "cbet_flop_pct": 68.0 },
          "by_position": [{ "position": "btn", "hands_dealt": 25, "vpip": 40.0, "pfr": 32.0, "bb_per_100": 12.0 }],
          "by_stack": [{ "stack_bucket": "gt100", "hands_dealt": 80, "vpip": 27.0, "pfr": 20.0, "bb_per_100": -3.0 }],
          "sizing": { "small_cnt": 10, "med_cnt": 20, "large_cnt": 5, "overbet_cnt": 5, "small_pct": 25.0, "med_pct": 50.0, "large_pct": 12.5, "overbet_pct": 12.5 },
          "profit_split": { "total_bb_won_x100": -780, "showdown_bb_won_x100": 100, "non_showdown_bb_won_x100": -880, "bb_per_100": -6.5, "showdown_bb_per_100": 0.8, "non_showdown_bb_per_100": -7.3 },
          "h2h": { "hands_together": 60, "hero_net_chips": 1450, "hero_net_bb_per_100": 18.2, "biggest_pot_won": 900, "biggest_pot_lost": 300, "hero_3bet_vs_pct": 15.0 },
          "exploit_tips": [{ "title": "Over-folds to 3-bets", "body": "3-bet wider in position.", "severity": "high", "tone": "exploit" }],
          "showdowns": [{ "hand_id": 999, "table_id": 42, "club_id": 10, "user_id": 202, "variant": "Nlh", "hole_cards": ["As", "Kd"], "board_cards": ["Ah", "7c", "2d"], "hand_category": "Top Pair", "net_delta": 500, "pot_size": 1000, "timestamp_ms": 1700000000000 }],
          "compliance_notice": "Play Chips • No Cash Value"
        }
        """.data(using: .utf8)!
        let proIntel = try PokerApiClient.parseOpponentIntelResponse(proJson)
        XCTAssertFalse(proIntel.proLocked)
        XCTAssertEqual(proIntel.advanced?.threebetPct, 9.5)
        XCTAssertEqual(proIntel.h2h?.handsTogether, 60)
        XCTAssertEqual(proIntel.h2h?.heroNetChips, 1450)
        XCTAssertEqual(proIntel.exploitTips?.first?.tone, "exploit")
        XCTAssertEqual(proIntel.showdowns?.first?.holeCards, ["As", "Kd"])
        XCTAssertEqual(parsePokerCardCode("As")?.canonicalCode, "As")
        XCTAssertEqual(parsePokerCardCode("10h")?.canonicalCode, "Th")
        XCTAssertEqual(parsePokerCardCode("2c")?.canonicalCode, "2c")

        let myStatsJson = """
        {
          "user_id": 101,
          "scope_kind": "global_self",
          "club_id": null,
          "variant": "all",
          "format": "all",
          "is_pro": false,
          "pro_locked": true,
          "hands_dealt": 85,
          "sample_confidence": "developing",
          "basics": { "vpip": 23.0, "pfr": 18.0, "bb_per_100": 7.5 },
          "archetype": { "key": "tag", "label": "TAG", "summary": "Solid" },
          "tournament_career": {
            "tournaments_played": 4,
            "itm_count": 2,
            "itm_pct": 50.0,
            "wins": 1,
            "total_payout_chips": 12000,
            "total_knockouts": 3,
            "bounties_won_chips": 1500,
            "avg_finish_rank": 2.5,
            "total_entries": 5,
            "total_rebuys": 1,
            "total_addons": 2
          },
          "compliance_notice": "Play Chips • No Cash Value"
        }
        """.data(using: .utf8)!
        let myStats = try PokerApiClient.parseMyStatsResponse(myStatsJson)
        XCTAssertTrue(myStats.proLocked)
        XCTAssertEqual(myStats.handsDealt, 85)
        XCTAssertEqual(myStats.tournamentCareer.wins, 1)
        XCTAssertEqual(myStats.tournamentCareer.avgFinishRank, 2.5)
        XCTAssertEqual(myStats.tournamentCareer.totalAddons, 2)
        XCTAssertNil(myStats.leaks)
    }

    func testParseSmartNotificationsFieldsAndPayloadFallbacks() throws {
        let json = """
        {
          "unread_count": 3,
          "action_required_count": 1,
          "notifications": [
            {
              "notification_id": 501,
              "kind": "CLUB_JOIN_REQUEST",
              "club_id": 12,
              "table_id": null,
              "title": "Join Request",
              "body": "Alice wants to join.",
              "is_read": false,
              "created_at_secs": 1700001000,
              "action_required": true,
              "resolved_at_secs": null,
              "resolution_label": null,
              "payload_json": { "applicant_user_id": 777 }
            },
            {
              "notification_id": 502,
              "kind": "TOURNAMENT_ENTRY_REQUEST",
              "club_id": 12,
              "table_id": null,
              "title": "Tournament Entry",
              "body": "Bob requested entry.",
              "is_read": true,
              "created_at_secs": 1700000900,
              "action_required": true,
              "resolved_at_secs": 1700000950,
              "resolution_label": "Approved",
              "payload_json": { "requester_user_id": 888, "tournament_id": 55 }
            },
            {
              "notification_id": 503,
              "kind": "TOURNAMENT_FINISHED",
              "club_id": 12,
              "table_id": null,
              "title": "Tournament Ended",
              "body": "GG!",
              "is_read": false,
              "created_at_secs": 1700000800,
              "action_required": false,
              "resolved_at_secs": 1700000810,
              "resolution_label": "Finished",
              "payload_json": "{\\"user_id\\": 999, \\"tournament_id\\": 56}"
            }
          ]
        }
        """.data(using: .utf8)!

        let resp = try PokerApiClient.parseNotificationsResponse(json)
        XCTAssertEqual(resp.unreadCount, 3)
        XCTAssertEqual(resp.actionRequiredCount, 1)
        XCTAssertEqual(resp.notifications.count, 3)

        let n0 = resp.notifications[0]
        XCTAssertTrue(n0.actionRequired)
        XCTAssertTrue(n0.isActionablePending)
        XCTAssertNil(n0.resolvedAtSecs)
        XCTAssertNil(n0.resolutionLabel)
        XCTAssertEqual(n0.applicantUserId, 777)

        let n1 = resp.notifications[1]
        XCTAssertTrue(n1.actionRequired)
        XCTAssertFalse(n1.isActionablePending)
        XCTAssertEqual(n1.resolvedAtSecs, 1700000950)
        XCTAssertEqual(n1.resolutionLabel, "Approved")
        XCTAssertEqual(n1.applicantUserId, 888)
        XCTAssertEqual(n1.tournamentId, 55)

        let n2 = resp.notifications[2]
        XCTAssertFalse(n2.actionRequired)
        XCTAssertFalse(n2.isActionablePending)
        XCTAssertEqual(n2.resolutionLabel, "Finished")
        XCTAssertEqual(n2.applicantUserId, 999)
        XCTAssertEqual(n2.tournamentId, 56)
    }

    // MARK: - Phase 1 Parity: RemoteConfig, StatsModels & TournamentModels

    private static let complianceBannedWords = [
        "rake", "real money", "real-money", "cashout", "cash out", "cash-out",
        "agent", "union", "withdraw", "withdrawal", "deposit", "payout",
        "settlement", "debt", "owe", "owes", "owed", "upi", "inr", "usd",
    ]

    private func assertComplianceClean(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        let lower = text.lowercased()
        for word in Self.complianceBannedWords {
            let pattern = "\\b" + NSRegularExpression.escapedPattern(for: word) + "\\b"
            let regex = try! NSRegularExpression(pattern: pattern, options: [])
            let range = NSRange(lower.startIndex..<lower.endIndex, in: lower)
            XCTAssertNil(
                regex.firstMatch(in: lower, options: [], range: range),
                "Found forbidden term '\(word)' in: \(text)",
                file: file,
                line: line
            )
        }
        for sym in ["₹", "$", "€", "£"] {
            XCTAssertFalse(text.contains(sym), "Found forbidden currency symbol '\(sym)' in: \(text)", file: file, line: line)
        }
    }

    func testRemoteConfigFlagsDefaultsAndSoftUpdateGate() throws {
        let fallback = try JSONDecoder().decode(RemoteConfig.self, from: Data(#"{"schema_version": 1}"#.utf8))
        XCTAssertFalse(fallback.stats.enabled)
        XCTAssertTrue(fallback.stats.opponentHudEnabled)
        XCTAssertFalse(fallback.tournaments.enabled)
        XCTAssertEqual(fallback.tournaments.maxPlayers, 90)
        XCTAssertEqual(fallback.tournaments.maxTablesPerTournament, 10)
        XCTAssertFalse(fallback.tables.clubPoolEnabled)
        XCTAssertEqual(fallback.tables.clubPoolMaxBps, 1000)

        let raw = """
        {
          "schema_version": 1,
          "platforms": {
            "ios": { "min_supported_build": 10, "recommended_build": 45 }
          },
          "tables": {
            "club_pool_enabled": true,
            "limits": { "club_pool_max_bps": 2500 }
          },
          "tournaments": {
            "enabled": true,
            "max_players": 180,
            "max_tables_per_tournament": 20
          },
          "stats": {
            "enabled": true,
            "min_hands_for_archetype": 40,
            "min_hands_for_reliable": 25
          }
        }
        """.data(using: .utf8)!
        let parsed = try JSONDecoder().decode(RemoteConfig.self, from: raw)
        XCTAssertTrue(parsed.tables.clubPoolEnabled)
        XCTAssertEqual(parsed.tables.clubPoolMaxBps, 1000) // clamped <= 1000
        XCTAssertTrue(parsed.tournaments.enabled)
        XCTAssertEqual(parsed.tournaments.maxPlayers, 180)
        XCTAssertEqual(parsed.tournaments.maxTablesPerTournament, 20)
        XCTAssertEqual(parsed.stats.minHandsForArchetype, 40)
        XCTAssertEqual(parsed.stats.minHandsForReliable, 40) // clamped >= minHandsForArchetype

        // Extreme tournament clamping
        let clampedRaw = """
        {
          "tournaments": { "max_players": 9999, "max_tables_per_tournament": 0 }
        }
        """.data(using: .utf8)!
        let clamped = try JSONDecoder().decode(RemoteConfig.self, from: clampedRaw)
        XCTAssertEqual(clamped.tournaments.maxPlayers, 500)
        XCTAssertEqual(clamped.tournaments.maxTablesPerTournament, 1)

        // Soft update gate and none when current >= recommended
        if case let .softUpdate(recommendedBuild, _, _) = parsed.evaluateAppGate(currentBuild: 38, isInActiveTable: false) {
            XCTAssertEqual(recommendedBuild, 45)
        } else {
            XCTFail("Expected softUpdate for build 38 in [10, 45)")
        }
        XCTAssertEqual(.none, parsed.evaluateAppGate(currentBuild: 45, isInActiveTable: false))
    }

    func testStatsTrialRedeemNoteAndProMyStatsParsing() throws {
        let trialData = """
        {
          "activated": true,
          "is_pro": true,
          "tier": "trial",
          "source": "trial",
          "expires_at_secs": 1800000000,
          "trial_available": false,
          "trial_used": true,
          "trial_active": true,
          "credit_passes": []
        }
        """.data(using: .utf8)!
        let trial = try PokerApiClient.parseStatsTrialActivation(trialData)
        XCTAssertTrue(trial.activated)
        XCTAssertTrue(trial.entitlement.isPro)
        XCTAssertTrue(trial.entitlement.trialActive)
        XCTAssertEqual(trial.entitlement.expiresAtSecs, 1_800_000_000)
        XCTAssertEqual(trial.entitlement.sourceDisplayLabel, "Free Trial")

        let redeemData = """
        {
          "pass_kind": "7d",
          "charged_centi": 500,
          "balance_after_centi": 1200,
          "idempotent_replay": false,
          "entitlement": {
            "is_pro": true,
            "tier": "credit_pass",
            "source": "credit_pass",
            "expires_at_secs": 1800604800,
            "trial_available": false,
            "trial_used": true,
            "trial_active": false,
            "credit_passes": [
              { "pass_kind": "24h", "cost_centi": 200, "duration_secs": 86400 },
              { "pass_kind": "7d", "cost_centi": 500, "duration_secs": 604800 },
              { "pass_kind": "30d", "cost_centi": 1500, "duration_secs": 2592000 }
            ]
          }
        }
        """.data(using: .utf8)!
        let redeem = try PokerApiClient.parseStatsRedeemPass(redeemData)
        XCTAssertEqual(redeem.passKind, "7d")
        XCTAssertEqual(redeem.chargedCenti, 500)
        XCTAssertEqual(redeem.balanceAfterCenti, 1200)
        XCTAssertFalse(redeem.idempotentReplay)
        XCTAssertEqual(redeem.entitlement.sourceDisplayLabel, "Credit Pass")
        XCTAssertEqual(redeem.entitlement.creditPasses.map(\.costCenti), [200, 500, 1500])
        XCTAssertEqual(redeem.entitlement.creditPasses[0].displayLabel, "24-Hour Pass")
        XCTAssertEqual(redeem.entitlement.creditPasses[1].displayLabel, "7-Day Pass")
        XCTAssertEqual(redeem.entitlement.creditPasses[2].displayLabel, "30-Day Pass")
        XCTAssertTrue(redeem.entitlement.creditPasses[0].subtitle.contains("1 day"))
        XCTAssertTrue(redeem.entitlement.creditPasses[1].subtitle.contains("7 days"))

        let noteData = #"{"owner_user_id":1,"target_user_id":2,"color_tag":"blue","updated_at_ms":1000,"is_pro":false}"#.data(using: .utf8)!
        let note = try PokerApiClient.parseUpsertPlayerNoteResponse(noteData)
        XCTAssertEqual(note.colorTag, "blue")
        XCTAssertNil(note.noteText)
        XCTAssertFalse(note.isPro)

        let proMyStatsData = """
        {
          "user_id": 101,
          "scope_kind": "global_self",
          "club_id": null,
          "variant": "all",
          "format": "all",
          "is_pro": true,
          "pro_locked": false,
          "hands_dealt": 310,
          "sample_confidence": "reliable",
          "basics": { "vpip": 23.0, "pfr": 18.5, "wtsd": 26.0, "wsd": 54.0, "wwsf": 48.0, "bb_per_100": 9.4, "af": 3.1, "afq": 52.0 },
          "archetype": { "key": "tag", "label": "TAG", "summary": "Solid tight-aggressive." },
          "tournament_career": { "tournaments_played": 12, "itm_count": 4, "itm_pct": 33.3, "wins": 1, "total_payout_chips": 25000, "total_knockouts": 7, "bounties_won_chips": 2800, "avg_finish_rank": 4.5, "total_entries": 14, "total_rebuys": 2, "total_addons": 1 },
          "advanced": { "threebet_pct": 8.0, "straddle_pct": 2.0, "saw_flop_pct": 25.0 },
          "by_position": [{ "position": "co", "hands_dealt": 50, "vpip": 29.0, "pfr": 25.0, "bb_per_100": 18.2 }],
          "by_stack": [{ "stack_bucket": "b60_100", "hands_dealt": 100, "vpip": 22.0, "pfr": 19.0, "bb_per_100": 7.5 }],
          "sizing": { "small_cnt": 15, "med_cnt": 15, "large_cnt": 10, "overbet_cnt": 0, "small_pct": 37.5, "med_pct": 37.5, "large_pct": 25.0, "overbet_pct": 0.0 },
          "profit_split": { "total_bb_won_x100": 2914, "showdown_bb_won_x100": 1800, "non_showdown_bb_won_x100": 1114, "bb_per_100": 9.4, "showdown_bb_per_100": 5.8, "non_showdown_bb_per_100": 3.6 },
          "leaks": [{ "title": "Small Blind Defense", "body": "Defends too wide OOP.", "estimated_impact": "~2–4 BB/100" }],
          "showdowns": [{ "hand_id": 701, "table_id": 12, "user_id": 101, "variant": "Plo4", "hole_cards": ["As", "Ah", "Ks", "Qh"], "board_cards": ["9s", "5s", "2s"], "hand_category": "Flush", "net_delta": 1200, "pot_size": 2400, "timestamp_ms": 1700001000000 }],
          "compliance_notice": "Play Chips analytics only — No Cash Value."
        }
        """.data(using: .utf8)!
        let proStats = try PokerApiClient.parseMyStatsResponse(proMyStatsData)
        XCTAssertTrue(proStats.isPro)
        XCTAssertFalse(proStats.proLocked)
        XCTAssertEqual(proStats.sampleConfidence, "reliable")
        XCTAssertEqual(proStats.archetype.label, "TAG")
        XCTAssertEqual(proStats.handsDealt, 310)
        XCTAssertEqual(proStats.basics.bbPer100, 9.4, accuracy: 0.001)
        XCTAssertEqual(proStats.tournamentCareer.bountiesWonChips, 2800)
        XCTAssertEqual(proStats.byPosition?.first?.displayLabel, "CO")
        XCTAssertEqual(proStats.byStack?.first?.displayLabel, "60–100 BB")
        XCTAssertEqual(proStats.leaks?.count, 1)
        XCTAssertEqual(proStats.showdowns?.first?.holeCards.count, 4)
        XCTAssertNil(parsePokerCardCode("ZZ"))
        XCTAssertEqual(StatsColorTag.fromWire("PURPLE"), .purple)
        XCTAssertTrue(StatsColorTag.yellow.isProOnly)
        XCTAssertTrue(StatsColorTag.purple.isProOnly)
        XCTAssertFalse(StatsColorTag.red.isProOnly)
        XCTAssertEqual(StatsColorTag.fromWire("unknown"), .none)

        assertComplianceClean(STATS_COMPLIANCE_DEFAULT_NOTICE)
        assertComplianceClean(proStats.complianceNotice)
        assertComplianceClean(formatUserFriendlyError("stats_disabled", statusCode: 403, errorCode: "stats_disabled"))
        assertComplianceClean(formatUserFriendlyError("pro_required", statusCode: 403, errorCode: "pro_required"))
    }

    func testTournamentStatusesEnumsAndPayoutSchemeRoundTrip() {
        XCTAssertEqual(TournamentStatus.fromWire("  HAND_FOR_HAND "), .handForHand)
        XCTAssertEqual(TournamentStatus.fromWire("ON_BREAK"), .onBreak)
        XCTAssertEqual(TournamentStatus.fromWire("mystery"), .registering)
        XCTAssertEqual(TournamentStatus.fromWire(nil), .registering)
        XCTAssertTrue(TournamentStatus.running.isLive)
        XCTAssertTrue(TournamentStatus.onBreak.isLive)
        XCTAssertTrue(TournamentStatus.handForHand.isLive)
        XCTAssertTrue(TournamentStatus.paused.isLive)
        XCTAssertFalse(TournamentStatus.registering.isLive)
        XCTAssertTrue(TournamentStatus.registering.isUpcoming)
        XCTAssertTrue(TournamentStatus.finished.isCompleted)
        XCTAssertTrue(TournamentStatus.cancelled.isCompleted)

        XCTAssertEqual(TournamentEntryStatus.fromWire("SEATED"), .seated)
        XCTAssertEqual(TournamentEntryStatus.fromWire("unknown"), .registered)
        XCTAssertEqual(TournamentTableStatus.fromWire("broken"), .broken)
        XCTAssertEqual(TournamentStartMode.fromWire("scheduled"), .scheduled)
        XCTAssertEqual(TournamentEntryMode.fromWire("rebuyaddon"), .rebuyAddon)
        XCTAssertEqual(TournamentBountyMode.fromWire("progressive"), .progressive)
        XCTAssertEqual(TournamentBlindSpeed.fromWire("hyper"), .hyper)

        let custom = TournamentPayoutScheme.custom([6000, 4000])
        XCTAssertEqual(TournamentPayoutScheme.fromJson(custom.toJsonValue()), custom)
        XCTAssertEqual(TournamentPayoutScheme.fromJson(.string("WinnerTakeAll")), .winnerTakeAll)
        XCTAssertEqual(TournamentPayoutScheme.fromJson(.string("Top2")), .top2)
        XCTAssertEqual(TournamentPayoutScheme.fromJson(.string("Top15Pct")), .top15Pct)
        XCTAssertEqual(TournamentPayoutScheme.fromJson(.string("Top20Pct")), .top20Pct)
        XCTAssertEqual(TournamentPayoutScheme.fromJson(nil), .top3)
    }

    func testTournamentWsAllSevenEventsAndPendingEntries() {
        let hudJson = #"{"server_seq":1,"server_time_ms":1000,"tournament_id":9,"type":"TournamentHudUpdate","payload":{"status":"hand_for_hand","current_level":4,"current_level_idx":3,"is_break":false,"small_blind":200,"big_blind":400,"ante":400,"big_blind_ante":true,"next_small_blind":300,"next_big_blind":600,"next_ante":600,"next_big_blind_ante":true,"level_remaining_ms":120000,"players_remaining":4,"total_entries":20,"active_tables":1,"avg_stack":50000,"prize_pool_chips":18000,"late_reg_closed":true,"hand_for_hand":true,"paid_places":3,"pending_entries":3}}"#
        let hudNoPendingJson = #"{"server_seq":1,"server_time_ms":1000,"tournament_id":9,"type":"TournamentHudUpdate","payload":{"status":"running","current_level":1,"level_remaining_ms":60000}}"#
        let moveJson = #"{"server_seq":2,"server_time_ms":1001,"tournament_id":9,"type":"TournamentTableMoved","payload":{"user_id":55,"from_table_id":10,"from_seat":2,"to_table_id":11,"to_table_number":1,"to_seat":4,"stack_chips":12500,"is_final_table":true,"reason":"final_table"}}"#
        let brkStartJson = #"{"server_seq":3,"server_time_ms":1002,"tournament_id":9,"type":"TournamentBreakStarted","payload":{"duration_secs":300,"remaining_ms":300000,"manual":true,"message":"5m chip race break"}}"#
        let brkEndJson = #"{"server_seq":4,"server_time_ms":1003,"tournament_id":9,"type":"TournamentBreakEnded","payload":{"current_level":5,"small_blind":300,"big_blind":600,"ante":600,"big_blind_ante":true}}"#
        let annJson = #"{"server_seq":5,"server_time_ms":1004,"tournament_id":9,"type":"TournamentAnnouncement","payload":{"message":"Final table starts shortly!","actor_user_id":1}}"#
        let elimJson = #"{"server_seq":6,"server_time_ms":1005,"tournament_id":9,"type":"TournamentEliminated","payload":{"user_id":55,"display_name":"Hero","table_id":11,"seat":4,"finish_rank":4,"eliminated_by":[77],"bounty_locked_chips":200,"bounty_head_added_chips":200,"players_remaining":3,"can_reenter":false}}"#
        let finJson = #"{"server_seq":7,"server_time_ms":1006,"tournament_id":9,"type":"TournamentFinished","payload":{"winner_user_id":77,"winner_display_name":"Champ","winner_payout_chips":9000,"winner_bounties_won_chips":1500,"prize_pool_chips":18000,"total_entries":20}}"#

        guard let hudEnv = TournamentWsEnvelope.parse(jsonText: hudJson),
              case let .hudUpdate(hud) = hudEnv.event
        else { return XCTFail("Expected hudUpdate") }
        XCTAssertEqual(hud.status, .handForHand)
        XCTAssertTrue(hud.handForHand)
        XCTAssertEqual(hud.paidPlaces, 3)
        XCTAssertEqual(hud.pendingEntries, 3)

        guard let hudNoPendingEnv = TournamentWsEnvelope.parse(jsonText: hudNoPendingJson),
              case let .hudUpdate(hudNoPending) = hudNoPendingEnv.event
        else { return XCTFail("Expected hudUpdate without pending_entries") }
        XCTAssertNil(hudNoPending.pendingEntries)

        guard let moveEnv = TournamentWsEnvelope.parse(jsonText: moveJson),
              case let .tableMoved(move) = moveEnv.event
        else { return XCTFail("Expected tableMoved") }
        XCTAssertEqual(move.toTableId, 11)
        XCTAssertEqual(move.bannerMessage, "Moved to Final Table • Seat 5")
        var breakMove = move
        breakMove.isFinalTable = false
        breakMove.reason = "table_break"
        XCTAssertEqual(breakMove.bannerMessage, "Table broke • Moved to Table 1 • Seat 5")
        breakMove.reason = "balance"
        XCTAssertEqual(breakMove.bannerMessage, "Balanced to Table 1 • Seat 5")

        guard let brkStartEnv = TournamentWsEnvelope.parse(jsonText: brkStartJson),
              case let .breakStarted(brk) = brkStartEnv.event
        else { return XCTFail("Expected breakStarted") }
        XCTAssertEqual(brk.remainingMs, 300_000)

        guard let brkEndEnv = TournamentWsEnvelope.parse(jsonText: brkEndJson),
              case let .breakEnded(ended) = brkEndEnv.event
        else { return XCTFail("Expected breakEnded") }
        XCTAssertEqual(ended.bigBlind, 600)

        guard let annEnv = TournamentWsEnvelope.parse(jsonText: annJson),
              case let .announcement(ann) = annEnv.event
        else { return XCTFail("Expected announcement") }
        XCTAssertEqual(ann.message, "Final table starts shortly!")

        guard let elimEnv = TournamentWsEnvelope.parse(jsonText: elimJson),
              case let .eliminated(elim) = elimEnv.event
        else { return XCTFail("Expected eliminated") }
        XCTAssertEqual(elim.finishRank, 4)
        XCTAssertEqual(elim.eliminatedBy, [77])

        guard let finEnv = TournamentWsEnvelope.parse(jsonText: finJson),
              case let .finished(fin) = finEnv.event
        else { return XCTFail("Expected finished") }
        XCTAssertEqual(fin.winnerDisplayName, "Champ")
        XCTAssertEqual(fin.totalEntries, 20)

        XCTAssertNil(TournamentWsEnvelope.parse(jsonText: #"{"server_seq":8,"tournament_id":9,"type":"UnknownEvent","payload":{}}"#))

        // Countdown tick advances active tournament HUD & break timers, pauses when paused
        var state = TableUiState(
            isPaused: false,
            tournamentHud: hud,
            tournamentBreak: TournamentBreakState(durationSecs: 300, remainingMs: 300_000, manual: true, message: "Break")
        )
        state = TableStateReducer.advanceCountdowns(state, deltaMs: 1000)
        XCTAssertEqual(state.tournamentHud?.levelRemainingMs, 119_000)
        XCTAssertEqual(state.tournamentBreak?.remainingMs, 299_000)

        state.isPaused = true
        let paused = TableStateReducer.advanceCountdowns(state, deltaMs: 1000)
        XCTAssertEqual(paused.tournamentHud?.levelRemainingMs, 119_000)
        XCTAssertEqual(paused.tournamentBreak?.remainingMs, 299_000)
    }

    func testTournamentFormattersBlindScheduleAndShareCompliance() {
        XCTAssertEqual(formatTournamentClock(244_500), "04:05")
        XCTAssertEqual(formatTournamentClock(3_723_000), "1:02:03")
        XCTAssertEqual(formatTournamentBlinds(smallBlind: 100, bigBlind: 200, ante: 200, bigBlindAnte: true), "100/200 (BBA 200)")
        XCTAssertEqual(formatTournamentBlinds(smallBlind: 100, bigBlind: 200, ante: 25, bigBlindAnte: false), "100/200 (Ante 25)")
        XCTAssertEqual(formatTournamentBlinds(smallBlind: 100, bigBlind: 200, ante: 0, bigBlindAnte: false, isBreak: true), "BREAK")
        XCTAssertEqual(formatOrdinalRank(1), "1st")
        XCTAssertEqual(formatOrdinalRank(2), "2nd")
        XCTAssertEqual(formatOrdinalRank(3), "3rd")
        XCTAssertEqual(formatOrdinalRank(11), "11th")
        XCTAssertEqual(formatOrdinalRank(22), "22nd")

        let levels = generateDefaultBlindSchedule(speed: .turbo, startingStack: 10_000, bigBlindAnte: true)
        XCTAssertTrue(levels.contains { $0.isBreak })
        XCTAssertEqual(levels.first?.durationSecs, 300)

        let memberResults = TournamentResultsResponse(
            tournamentId: 42,
            clubId: 9,
            name: "Sunday Main Event",
            status: .finished,
            prizePoolChips: 21_000,
            bountyPoolChips: 5_600,
            totalPayoutsChips: 21_000,
            totalBountiesWonChips: 5_600,
            totalEntries: 28,
            totalRebuys: 0,
            totalAddons: 0,
            payouts: [10_500, 6_300, 4_200],
            rankings: [
                TournamentRankingItem(
                    userId: 1, displayName: "Alice", status: .finished, finishRank: 1,
                    payoutChips: 10_500, bountiesWonChips: 1_400, currentBountyChips: 0,
                    knockouts: 4, entryCount: 1, rebuyCount: 0, addonTaken: false,
                    eliminatedBy: [], eliminatedAtMs: nil
                ),
                TournamentRankingItem(
                    userId: 2, displayName: "Bob, Jr.", status: .eliminated, finishRank: 2,
                    payoutChips: 6_300, bountiesWonChips: 400, currentBountyChips: 0,
                    knockouts: 2, entryCount: 2, rebuyCount: 0, addonTaken: false,
                    eliminatedBy: [1], eliminatedAtMs: 1_700_001_000_000
                ),
            ],
            startedAtMs: 1_700_000_000_000,
            endedAtMs: 1_700_002_000_000,
            isDirector: false,
            clubPoolChips: 1_400,
            clubPoolEntryBps: 500,
            totalBuyinCollected: 28_000
        )

        let defaultUrlShare = formatTournamentResultsShareText(memberResults, includeClubPool: false)
        XCTAssertTrue(defaultUrlShare.contains("Play on Ace Kicker: https://acekicker.app"))
        XCTAssertFalse(defaultUrlShare.contains("Club Pool"))
        XCTAssertTrue(defaultUrlShare.contains("Virtual Play Chips • No Cash Value"))
        assertComplianceClean(defaultUrlShare)

        let customUrlDirShare = formatTournamentResultsShareText(
            memberResults,
            includeClubPool: true,
            shareUrl: "https://acekicker.app/tourney/ABCD2345"
        )
        XCTAssertTrue(customUrlDirShare.contains("Play on Ace Kicker: https://acekicker.app/tourney/ABCD2345"))
        // Note: iOS NumberFormatter uses en_US_POSIX which omits grouping commas ("1400" vs Android "1,400").
        XCTAssertTrue(customUrlDirShare.contains("Club Pool 1400"))
        assertComplianceClean(customUrlDirShare)

        let memberCsv = formatTournamentResultsCsv(memberResults, includeClubPool: false)
        XCTAssertTrue(memberCsv.contains("\"Bob, Jr.\""))
        XCTAssertFalse(memberCsv.contains("Club Pool"))
        assertComplianceClean(memberCsv)

        let dirCsv = formatTournamentResultsCsv(memberResults, includeClubPool: true)
        XCTAssertTrue(dirCsv.contains(",Club Pool (Play Chips),,1400,0,0,0,0,"))
        assertComplianceClean(dirCsv)

        let lobby = TournamentLobbyResponse(
            id: 5, clubId: 2, creatorUserId: 9, name: "Rebuy Event", status: .onBreak,
            config: TournamentConfig(entryMode: .rebuyAddon, rebuyLevels: 2, addonChips: 5000, addonCostChips: 500),
            blindLevels: [
                BlindLevel(level: 1, smallBlind: 25, bigBlind: 50, isBreak: false),
                BlindLevel(level: 2, smallBlind: 50, bigBlind: 100, isBreak: false),
                BlindLevel(level: 2, smallBlind: 0, bigBlind: 0, isBreak: true),
            ],
            currentLevelIdx: 2, levelRemainingMs: 180_000,
            currentBlinds: CurrentBlindsSummary(level: 2, smallBlind: 0, bigBlind: 0, isBreak: true),
            nextBlinds: nil, lateRegClosed: false, prizePoolChips: 0, bountyPoolChips: 0,
            totalEntries: 1, totalRebuys: 0, totalAddons: 0, playersRemaining: 1, avgStack: 5000,
            payouts: [], standings: [], tables: [], events: [],
            myEntry: TournamentMyEntry(
                userId: 1, displayName: "Hero", status: .seated, entryCount: 1, rebuyCount: 0,
                addonTaken: false, tableId: 99, seatIdx: 0, stackChips: 5000,
                currentBountyChips: 0, bountiesWonChips: 0, knockouts: 0, finishRank: nil,
                payoutChips: 0, canReenter: false
            ),
            isDirector: false, createdAtMs: 1, startedAtMs: 1, endedAtMs: nil, updatedAtMs: 1,
            clubPoolChips: nil, totalBuyinCollected: nil
        )
        XCTAssertEqual(lobby.playingLevelsStarted, 2)
        XCTAssertTrue(lobby.isHeroSeated)
        XCTAssertTrue(lobby.canHeroRebuy)
        XCTAssertTrue(lobby.canHeroAddon)
    }

    func testUniversalLinkHostAllowlistRejectsSpoofedHostsAndSchemes() {
        // Allowed production Universal Links & custom schemes
        XCTAssertEqual("ABCD2345", extractClubInviteCode("https://ACEKICKER.APP/join/abcd2345"))
        XCTAssertEqual("ABCD2345", extractClubInviteCode("https://api.acekicker.app:443/c/abcd2345"))
        XCTAssertEqual("ABCD2345", extractTournamentInviteCode("https://api.acekicker.app/tourney/abcd2345"))
        XCTAssertEqual("ABCD2345", extractTournamentInviteCode("acekicker://tourney/abcd2345?src=push"))
        XCTAssertEqual("ROOM42", extractTableRoomCode("https://api.acekicker.app/t/room42"))
        XCTAssertEqual("ROOM42", extractTableRoomCode("acekicker://t/room42"))
        XCTAssertEqual("ROOM42", extractTableRoomCode("acekicker://table/room42"))
        XCTAssertEqual("hand-1_a", extractSharedHandSlug("https://api.acekicker.app/h/hand-1_a"))

        // Rejected spoofed hosts, subdomains, userinfo, non-HTTPS, non-443 ports, traversal & bad schemes
        let rejectedClubLinks = [
            "https://evil.com/join/ABCD2345",
            "https://acekicker.app.evil.com/join/ABCD2345",
            "https://evil-acekicker.app/join/ABCD2345",
            "https://sub.acekicker.app/join/ABCD2345",
            "https://acekicker.app@evil.com/join/ABCD2345",
            "https://user:pass@acekicker.app/join/ABCD2345",
            "http://acekicker.app/join/ABCD2345",
            "https://acekicker.app:8443/join/ABCD2345",
            "https://acekicker.app./join/ABCD2345",
            "https://evil.com/?next=https://acekicker.app/join/ABCD2345",
            "evil.com/join/ABCD2345",
            "javascript://evil.com/join/ABCD2345",
            "https://acekicker.app/foo/join/ABCD2345",
            "https://acekicker.app/join/ABCD%2F123",
            "https://acekicker.app/join/ABCD2345\\@evil.com",
            "clubpoker://join/ABCD2345/extra",
        ]
        for link in rejectedClubLinks {
            XCTAssertNil(extractClubInviteCode(link), "Expected club invite rejection for: \(link)")
        }

        let rejectedTourneyLinks = [
            "https://evil.com/tourney/ABCD2345",
            "https://acekicker.app.evil.com/tourney/ABCD2345",
            "https://acekicker.app@evil.com/tourney/ABCD2345",
            "http://acekicker.app/tourney/ABCD2345",
            "https://acekicker.app:8443/tourney/ABCD2345",
            "javascript://acekicker.app/tourney/ABCD2345",
            "https://evil.com/foo bar/tourney/ABCD2345",
            "https://acekicker.app/tourney/ABCD2345/extra",
            "https://acekicker.app/evil/tourney/ABCD2345",
            "acekicker://tourney/ABCD2345/extra",
        ]
        for link in rejectedTourneyLinks {
            XCTAssertNil(extractTournamentInviteCode(link), "Expected tourney link rejection for: \(link)")
        }

        let rejectedTableLinks = [
            "https://evil.com/t/ROOM42",
            "https://acekicker.app.evil.com/t/ROOM42",
            "https://acekicker.app@evil.com/t/ROOM42",
            "http://acekicker.app/t/ROOM42",
            "https://acekicker.app:9443/t/ROOM42",
            "https://evil.com/?r=https://acekicker.app/t/ROOM42",
            "ftp://acekicker.app/t/ROOM42",
            "https://acekicker.app/t/ROOM%2F42",
            "https://acekicker.app/t/..%5cROOM42",
            "acekicker://t/ROOM42/extra",
        ]
        for link in rejectedTableLinks {
            XCTAssertNil(extractTableRoomCode(link), "Expected table link rejection for: \(link)")
        }

        let rejectedHandLinks = [
            "https://evil.com/h/slug1",
            "https://acekicker.app.evil.com/h/slug1",
            "https://acekicker.app@evil.com/h/slug1",
            "http://acekicker.app/h/slug1",
            "https://acekicker.app:8443/h/slug1",
            "javascript://acekicker.app/h/slug1",
            "https://acekicker.app/h/slug1\\evil",
            "https://acekicker.app/h/slug1%2fevil",
            "https://acekicker.app/other/h/slug1",
        ]
        for link in rejectedHandLinks {
            XCTAssertNil(extractSharedHandSlug(link), "Expected hand link rejection for: \(link)")
        }
    }

    func testCsvFormulaNeutralizationPreventsSpreadsheetInjection() {
        XCTAssertEqual("'=1+1", escapeCsvCell("=1+1"))
        XCTAssertEqual("'+cmd|' /C calc'!A0", escapeCsvCell("+cmd|' /C calc'!A0"))
        XCTAssertEqual("'-2+3", escapeCsvCell("-2+3"))
        XCTAssertEqual("'@SUM(1+1)", escapeCsvCell("@SUM(1+1)"))
        XCTAssertEqual("'\t=1+1", escapeCsvCell("\t=1+1"))
        XCTAssertEqual("\"'\r=1+1\"", escapeCsvCell("\r=1+1"))
        XCTAssertEqual("\"'\r\n=1+1\"", escapeCsvCell("\r\n=1+1"))
        XCTAssertEqual("\"'=1,2\"\"3\"", escapeCsvCell("=1,2\"3"))
        XCTAssertEqual("Normal Player", escapeCsvCell("Normal Player"))

        let ledger = CombinedLedgerResponse(
            clubId: 1,
            clubName: "Test Club",
            tableCount: 1,
            hasLiveTables: false,
            totalBuyIn: 1000,
            totalChipsOut: 1000,
            netCheck: 0,
            tables: [],
            rows: [
                CombinedLedgerPlayerRow(
                    userId: 1, displayName: "=HYPERLINK(\"https://evil.example\")",
                    chipsIn: 500, chipsOut: 900, netDelta: 400,
                    handsPlayed: 10, sessionsCount: 1, tablesPlayed: 1, isSeated: false
                ),
                CombinedLedgerPlayerRow(
                    userId: 2, displayName: "@SUM(A1:A2)",
                    chipsIn: 500, chipsOut: 100, netDelta: -400,
                    handsPlayed: 10, sessionsCount: 1, tablesPlayed: 1, isSeated: false
                ),
            ]
        )
        let ledgerCsv = formatCombinedLedgerCsv(ledger)
        XCTAssertTrue(ledgerCsv.contains("\"'=HYPERLINK(\"\"https://evil.example\"\")\",1,10,500,900,400"))
        // Leading formula trigger is prefixed, while numeric net delta remains an unquoted negative integer.
        XCTAssertTrue(ledgerCsv.contains("'@SUM(A1:A2),1,10,500,100,-400"))

        let tourney = TournamentResultsResponse(
            tournamentId: 7,
            clubId: 1,
            name: "Main Event",
            status: .finished,
            prizePoolChips: 2000,
            bountyPoolChips: 0,
            totalPayoutsChips: 2000,
            totalBountiesWonChips: 0,
            totalEntries: 2,
            totalRebuys: 0,
            totalAddons: 0,
            payouts: [2000],
            rankings: [
                TournamentRankingItem(
                    userId: 1,
                    displayName: "+1+1",
                    status: .finished,
                    finishRank: 1,
                    payoutChips: 2000,
                    bountiesWonChips: 0,
                    currentBountyChips: 0,
                    knockouts: 1,
                    entryCount: 1,
                    rebuyCount: 0,
                    addonTaken: false,
                    eliminatedBy: [],
                    eliminatedAtMs: nil
                ),
                TournamentRankingItem(
                    userId: 2,
                    displayName: "\r\n-CMD",
                    status: .eliminated,
                    finishRank: 2,
                    payoutChips: 0,
                    bountiesWonChips: 0,
                    currentBountyChips: 0,
                    knockouts: 0,
                    entryCount: 1,
                    rebuyCount: 0,
                    addonTaken: false,
                    eliminatedBy: [1],
                    eliminatedAtMs: nil
                ),
            ],
            startedAtMs: nil,
            endedAtMs: nil,
            isDirector: false,
            clubPoolChips: nil,
            clubPoolEntryBps: nil,
            totalBuyinCollected: nil
        )
        let tourneyCsv = formatTournamentResultsCsv(tourney)
        XCTAssertTrue(tourneyCsv.contains("1,'+1+1,Finished,2000,0,1,1,0,No"))
        XCTAssertTrue(tourneyCsv.contains("2,\"'\r\n-CMD\",Eliminated,0,0,0,1,0,No"))
    }
}
