import Combine
import CryptoKit
import Foundation
import Network
import Sentry
import XCTest
@testable import ClubPokerCore

final class ApiAndWsContractTests: XCTestCase {

    // MARK: - 1. Server URL Normalization

    func testNormalizeAndValidateServerUrlHandlesLocalAndRemoteHosts() throws {
        let api = PokerApiClient()

        XCTAssertEqual(
            "http://127.0.0.1:8443",
            try api.normalizeAndValidateServerUrl("  http://127.0.0.1:8443/  ").get()
        )
        XCTAssertEqual(
            "http://localhost:8443",
            try api.normalizeAndValidateServerUrl("HTTP://LOCALHOST:8443///").get()
        )
        XCTAssertEqual(
            "http://10.0.2.2:8443",
            try api.normalizeAndValidateServerUrl("http://10.0.2.2:8443").get()
        )
        XCTAssertEqual(
            "http://127.0.0.1:8443",
            try api.normalizeAndValidateServerUrl("127.0.0.1:8443").get()
        )
        XCTAssertEqual(
            "http://192.168.1.169:8443",
            try api.normalizeAndValidateServerUrl("http://192.168.1.169:8443/").get()
        )
        XCTAssertEqual(
            "http://shekhars-macbook-air.local:8443",
            try api.normalizeAndValidateServerUrl("http://Shekhars-MacBook-Air.local:8443").get()
        )
        XCTAssertEqual(
            "https://example.com",
            try api.normalizeAndValidateServerUrl("https://example.com/").get()
        )
        XCTAssertEqual(
            "https://example.com",
            try api.normalizeAndValidateServerUrl("http://example.com").get()
        )
        XCTAssertEqual(
            "https://example.com",
            try api.normalizeAndValidateServerUrl("http://example.com:80/").get()
        )
        XCTAssertEqual(
            "https://example.com",
            try api.normalizeAndValidateServerUrl("example.com").get()
        )

        XCTAssertThrowsError(try api.normalizeAndValidateServerUrl("").get())
        XCTAssertThrowsError(try api.normalizeAndValidateServerUrl("   ").get())
        XCTAssertThrowsError(try api.normalizeAndValidateServerUrl("ftp://example.com").get())
        XCTAssertThrowsError(try api.normalizeAndValidateServerUrl("ws://127.0.0.1:8443").get())
        XCTAssertThrowsError(try api.normalizeAndValidateServerUrl("https://").get())
        XCTAssertThrowsError(try api.normalizeAndValidateServerUrl("https://example.com?a=1").get())
        XCTAssertThrowsError(try api.normalizeAndValidateServerUrl("https://user:pass@example.com").get())
        XCTAssertEqual(.failure(.invalidPort), api.normalizeAndValidateServerUrl("http://127.0.0.1:"))
        XCTAssertEqual(.failure(.invalidPort), api.normalizeAndValidateServerUrl("127.0.0.1:"))
    }

    // MARK: - 2. CSV Ledger Parser

    func testParseClubLedgerCsvParsesValidRowsAndHandlesEmptyAndMalformed() {
        let empty = parseClubLedgerCsv("")
        XCTAssertTrue(empty.rows.isEmpty)
        XCTAssertNil(empty.clubId)

        let headerOnly = parseClubLedgerCsv(
            "Record Type,Club ID,Period ID,Period Status,User ID,Sessions Attended,Hands Played,Chips In,Chips Out,Manual Adjustments,Net Delta\n"
        )
        XCTAssertTrue(headerOnly.rows.isEmpty)
        XCTAssertNil(headerOnly.periodId)

        let csv = """
        Record Type,Club ID,Period ID,Period Status,User ID,Sessions Attended,Hands Played,Chips In,Chips Out,Manual Adjustments,Net Delta
        "Club Ledger",42,7,Active,101,3,54,2000,4500,+100,+2600
        Club Ledger,42,7,Active,102,2,40,1500,300,0,-1200
        bad,row,with,few,cols
        Club Ledger,not_num,7,Active,103,1,10,100,100,0,0
        """

        let parsed = parseClubLedgerCsv(csv)
        XCTAssertEqual(42, parsed.clubId)
        XCTAssertEqual(7, parsed.periodId)
        XCTAssertEqual("Active", parsed.periodStatus)
        XCTAssertEqual(2, parsed.rows.count)

        XCTAssertEqual("Club Ledger", parsed.rows[0].recordType)
        XCTAssertEqual(101, parsed.rows[0].userId)
        XCTAssertEqual(3, parsed.rows[0].sessionsAttended)
        XCTAssertEqual(54, parsed.rows[0].handsPlayed)
        XCTAssertEqual(2000, parsed.rows[0].chipsIn)
        XCTAssertEqual(4500, parsed.rows[0].chipsOut)
        XCTAssertEqual(100, parsed.rows[0].manualAdjustments)
        XCTAssertEqual(2600, parsed.rows[0].netDelta)

        XCTAssertEqual(102, parsed.rows[1].userId)
        XCTAssertEqual(-1200, parsed.rows[1].netDelta)
    }

    // MARK: - 3. SessionStore Persistence

    func testSessionStorePersistsClubsRecentTablesAndServerUrl() {
        let suiteName = "clubpoker.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = SessionStore(defaults: defaults)
        let initialSession = UserSession(
            serverUrl: "http://127.0.0.1:8443",
            accessToken: "jwt-1",
            userId: 77,
            displayName: "Alice",
            ageVerified: false
        )
        store.save(initialSession)
        store.markAgeVerified()
        store.saveServerUrl("https://example.com/")

        let loaded = store.load()
        XCTAssertEqual("https://example.com", loaded.serverUrl)
        XCTAssertEqual("jwt-1", loaded.accessToken)
        XCTAssertEqual(77, loaded.userId)
        XCTAssertTrue(loaded.ageVerified)

        let club1 = ClubSummary(clubId: 10, name: "Home Game", ownerId: 77, role: "Owner", nickname: "Alice")
        let club2 = ClubSummary(clubId: 20, name: "Friday Club", ownerId: 88, role: "Member", nickname: "Al")
        store.addSavedClub(club1)
        store.addSavedClub(club2)
        var updatedClub1 = club1
        updatedClub1.name = "Home Game Updated"
        store.addSavedClub(updatedClub1)

        let clubs = store.savedClubs()
        XCTAssertEqual(2, clubs.count)
        XCTAssertEqual(10, clubs[0].clubId)
        XCTAssertEqual("Home Game Updated", clubs[0].name)
        XCTAssertEqual(20, clubs[1].clubId)

        store.addRecentTableId("123", label: "Friday NLH")
        store.addRecentTableId("ABC123", label: "Home PLO4")
        store.addRecentTableId("123", label: "Friday NLH 2")
        store.addRecentTableId("   ", label: "Ignored")

        let recent = store.recentTableIds()
        XCTAssertEqual(
            [
                RecentTableEntry(tableIdOrCode: "123", label: "Friday NLH 2"),
                RecentTableEntry(tableIdOrCode: "ABC123", label: "Home PLO4"),
            ],
            recent
        )

        store.clearAuth()
        XCTAssertFalse(store.load().isSignedIn)
        XCTAssertEqual("https://example.com", store.load().serverUrl)
        XCTAssertTrue(store.savedClubs().isEmpty)
    }

    // MARK: - 4. All REST Endpoints Contract

    func testPokerApiClientCallsAllEndpointsWithExpectedContracts() async throws {
        let recorded = LockedBox<[RecordedMockRequest]>([])
        let pngBytes = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])

        let api = makeMockApiClient { req in
            recorded.withLock { $0.append(req) }

            switch (req.method, req.path) {
            case ("POST", "/v1/auth/dev"):
                return MockHttpResponse(
                    status: 200,
                    contentType: "application/json",
                    body: Data(#"{"access_token":"tok-1","user_id":5,"display_name":"Alice","age_verified_18_plus":true,"is_new_user":true}"#.utf8)
                )
            case ("PUT", "/v1/users/me/avatar"):
                return MockHttpResponse(
                    status: 200,
                    contentType: "application/json",
                    body: Data(#"{"user_id":5,"avatar_id":"shark"}"#.utf8)
                )
            case ("POST", "/v1/clubs"):
                return MockHttpResponse(status: 201, contentType: "application/json", body: Data(#"{"club_id":99,"name":"Sharks"}"#.utf8))
            case ("GET", "/v1/clubs"):
                return MockHttpResponse(
                    status: 200,
                    contentType: "application/json",
                    body: Data(#"{"clubs":[{"club_id":99,"name":"Sharks","owner_id":5,"role":"Owner","nickname":"Alice"}]}"#.utf8)
                )
            case ("POST", "/v1/clubs/99/join"):
                return MockHttpResponse(
                    status: 200,
                    contentType: "application/json",
                    body: Data(#"{"club_id":99,"name":"Sharks","owner_id":5,"role":"Member","nickname":"Bob"}"#.utf8)
                )
            case ("POST", "/v1/tables/club"):
                return MockHttpResponse(status: 201, contentType: "application/json", body: Data(#"{"table_id":501,"club_id":99}"#.utf8))
            case ("POST", "/v1/tables/standalone"):
                return MockHttpResponse(status: 201, contentType: "application/json", body: Data(#"{"table_id":502,"room_code":"XYZ789"}"#.utf8))
            case ("GET", "/v1/tables/active"):
                return MockHttpResponse(
                    status: 200,
                    contentType: "application/json",
                    body: Data(#"{"tables":[{"table_id":501,"room_code":null,"club_id":99,"table_name":"Club PLO","variant":"Plo4","small_blind":25,"big_blind":50,"min_buyin":1000,"max_buyin":5000,"max_seats":6,"seated_players":2}]}"#.utf8)
                )
            case ("GET", "/v1/tables/501"):
                return MockHttpResponse(
                    status: 200,
                    contentType: "application/json",
                    body: Data(#"{"table_id":501,"club_id":99,"owner_id":5,"room_code":null,"table_name":"Club PLO","variant":"Plo4","max_seats":6,"small_blind":25,"big_blind":50,"min_buyin":1000,"max_buyin":5000,"phase":"Playing","hand_id":88,"street":"Flop","pot_total":300,"seated_players":2}"#.utf8)
                )
            case ("GET", "/v1/tables/501/hands"):
                return MockHttpResponse(
                    status: 200,
                    contentType: "application/json",
                    body: Data(#"{"hands":[{"hand_id":88,"timestamp_ms":1700000000000,"total_pot":300,"viewer_net_delta":150,"went_to_showdown":true,"has_rabbit_hunt":false,"bookmarked":true}]}"#.utf8)
                )
            case ("GET", "/v1/hands/88/replay"):
                return MockHttpResponse(
                    status: 200,
                    contentType: "application/json",
                    body: Data(#"{"hand_id":88,"table_id":501,"variant":"Nlh","small_blind":10,"big_blind":20,"total_pot":300,"board_a":[0,1,2,3,4],"board_b":null,"rabbit_hunt_cards":[5],"participants":[{"seat":0,"user_id":5,"display_name":"Alice","starting_stack":1000,"ending_stack":1150,"net_delta":150,"hole_cards":[51,38],"revealed_mask":3},{"seat":1,"user_id":null,"display_name":"Anon","starting_stack":1000,"ending_stack":850,"net_delta":-150,"hole_cards":[null,null],"revealed_mask":0}],"anonymized":false,"text_summary":"Hand #88 summary"}"#.utf8)
                )
            case ("POST", "/v1/hands/88/share"):
                return MockHttpResponse(status: 201, contentType: "application/json", body: Data(#"{"slug":"abc123","path":"/h/abc123"}"#.utf8))
            case ("GET", "/v1/billing/wallet"):
                return MockHttpResponse(
                    status: 200,
                    contentType: "application/json",
                    body: Data(#"{"owner_id":5,"balance_centi_credits":25000,"starter_grant_claimed":true,"active_tables":["501"]}"#.utf8)
                )
            case ("GET", "/v1/billing/runway"):
                return MockHttpResponse(
                    status: 200,
                    contentType: "application/json",
                    body: Data(#"{"owner_id":5,"balance_centi_credits":25000,"total_hourly_burn":500,"remaining_seconds":180000,"remaining_minutes":3000,"warning":"None"}"#.utf8)
                )
            case ("GET", "/clubs/99/ledger.csv"):
                return MockHttpResponse(
                    status: 200,
                    contentType: "text/csv; charset=utf-8",
                    body: Data("Record Type,Club ID,Period ID,Period Status,User ID,Sessions Attended,Hands Played,Chips In,Chips Out,Manual Adjustments,Net Delta\nClub Ledger,99,1,Active,5,1,12,1000,1500,0,+500\n".utf8)
                )
            case ("GET", "/clubs/99/ledger.png"):
                return MockHttpResponse(status: 200, contentType: "image/png", body: pngBytes)
            case ("POST", "/v1/compliance/grievances"):
                return MockHttpResponse(status: 201, contentType: "application/json", body: Data(#"{"ticket_id":777}"#.utf8))
            case ("GET", "/v1/tables/404"):
                return MockHttpResponse(status: 404, contentType: "application/json", body: Data(#"{"error":"not_found","message":"table not found"}"#.utf8))
            default:
                return MockHttpResponse(status: 404, contentType: "application/json", body: Data(#"{"error":"not_found","message":"unhandled"}"#.utf8))
            }
        }
        defer { MockURLProtocol.clearHandler() }

        let base = "http://127.0.0.1:8443"
        let tok = "my-jwt"

        let auth = try await api.devSignIn(baseUrl: base, displayName: "Alice").get()
        XCTAssertEqual("tok-1", auth.accessToken)
        XCTAssertEqual(5, auth.userId)

        let avatar = try await api.updateMyAvatar(baseUrl: base, authJwt: tok, avatarId: "shark").get()
        XCTAssertEqual("shark", avatar)

        let createdClub = try await api.createClub(serverUrl: base, token: tok, clubId: 99, name: "Sharks", ownerNickname: "Alice").get()
        XCTAssertEqual(99, createdClub.clubId)

        let clubs = try await api.listClubs(serverUrl: base, token: tok).get()
        XCTAssertEqual(1, clubs.count)
        XCTAssertEqual("Owner", clubs[0].role)

        let joined = try await api.joinClub(serverUrl: base, token: tok, clubId: 99, nickname: "Bob").get()
        XCTAssertEqual("Member", joined.role)

        let clubTable = try await api.createClubTable(
            serverUrl: base,
            token: tok,
            clubId: 99,
            tableName: "Club PLO",
            variant: .plo4,
            maxSeats: 6,
            smallBlind: 25,
            bigBlind: 50,
            minBuyin: 1000,
            maxBuyin: 5000,
            allowRunItTwice: true,
            allowRabbitHunt: true,
            proTier: true
        ).get()
        XCTAssertEqual(501, clubTable.tableId)
        XCTAssertEqual(99, clubTable.clubId)

        let standalone = try await api.createStandaloneTable(baseUrl: base, authJwt: tok, params: CreateTableParams(tableName: "Friends", timebankInitialMs: 45_000)).get()
        XCTAssertEqual("XYZ789", standalone.roomCode)
        let standaloneJson = try MiniJson.parseObject(recorded.value.last { $0.path == "/v1/tables/standalone" }!.body)
        XCTAssertEqual(45_000, standaloneJson.optInt64("timebank_initial_ms"))
        XCTAssertEqual(10, standaloneJson.optInt64("timebank_replenish_hands"))
        let clubReqJson = try MiniJson.parseObject(recorded.value.last { $0.path == "/v1/tables/club" }!.body)
        XCTAssertEqual(30_000, clubReqJson.optInt64("timebank_initial_ms"))
        XCTAssertEqual(10, clubReqJson.optInt64("timebank_replenish_hands"))

        let active = try await api.listActiveTables(baseUrl: base, authJwt: tok).get()
        XCTAssertEqual(1, active.count)
        XCTAssertEqual(99, active[0].clubId)
        XCTAssertNil(active[0].roomCode)

        let detail = try await api.getTableView(serverUrl: base, token: tok, tableIdOrCode: "501").get()
        XCTAssertEqual(5, detail.ownerId)
        XCTAssertEqual(99, detail.clubId)
        XCTAssertEqual(88, detail.handId)
        XCTAssertEqual(300, detail.potTotal)

        let handsNoCursor = try await api.listTableHands(serverUrl: base, token: tok, tableIdOrCode: "501").get()
        XCTAssertEqual(1, handsNoCursor.count)
        XCTAssertEqual(150, handsNoCursor[0].viewerNetDelta)

        _ = try await api.listTableHands(serverUrl: base, token: tok, tableIdOrCode: "501", cursor: 88).get()
        let cursorReq = recorded.value.last { $0.path == "/v1/tables/501/hands" }
        XCTAssertEqual("cursor=88", cursorReq?.query)

        let replay = try await api.getHandReplay(serverUrl: base, token: tok, handId: 88).get()
        XCTAssertEqual(501, replay.tableId)
        XCTAssertEqual([0, 1, 2, 3, 4], replay.boardA)
        XCTAssertNil(replay.boardB)
        XCTAssertEqual([5], replay.rabbitHuntCards)
        XCTAssertEqual(2, replay.participants.count)
        XCTAssertEqual([51, 38], replay.participants[0].holeCards)
        XCTAssertEqual([nil, nil], replay.participants[1].holeCards)

        let share = try await api.shareHand(serverUrl: base, token: tok, handId: 88, anonymizeNames: true, showSharerHoleCards: false).get()
        XCTAssertEqual("abc123", share.slug)
        XCTAssertEqual("/h/abc123", share.path)

        let wallet = try await api.getWallet(serverUrl: base, token: tok).get()
        XCTAssertEqual(25_000, wallet.balanceCentiCredits)
        XCTAssertTrue(wallet.starterGrantClaimed)
        XCTAssertEqual(["501"], wallet.activeTables)

        let runway = try await api.getRunway(serverUrl: base, token: tok).get()
        XCTAssertEqual(500, runway.totalHourlyBurn)
        XCTAssertEqual("None", runway.warning)

        let csv = try await api.getClubLedgerCsv(serverUrl: base, token: tok, clubId: 99, periodId: nil).get()
        XCTAssertEqual(1, parseClubLedgerCsv(csv).rows.count)
        let csvReqNoPeriod = recorded.value.last { $0.path == "/clubs/99/ledger.csv" }
        XCTAssertNil(csvReqNoPeriod?.query)
        XCTAssertEqual("Bearer my-jwt", csvReqNoPeriod?.authorization)

        _ = try await api.getClubLedgerCsv(serverUrl: base, token: tok, clubId: 99, periodId: 3).get()
        let csvReqWithPeriod = recorded.value.last { $0.path == "/clubs/99/ledger.csv" }
        XCTAssertEqual("period_id=3", csvReqWithPeriod?.query)

        let png = try await api.getClubLedgerPng(serverUrl: base, token: tok, clubId: 99, periodId: nil).get()
        XCTAssertEqual(pngBytes, png)
        let pngReq = recorded.value.last { $0.path == "/clubs/99/ledger.png" }
        XCTAssertNil(pngReq?.query)
        XCTAssertEqual("Bearer my-jwt", pngReq?.authorization)

        let grievance = try await api.submitGrievance(serverUrl: base, token: tok, category: "Gameplay", subject: "Seat bug", description: "Details").get()
        XCTAssertEqual(777, grievance.ticketId)

        let errRes = await api.getTableView(serverUrl: base, token: tok, tableIdOrCode: "404")
        guard case let .failure(err) = errRes else {
            return XCTFail("Expected failure for 404")
        }
        let msg = err.localizedDescription
        XCTAssertTrue(msg.contains("404") && msg.contains("table not found"), "Got: \(msg)")
    }

    // MARK: - 5. Billing Catalog, Redeem, Purchase, Receipts & History Contracts

    func testBalancePlanMatchesDealersFivePlayerTable() {
        let entries: [(Int64, String, Int64)] = [
            (1, "Shehkar", -1422),
            (9, "Gg", 3150),
            (11, "Aquib Khan", -850),
            (12, "Rishav Bhartia", -1228),
            (14, "Manish Ranjan", 350),
        ]
        let plan = computeBalancePlan(entries)
        XCTAssertEqual(4, plan.count)
        XCTAssertEqual(3500, plan.reduce(Int64(0)) { $0 + $1.chips })
        XCTAssertEqual(1, plan[0].fromUserId)
        XCTAssertEqual(9, plan[0].toUserId)
        XCTAssertEqual(1422, plan[0].chips)

        let share = formatBalancePlanShareText(title: "Dealers", transfers: plan)
        XCTAssertTrue(share.contains("Balance Plan — Dealers"))
        XCTAssertTrue(share.contains("Play Chips • No Cash Value"))

        XCTAssertTrue(computeBalancePlan([]).isEmpty)
        XCTAssertTrue(computeBalancePlan([(1, "A", 0), (2, "B", 0)]).isEmpty)
    }

    func testClubBookFlagDefaultsFalseAndDecodesBothStates() throws {
        XCTAssertFalse(RemoteConfig.default.clubBook.enabled)
        let disabled = try JSONDecoder().decode(RemoteConfig.self, from: Data(#"{"schema_version":1,"club_book":{"enabled":false}}"#.utf8))
        XCTAssertFalse(disabled.clubBook.enabled)
        let enabled = try JSONDecoder().decode(RemoteConfig.self, from: Data(#"{"schema_version":1,"club_book":{"enabled":true}}"#.utf8))
        XCTAssertTrue(enabled.clubBook.enabled)
    }

    func testBillingCatalogRedeemPurchaseReceiptsAndHistoryContracts() async throws {
        let recorded = LockedBox<[RecordedMockRequest]>([])

        let api = makeMockApiClient { req in
            recorded.withLock { $0.append(req) }

            switch (req.method, req.path) {
            case ("GET", "/v1/billing/catalog"):
                let json = """
                {
                  "hourly_rate_centi_credits": 100,
                  "tick_cost_centi_credits": 25,
                  "tick_duration_secs": 900,
                  "starter_grant_centi_credits": 400,
                  "preflight_min_centi_credits": 100,
                  "beta_purchase_enabled": true,
                  "packs": [
                    {
                      "sku": "pack_starter_10",
                      "title": "Starter Pack",
                      "subtitle": "10 hosting hours at 1 cr/hr",
                      "centi_credits": 1000,
                      "credits": 10,
                      "estimated_hours": 10,
                      "display_price": "$4.99",
                      "currency": "USD",
                      "badge": null
                    },
                    {
                      "sku": "pack_regular_45",
                      "title": "Regular Pack",
                      "subtitle": "45 hosting hours at 1 cr/hr",
                      "centi_credits": 4500,
                      "credits": 45,
                      "estimated_hours": 45,
                      "display_price": "$14.99",
                      "currency": "USD",
                      "badge": "Popular"
                    }
                  ]
                }
                """
                return MockHttpResponse(status: 200, contentType: "application/json", body: Data(json.utf8))
            case ("POST", "/v1/billing/redeem"):
                let bodyObj = (try? MiniJson.parseObject(req.body)) ?? [:]
                switch bodyObj.optString("code") {
                case "FRIENDS50":
                    return MockHttpResponse(
                        status: 200,
                        contentType: "application/json",
                        body: Data(#"{"owner_id":5,"code":"FRIENDS50","credited_centi_credits":5000,"new_balance_centi_credits":5400}"#.utf8)
                    )
                case "USED":
                    return MockHttpResponse(
                        status: 409,
                        contentType: "application/json",
                        body: Data(#"{"error":"promo_already_redeemed","message":"already redeemed"}"#.utf8)
                    )
                default:
                    return MockHttpResponse(
                        status: 404,
                        contentType: "application/json",
                        body: Data(#"{"error":"promo_not_found","message":"unknown code"}"#.utf8)
                    )
                }
            case ("POST", "/v1/billing/purchase"):
                let bodyObj = (try? MiniJson.parseObject(req.body)) ?? [:]
                let idemp = bodyObj.optString("idempotency_key") ?? ""
                let sku = bodyObj.optString("product_sku") ?? ""
                let already = (idemp == "idem-replay")
                let json = #"{"owner_id":5,"provider":"beta_sandbox","product_sku":"\#(sku)","external_tx_id":"\#(idemp)","credited_centi_credits":\#(already ? 0 : 1000),"new_balance_centi_credits":6400,"already_processed":\#(already)}"#
                return MockHttpResponse(status: 200, contentType: "application/json", body: Data(json.utf8))
            case ("POST", "/v1/billing/receipts"):
                return MockHttpResponse(
                    status: 200,
                    contentType: "application/json",
                    body: Data(#"{"owner_id":5,"provider":"apple_app_store","product_sku":"pack_regular_45","external_tx_id":"APP.3312-4455-6677","credited_centi_credits":4500,"new_balance_centi_credits":10900,"already_processed":false}"#.utf8)
                )
            case ("GET", "/v1/billing/history"):
                if req.query?.contains("before_entry_id=17") == true {
                    return MockHttpResponse(
                        status: 200,
                        contentType: "application/json",
                        body: Data(#"{"owner_id":5,"balance_centi_credits":1400,"entries":[{"entry_id":16,"delta_centi_credits":400,"balance_after_centi_credits":400,"kind":"starter_grant","reason":"Starter credit grant","table_id":null,"created_at_secs":1765460000}],"next_cursor":null,"has_more":false}"#.utf8)
                    )
                } else {
                    return MockHttpResponse(
                        status: 200,
                        contentType: "application/json",
                        body: Data(#"{"owner_id":5,"balance_centi_credits":1400,"entries":[{"entry_id":18,"delta_centi_credits":-25,"balance_after_centi_credits":1375,"kind":"table_tick","reason":"15-min table runtime tick","table_id":"1796931133605","created_at_secs":1765469700},{"entry_id":17,"delta_centi_credits":1000,"balance_after_centi_credits":1400,"kind":"pack_purchase","reason":"Credit pack purchase (pack_starter_10)","table_id":null,"created_at_secs":1765468800}],"next_cursor":17,"has_more":true}"#.utf8)
                    )
                }
            default:
                return MockHttpResponse(status: 404, contentType: "application/json", body: Data(#"{"error":"not_found"}"#.utf8))
            }
        }
        defer { MockURLProtocol.clearHandler() }

        let base = "http://127.0.0.1:8443"
        let tok = "billing-jwt"

        let catalog = try await api.getBillingCatalog(serverUrl: base, token: tok).get()
        XCTAssertEqual(100, catalog.hourlyRateCentiCredits)
        XCTAssertEqual(25, catalog.tickCostCentiCredits)
        XCTAssertEqual(900, catalog.tickDurationSecs)
        XCTAssertEqual(400, catalog.starterGrantCentiCredits)
        XCTAssertEqual(100, catalog.preflightMinCentiCredits)
        XCTAssertTrue(catalog.betaPurchaseEnabled)
        XCTAssertEqual(2, catalog.packs.count)
        XCTAssertEqual("pack_starter_10", catalog.packs[0].sku)
        XCTAssertNil(catalog.packs[0].badge)
        XCTAssertEqual("Popular", catalog.packs[1].badge)
        XCTAssertEqual(45, catalog.packs[1].estimatedHours)
        XCTAssertEqual("Bearer billing-jwt", recorded.value.last { $0.path == "/v1/billing/catalog" }?.authorization)

        // Promo code trimmed & uppercased before POST
        let promo = try await api.redeemPromoCode(serverUrl: base, token: tok, code: "  friends50 ").get()
        XCTAssertEqual("FRIENDS50", promo.code)
        XCTAssertEqual(5000, promo.creditedCentiCredits)
        XCTAssertEqual(5400, promo.newBalanceCentiCredits)
        let promoReq = recorded.value.last { $0.path == "/v1/billing/redeem" }!
        XCTAssertEqual("FRIENDS50", try MiniJson.parseObject(promoReq.body).optString("code"))

        let promoConflict = await api.redeemPromoCode(serverUrl: base, token: tok, code: "used")
        guard case let .failure(promoErr) = promoConflict else {
            return XCTFail("Expected failure on used promo")
        }
        XCTAssertTrue(promoErr.localizedDescription.contains("promo_already_redeemed"))

        // Purchase credit pack & replay idempotency
        let purchase = try await api.purchaseCreditPack(serverUrl: base, token: tok, productSku: "pack_starter_10", idempotencyKey: "idem-123").get()
        XCTAssertEqual("beta_sandbox", purchase.provider)
        XCTAssertEqual("pack_starter_10", purchase.productSku)
        XCTAssertEqual("idem-123", purchase.externalTxId)
        XCTAssertEqual(1000, purchase.creditedCentiCredits)
        XCTAssertFalse(purchase.alreadyProcessed)
        let purchaseReqJson = try MiniJson.parseObject(recorded.value.last { $0.path == "/v1/billing/purchase" }!.body)
        XCTAssertEqual("pack_starter_10", purchaseReqJson.optString("product_sku"))
        XCTAssertEqual("idem-123", purchaseReqJson.optString("idempotency_key"))
        XCTAssertEqual("beta_sandbox", purchaseReqJson.optString("provider"))

        let replayPurchase = try await api.purchaseCreditPack(serverUrl: base, token: tok, productSku: "pack_starter_10", idempotencyKey: "idem-replay").get()
        XCTAssertTrue(replayPurchase.alreadyProcessed)
        XCTAssertEqual(0, replayPurchase.creditedCentiCredits)

        // IAP receipt submission
        let receipt = try await api.submitIapReceipt(
            serverUrl: base,
            token: tok,
            provider: "apple_app_store",
            externalTxId: "APP.3312-4455-6677",
            productSku: "pack_regular_45",
            payloadToken: "opaque-token"
        ).get()
        XCTAssertEqual("apple_app_store", receipt.provider)
        XCTAssertEqual(4500, receipt.creditedCentiCredits)
        let receiptReqJson = try MiniJson.parseObject(recorded.value.last { $0.path == "/v1/billing/receipts" }!.body)
        XCTAssertEqual("apple_app_store", receiptReqJson.optString("provider"))
        XCTAssertEqual("APP.3312-4455-6677", receiptReqJson.optString("external_tx_id"))
        XCTAssertEqual("pack_regular_45", receiptReqJson.optString("product_sku"))
        XCTAssertEqual("opaque-token", receiptReqJson.optString("payload_token"))
        XCTAssertNotNil(receiptReqJson.optInt64("issued_at_secs"))

        // History page 1 with filter + page 2 cursor pagination
        let page1 = try await api.getBillingHistory(serverUrl: base, token: tok, limit: 30, beforeEntryId: nil, kind: "all").get()
        XCTAssertEqual(2, page1.entries.count)
        XCTAssertEqual(-25, page1.entries[0].deltaCentiCredits)
        XCTAssertEqual("1796931133605", page1.entries[0].tableId)
        XCTAssertNil(page1.entries[1].tableId)
        XCTAssertEqual(17, page1.nextCursor)
        XCTAssertTrue(page1.hasMore)
        let h1Query = recorded.value.last { $0.path == "/v1/billing/history" }?.query ?? ""
        XCTAssertTrue(h1Query.contains("limit=30"))
        XCTAssertTrue(h1Query.contains("kind=all"))
        XCTAssertFalse(h1Query.contains("before_entry_id"))

        let page2 = try await api.getBillingHistory(serverUrl: base, token: tok, limit: 15, beforeEntryId: 17, kind: "credits").get()
        XCTAssertEqual(1, page2.entries.count)
        XCTAssertEqual(16, page2.entries[0].entryId)
        XCTAssertEqual("starter_grant", page2.entries[0].kind)
        XCTAssertFalse(page2.hasMore)
        XCTAssertNil(page2.nextCursor)
        let h2Query = recorded.value.last { $0.path == "/v1/billing/history" }?.query ?? ""
        XCTAssertTrue(h2Query.contains("limit=15"))
        XCTAssertTrue(h2Query.contains("before_entry_id=17"))
        XCTAssertTrue(h2Query.contains("kind=credits"))
    }

    // MARK: - 6. WebSocket URL Normalization & Disconnected Guard

    @MainActor
    func testWebSocketClientUrlNormalizationAndDisconnectedAction() {
        XCTAssertEqual(
            "ws://127.0.0.1:8443/ws?table_id=ROOM01",
            PokerWebSocketClient.toWebSocketUrl(baseUrl: "HTTP://127.0.0.1:8443/", tableIdOrCode: "ROOM01")
        )
        XCTAssertEqual(
            "wss://example.com/ws?table_id=42",
            PokerWebSocketClient.toWebSocketUrl(baseUrl: "HTTPS://example.com/", tableIdOrCode: "42")
        )
        XCTAssertEqual(
            "wss://api.acekicker.app/ws?tournament_id=77",
            PokerWebSocketClient.toTournamentWebSocketUrl(baseUrl: "https://api.acekicker.app/", tournamentId: 77)
        )
        let tourneyWsUrl = PokerWebSocketClient.toTournamentWebSocketUrl(
            baseUrl: "https://api.acekicker.app/",
            tournamentId: 77,
            inviteCode: "ab12cd34"
        )
        XCTAssertEqual("wss://api.acekicker.app/ws?tournament_id=77&invite_code=AB12CD34", tourneyWsUrl)
        XCTAssertFalse(tourneyWsUrl.contains("token="))

        let ws = PokerWebSocketClient()
        XCTAssertNil(ws.sendPlayerAction(handId: 1, turnToken: 1, kind: .check))
        XCTAssertFalse(ws.sendAction(handId: 1, turnToken: 1, kind: .check))
        XCTAssertFalse(ws.sendEnvelope(Data([0x08, 0x01])))
    }

    func testSentryScrubberRedactsTokensQueryParamsHeadersAndBreadcrumbs() {
        let fakeJwt = "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiI0MiJ9.sigValue123"
        let rawText = "GET wss://api.acekicker.app/ws?tournament_id=9&token=\(fakeJwt)&invite_code=SECRET99 Authorization: Bearer mySecret.tok_1"
        let scrubbedText = SentryScrubber.scrubText(rawText)
        XCTAssertFalse(scrubbedText.contains(fakeJwt))
        XCTAssertFalse(scrubbedText.contains("SECRET99"))
        XCTAssertFalse(scrubbedText.contains("mySecret.tok_1"))
        XCTAssertTrue(scrubbedText.contains("tournament_id=9"))
        XCTAssertTrue(scrubbedText.contains("token=[REDACTED]"))
        XCTAssertTrue(scrubbedText.contains("invite_code=[REDACTED]"))
        XCTAssertTrue(scrubbedText.contains("Authorization: [REDACTED]"))

        let rawBearer = SentryScrubber.scrubText("using Bearer mySecret.tok_1")
        XCTAssertEqual("using Bearer [REDACTED]", rawBearer)

        let encodedBearer = SentryScrubber.scrubText("hdr=Bearer%20tok123.abc")
        XCTAssertFalse(encodedBearer.contains("tok123.abc"))
        XCTAssertTrue(encodedBearer.contains("Bearer [REDACTED]"))

        let scrubbedUrl = SentryScrubber.scrubUrl(
            "https://api.acekicker.app/callback?table_id=42&access_token=abc123&code=oauth99#id_token=\(fakeJwt)"
        )
        XCTAssertTrue(scrubbedUrl.contains("table_id=42"))
        XCTAssertTrue(scrubbedUrl.contains("access_token=[REDACTED]"))
        XCTAssertTrue(scrubbedUrl.contains("code=[REDACTED]"))
        XCTAssertTrue(scrubbedUrl.contains("id_token=[REDACTED]"))
        XCTAssertFalse(scrubbedUrl.contains("abc123"))
        XCTAssertFalse(scrubbedUrl.contains("oauth99"))
        XCTAssertFalse(scrubbedUrl.contains(fakeJwt))

        // Local diagnostic buffer delegates to SentryScrubber as well
        let localSanitized = DiagnosticBreadcrumbBuffer.sanitize("WS wss://api.acekicker.app/ws?token=\(fakeJwt)")
        XCTAssertFalse(localSanitized.contains(fakeJwt))
        XCTAssertTrue(localSanitized.contains("[REDACTED]"))

        // Breadcrumb scrubbing
        let crumb = Breadcrumb(level: .info, category: "http")
        crumb.message = "Failed GET /ws?token=supersecret"
        crumb.data = [
            "url": "wss://api.acekicker.app/ws?tournament_id=5&token=\(fakeJwt)&invite_code=ABCD1234",
            "authorization": "Bearer secret-header",
            "status_code": 401,
        ]
        let cleanCrumb = SentryScrubber.scrubBreadcrumb(crumb)
        XCTAssertEqual("Failed GET /ws?token=[REDACTED]", cleanCrumb.message)
        XCTAssertEqual(
            "wss://api.acekicker.app/ws?tournament_id=5&token=[REDACTED]&invite_code=[REDACTED]",
            cleanCrumb.data?["url"] as? String
        )
        XCTAssertEqual("[REDACTED]", cleanCrumb.data?["authorization"] as? String)
        XCTAssertEqual(401, cleanCrumb.data?["status_code"] as? Int)

        // Event scrubbing
        let event = Event(level: .error)
        event.message = SentryMessage(formatted: "Auth error with Bearer secret99")
        let req = SentryRequest()
        req.url = "wss://api.acekicker.app/ws?tournament_id=7&token=rawtok"
        req.queryString = "tournament_id=7&token=rawtok"
        req.fragment = "access_token=fragtok"
        req.cookies = "session=cookietok"
        req.headers = ["Authorization": "Bearer hdrtok", "X-Request-Id": "req-123"]
        event.request = req

        let ex = Exception(value: "Rejected \(fakeJwt)", type: "AuthError")
        event.exceptions = [ex]
        event.breadcrumbs = [crumb]
        event.tags = ["token": "tagtok", "route": "/ws?token=tagqtok"]
        event.extra = ["nested": ["client_secret": "extratok", "note": "ok"]]
        event.context = ["http": ["url": "https://api.acekicker.app/v1/x?token=ctxtok", "cookie": "c=1"]]

        let cleanEvent = SentryScrubber.scrubEvent(event)
        XCTAssertEqual("Auth error with Bearer [REDACTED]", cleanEvent.message?.formatted)
        XCTAssertEqual("wss://api.acekicker.app/ws?tournament_id=7&token=[REDACTED]", cleanEvent.request?.url)
        XCTAssertEqual("tournament_id=7&token=[REDACTED]", cleanEvent.request?.queryString)
        XCTAssertEqual("access_token=[REDACTED]", cleanEvent.request?.fragment)
        XCTAssertNil(cleanEvent.request?.cookies)
        XCTAssertEqual("[REDACTED]", cleanEvent.request?.headers?["Authorization"])
        XCTAssertEqual("req-123", cleanEvent.request?.headers?["X-Request-Id"])
        XCTAssertEqual("Rejected [REDACTED]", cleanEvent.exceptions?.first?.value)
        XCTAssertEqual("[REDACTED]", cleanEvent.tags?["token"])
        XCTAssertEqual("/ws?token=[REDACTED]", cleanEvent.tags?["route"])
        XCTAssertEqual("[REDACTED]", (cleanEvent.extra?["nested"] as? [String: Any])?["client_secret"] as? String)
        XCTAssertEqual("ok", (cleanEvent.extra?["nested"] as? [String: Any])?["note"] as? String)
        XCTAssertEqual("https://api.acekicker.app/v1/x?token=[REDACTED]", cleanEvent.context?["http"]?["url"] as? String)
        XCTAssertEqual("[REDACTED]", cleanEvent.context?["http"]?["cookie"] as? String)
    }

    // MARK: - 7. WebSocket Resync & Takeover Handling (NWListener Loopback)

    @MainActor
    func testWebSocketResyncAndTakeoverHandling() async throws {
        let server = try LoopbackWebSocketServer()
        defer { server.close() }
        let baseUrl = try await server.start()

        let client = PokerWebSocketClient()
        defer { client.disconnect() }

        var receivedEnvelopes: [ServerEnvelope] = []
        let cancellable = client.envelopesPublisher.sink { env in
            receivedEnvelopes.append(env)
        }
        defer { cancellable.cancel() }

        client.connect(baseUrl: baseUrl, tableIdOrCode: "77", authJwt: "jwt-abc")

        // Wait until connected & first JoinOrResume received by server
        try await waitUntil(timeoutSeconds: 3.0) {
            client.connectionState == .connected && server.receivedFrames.contains(where: Self.isJoinOrResumeFrame)
        }

        XCTAssertNotNil(client.sendPlayerAction(handId: 1, turnToken: 1, kind: .fold))
        try await waitUntil(timeoutSeconds: 3.0) {
            server.receivedFrames.count >= 2
        }

        // Server sends NeedsSnapshotResync (server_seq=5, SessionNotice.resync_required(expected_seq=1))
        let resyncInner = Data([0x08, 0x01])
        var noticeResync = Data([0x1A, UInt8(resyncInner.count)])
        noticeResync.append(resyncInner)
        var envResync = Data([0x08, 0x05, 0x42, UInt8(noticeResync.count)])
        envResync.append(noticeResync)
        server.sendBinaryFrame(envResync)

        try await waitUntil(timeoutSeconds: 3.0) {
            receivedEnvelopes.contains {
                if case let .notice(.needsSnapshotResync(seq)) = $0.payload { return seq == 1 }
                return false
            }
        }

        // Verify client automatically re-sent JoinOrResume
        try await waitUntil(timeoutSeconds: 3.0) {
            server.receivedFrames.filter(Self.isJoinOrResumeFrame).count >= 2
        }

        // Server sends TakenOverByNewDevice (server_seq=6, SessionNotice.taken_over(message="Taken over"))
        let msgBytes = Data("Taken over".utf8)
        var takeOverInner = Data([0x0A, UInt8(msgBytes.count)])
        takeOverInner.append(msgBytes)
        var noticeTakeOver = Data([0x12, UInt8(takeOverInner.count)])
        noticeTakeOver.append(takeOverInner)
        var envTakeOver = Data([0x08, 0x06, 0x42, UInt8(noticeTakeOver.count)])
        envTakeOver.append(noticeTakeOver)
        server.sendBinaryFrame(envTakeOver)

        try await waitUntil(timeoutSeconds: 3.0) {
            receivedEnvelopes.contains {
                if case let .notice(.takenOverByNewDevice(msg)) = $0.payload { return msg == "Taken over" }
                return false
            } && client.connectionState == .disconnected
        }

        // Confirm no reconnect occurs after takeover
        try await Task.sleep(nanoseconds: 250_000_000)
        XCTAssertEqual(.disconnected, client.connectionState)
    }

    // MARK: - 8. MiniJson & CSV Boundary Edge Cases

    func testMiniJsonAndCsvBoundaryEdgeCasesHandleEscapesUnicodeNullsNegativeAndLargeLongIds() throws {
        let rawText = "Line1\nLine2\t\"Quoted\" \\slash\\ \u{2660}\u{0007}"
        let largeId: Int64 = 9_000_000_000_123
        let json = MiniJson.stringifyObject([
            ("id", .int(largeId)),
            ("max_id", .int(Int64.max)),
            ("neg_delta", .int(-42_500)),
            ("null_field", .null),
            ("text", .string(rawText)),
            ("arr", .array([.null, .int(-1), .int(51)])),
        ])
        let parsed = try MiniJson.parseObject(json)
        XCTAssertEqual(largeId, parsed["id"]?.int64Value)
        XCTAssertEqual(Int64.max, parsed["max_id"]?.int64Value)
        XCTAssertEqual(-42_500, parsed["neg_delta"]?.int64Value)
        XCTAssertEqual(.null, parsed["null_field"])
        XCTAssertEqual(rawText, parsed["text"]?.stringValue)
        XCTAssertEqual([.null, .int(-1), .int(51)], parsed["arr"]?.arrayValue)

        let unicodeJson = try MiniJson.parseObject(#"{"s":"hi\u0020\u2665\\\/\b\f\n\r\t\"end\""}"#)
        XCTAssertEqual("hi ♥\\/\u{0008}\u{000C}\n\r\t\"end\"", unicodeJson["s"]?.stringValue)

        // CSV edge cases: quoted commas, escaped quotes, CRLF, blank rows, negative deltas, > Int32.max IDs
        let csv = [
            "Record Type,Club ID,Period ID,Period Status,User ID,Sessions Attended,Hands Played,Chips In,Chips Out,Manual Adjustments,Net Delta",
            "",
            "\"Club, \"\"VIP\"\" Ledger\",\(largeId),9,Archived,\(largeId),12,250,10000,7500,-500,-3000",
            "   ",
            "Club Ledger,\(largeId),9,Archived,102,1,5,500,1200,+0,+700",
        ].joined(separator: "\r\n") + "\r\n"

        let ledger = parseClubLedgerCsv(csv)
        XCTAssertEqual(largeId, ledger.clubId)
        XCTAssertEqual(9, ledger.periodId)
        XCTAssertEqual("Archived", ledger.periodStatus)
        XCTAssertEqual(2, ledger.rows.count)
        XCTAssertEqual("Club, \"VIP\" Ledger", ledger.rows[0].recordType)
        XCTAssertEqual(largeId, ledger.rows[0].userId)
        XCTAssertEqual(-500, ledger.rows[0].manualAdjustments)
        XCTAssertEqual(-3000, ledger.rows[0].netDelta)
        XCTAssertEqual(700, ledger.rows[1].netDelta)
    }

    func testMiniJsonRejectsInvalidSurrogatePairsAndTrailingDotNumbers() {
        // High surrogate followed by non-low-surrogate must throw cleanly instead of trapping
        XCTAssertThrowsError(try MiniJson.parseObject(#"{"s":"\uD83D\u0041"}"#))
        // High surrogate followed by high surrogate must throw cleanly
        XCTAssertThrowsError(try MiniJson.parseObject(#"{"s":"\uD83D\uD83D"}"#))
        // Lone high surrogate without trailing \uXXXX must throw cleanly
        XCTAssertThrowsError(try MiniJson.parseObject(#"{"s":"\uD83D"}"#))
        // Lone low surrogate must throw cleanly
        XCTAssertThrowsError(try MiniJson.parseObject(#"{"s":"\uDC00"}"#))
        // Valid surrogate pair still parses
        XCTAssertEqual("😀", try MiniJson.parseObject(#"{"s":"\uD83D\uDE00"}"#)["s"]?.stringValue)

        // Trailing-dot and incomplete exponent numbers must be rejected
        XCTAssertThrowsError(try MiniJson.parseObject(#"{"n":1.}"#))
        XCTAssertThrowsError(try MiniJson.parseObject(#"{"n":1e}"#))
        XCTAssertThrowsError(try MiniJson.parseObject(#"{"n":1e+}"#))
        XCTAssertThrowsError(try MiniJson.parseObject(#"{"n":-}"#))
        XCTAssertThrowsError(try MiniJson.parseObject(#"{"n":-.5}"#))
    }

    // MARK: - 9. Google Sign-In & 18+ Age Confirmation Contracts

    func testGoogleSignInAndConfirmAge18PlusContracts() async throws {
        let recorded = LockedBox<[RecordedMockRequest]>([])

        let api = makeMockApiClient { req in
            recorded.withLock { $0.append(req) }

            switch (req.method, req.path) {
            case ("POST", "/v1/auth/google"):
                let parsed = (try? MiniJson.parseObject(req.body)) ?? [:]
                if parsed.optString("id_token") == "bad-token" {
                    return MockHttpResponse(
                        status: 401,
                        contentType: "application/json",
                        body: Data(#"{"error":"unauthorized","message":"invalid google token"}"#.utf8)
                    )
                } else {
                    return MockHttpResponse(
                        status: 200,
                        contentType: "application/json",
                        body: Data(#"{"access_token":"g-jwt-1","user_id":42,"display_name":"Shekhar","age_verified_18_plus":false,"is_new_user":true}"#.utf8)
                    )
                }
            case ("POST", "/v1/auth/age/confirm"):
                if req.authorization == "Bearer g-jwt-1" {
                    return MockHttpResponse(
                        status: 200,
                        contentType: "application/json",
                        body: Data(#"{"user_id":42,"age_verified_18_plus":true}"#.utf8)
                    )
                } else {
                    return MockHttpResponse(
                        status: 401,
                        contentType: "application/json",
                        body: Data(#"{"error":"unauthorized","message":"missing bearer"}"#.utf8)
                    )
                }
            default:
                return MockHttpResponse(status: 404, contentType: "application/json", body: Data(#"{"error":"not_found"}"#.utf8))
            }
        }
        defer { MockURLProtocol.clearHandler() }

        let base = "http://127.0.0.1:8443"
        let auth = try await api.googleSignIn(baseUrl: base, idToken: "oidc-tok-123", displayName: "Shekhar").get()
        XCTAssertEqual("g-jwt-1", auth.accessToken)
        XCTAssertEqual(42, auth.userId)
        XCTAssertEqual("Shekhar", auth.displayName)
        XCTAssertFalse(auth.ageVerified)
        XCTAssertTrue(auth.isNewUser)

        let googleReq = recorded.value.last { $0.path == "/v1/auth/google" }!
        let googleJson = try MiniJson.parseObject(googleReq.body)
        XCTAssertEqual("oidc-tok-123", googleJson.optString("id_token"))
        XCTAssertEqual("Shekhar", googleJson.optString("display_name"))

        let failedGoogle = await api.googleSignIn(baseUrl: base, idToken: "bad-token")
        guard case let .failure(err) = failedGoogle else {
            return XCTFail("Expected failure on bad Google token")
        }
        XCTAssertTrue(err.localizedDescription.contains("invalid google token"))

        try await api.confirmAge18Plus(baseUrl: base, authJwt: auth.accessToken).get()
        let ageReq = recorded.value.last { $0.path == "/v1/auth/age/confirm" }!
        XCTAssertEqual("Bearer g-jwt-1", ageReq.authorization)
        XCTAssertEqual(true, try MiniJson.parseObject(ageReq.body).optBool("confirmed_18_plus"))
    }

    // MARK: - 10. Server-Scoped SessionStore Isolation

    func testSessionStoreIsolatesCachesPerServerAndPersistsNumericTableId() {
        let suiteName = "clubpoker.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = SessionStore(defaults: defaults)
        let localUrl = "http://127.0.0.1:8443"
        let remoteUrl = "https://example.com"

        store.save(
            UserSession(
                serverUrl: localUrl,
                accessToken: "local-jwt",
                userId: 10,
                displayName: "LocalUser",
                ageVerified: true
            )
        )
        store.addSavedClub(ClubSummary(clubId: 101, name: "Local Sharks", ownerId: 10, role: "Owner"))
        store.addRecentRoomCode("LOC123")
        store.addRecentTableId("UCTWSR", label: "Local Table", tableId: 1_796_931_133_605)
        // Updating label without passing tableId must preserve previously stored numeric tableId
        store.addRecentTableId("UCTWSR", label: "Local Table Renamed")

        XCTAssertEqual(1, store.savedClubs().count)
        XCTAssertEqual(["LOC123"], store.recentRoomCodes())
        XCTAssertEqual(
            [RecentTableEntry(tableIdOrCode: "UCTWSR", label: "Local Table Renamed", tableId: 1_796_931_133_605)],
            store.recentTableIds()
        )

        // Switch server: local caches must NOT leak into remote server
        store.clearAuth()
        store.saveServerUrl(remoteUrl)
        XCTAssertTrue(store.savedClubs().isEmpty)
        XCTAssertTrue(store.recentRoomCodes().isEmpty)
        XCTAssertTrue(store.recentTableIds().isEmpty)

        store.save(
            UserSession(
                serverUrl: remoteUrl,
                accessToken: "remote-jwt",
                userId: 20,
                displayName: "RemoteUser",
                ageVerified: true
            )
        )
        store.addSavedClub(ClubSummary(clubId: 202, name: "Remote Aces", ownerId: 20, role: "Member"))
        store.addRecentRoomCode("REM999")
        store.addRecentTableId("REM999", label: "Remote Table", tableId: 9_998_887_776_661)

        XCTAssertEqual(["Remote Aces"], store.savedClubs().map(\.name))
        XCTAssertEqual(["REM999"], store.recentRoomCodes())
        XCTAssertEqual([9_998_887_776_661], store.recentTableIds().map(\.tableId))

        // Reload SessionStore from same UserDefaults: user 20 on Local must NOT see user 10's recent codes/tables
        let reloaded = SessionStore(defaults: defaults)
        reloaded.saveServerUrl(localUrl)
        XCTAssertTrue(reloaded.recentRoomCodes().isEmpty)
        XCTAssertTrue(reloaded.recentTableIds().isEmpty)
        // Remote caches remain scoped to remote server + user 20
        XCTAssertEqual(["REM999"], reloaded.recentRoomCodes(serverUrl: remoteUrl))
        XCTAssertEqual(["Remote Aces"], reloaded.savedClubs(serverUrl: remoteUrl).map(\.name))

        // Signing back in as user 10 on Local restores user 10's own recent codes/tables
        reloaded.save(
            UserSession(
                serverUrl: localUrl,
                accessToken: "local-jwt-2",
                userId: 10,
                displayName: "LocalUser",
                ageVerified: true
            )
        )
        XCTAssertEqual(["LOC123"], reloaded.recentRoomCodes())
        XCTAssertEqual(
            [RecentTableEntry(tableIdOrCode: "UCTWSR", label: "Local Table Renamed", tableId: 1_796_931_133_605)],
            reloaded.recentTableIds()
        )
    }

    func testSessionStoreActiveTablePersistenceIsolationTtlAndClear() {
        let suiteName = "clubpoker.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = SessionStore(defaults: defaults, tokenStorage: InMemoryTokenStorage())
        let localUrl = "http://127.0.0.1:8443"
        let remoteUrl = "https://example.com"
        let baseNowMs: Int64 = 1_797_200_000_000

        // Signed-out user (userId == 0) must not persist or load an active table
        store.saveActiveTable(ActiveTableSession(tableIdOrCode: "ANON1", savedAtMs: baseNowMs))
        XCTAssertNil(store.loadActiveTable(nowMs: baseNowMs))

        store.save(
            UserSession(
                serverUrl: localUrl,
                accessToken: "jwt-u10",
                userId: 10,
                displayName: "UserTen",
                ageVerified: true
            )
        )
        let saved = ActiveTableSession(
            tableIdOrCode: "ROOM10",
            roomCode: "ROOM10",
            tableName: "NLH 10/20",
            numericTableId: 5001,
            savedAtMs: baseNowMs
        )
        store.saveActiveTable(saved)

        // Fresh SessionStore instance reads persisted active table for same server + user
        let reloaded = SessionStore(defaults: defaults, tokenStorage: InMemoryTokenStorage())
        reloaded.save(
            UserSession(
                serverUrl: localUrl,
                accessToken: "jwt-u10",
                userId: 10,
                displayName: "UserTen",
                ageVerified: true
            )
        )
        XCTAssertEqual(saved, reloaded.loadActiveTable(nowMs: baseNowMs + 60_000))

        // Different server URL is isolated
        XCTAssertNil(reloaded.loadActiveTable(serverUrl: remoteUrl, nowMs: baseNowMs + 60_000))

        // Different user on same server is isolated
        reloaded.save(
            UserSession(
                serverUrl: localUrl,
                accessToken: "jwt-u20",
                userId: 20,
                displayName: "UserTwenty",
                ageVerified: true
            )
        )
        XCTAssertNil(reloaded.loadActiveTable(nowMs: baseNowMs + 60_000))

        // Switch back to user 10 -> still valid just before 24h TTL
        reloaded.save(
            UserSession(
                serverUrl: localUrl,
                accessToken: "jwt-u10",
                userId: 10,
                displayName: "UserTen",
                ageVerified: true
            )
        )
        XCTAssertEqual(
            saved,
            reloaded.loadActiveTable(nowMs: baseNowMs + SessionStore.activeTableTtlMs)
        )

        // Expired past 24h TTL returns nil and removes stored value
        XCTAssertNil(
            reloaded.loadActiveTable(nowMs: baseNowMs + SessionStore.activeTableTtlMs + 1)
        )
        XCTAssertNil(reloaded.loadActiveTable(nowMs: baseNowMs))

        // clearActiveTable removes entry
        reloaded.saveActiveTable(saved)
        XCTAssertEqual(saved, reloaded.loadActiveTable(nowMs: baseNowMs))
        reloaded.clearActiveTable()
        XCTAssertNil(reloaded.loadActiveTable(nowMs: baseNowMs))

        // clearAuth also clears persisted active table for the signed-out user
        reloaded.saveActiveTable(saved)
        reloaded.clearAuth()
        reloaded.save(
            UserSession(
                serverUrl: localUrl,
                accessToken: "jwt-u10",
                userId: 10,
                displayName: "UserTen",
                ageVerified: true
            )
        )
        XCTAssertNil(reloaded.loadActiveTable(nowMs: baseNowMs))
    }

    // MARK: - 11. ROE, Timebank Max Chips & Buy-in/Reload Approval Contracts

    func testRoeTimebankChipsAndBuyinApprovalContracts() async throws {
        let recorded = LockedBox<[RecordedMockRequest]>([])

        let api = makeMockApiClient { req in
            recorded.withLock { $0.append(req) }

            switch (req.method, req.path) {
            case ("POST", "/v1/tables/standalone"):
                return MockHttpResponse(
                    status: 200,
                    contentType: "application/json",
                    body: Data(#"{"table_id":701,"room_code":"ROE701"}"#.utf8)
                )
            case ("POST", "/v1/tables/club"):
                return MockHttpResponse(
                    status: 200,
                    contentType: "application/json",
                    body: Data(#"{"table_id":702,"club_id":99}"#.utf8)
                )
            case ("POST", "/v1/tables/ROE701/seat"):
                return MockHttpResponse(
                    status: 200,
                    contentType: "application/json",
                    body: Data(#"{"table_id":701,"seat":2,"stack":0,"pending_approval":true,"request_id":9001}"#.utf8)
                )
            case ("POST", "/v1/tables/ROE701/topup"):
                return MockHttpResponse(
                    status: 200,
                    contentType: "application/json",
                    body: Data(#"{"table_id":701,"amount":500,"pending":false,"stack":1000,"pending_topup":0,"pending_approval":true,"request_id":9002}"#.utf8)
                )
            case ("GET", "/v1/tables/ROE701/buyin-requests"):
                return MockHttpResponse(
                    status: 200,
                    contentType: "application/json",
                    body: Data(#"{"requests":[{"request_id":9001,"kind":"buy_in","user_id":11,"display_name":"Bob","seat":2,"amount":1000,"created_at_ms":1700000000000},{"request_id":9002,"kind":"reload","user_id":12,"display_name":"Carol","seat":4,"amount":500,"created_at_ms":1700000001000}]}"#.utf8)
                )
            case ("POST", "/v1/tables/ROE701/buyin-requests/9001/decision"):
                return MockHttpResponse(
                    status: 200,
                    contentType: "application/json",
                    body: Data(#"{"request_id":9001,"approved":true,"kind":"buy_in","user_id":11,"amount":1000}"#.utf8)
                )
            case ("GET", "/v1/hands/shared/abc123/replay"):
                return MockHttpResponse(
                    status: 200,
                    contentType: "application/json",
                    body: Data(#"{"hand_id":88,"table_id":501,"variant":"Nlh","small_blind":10,"big_blind":20,"dealer_seat":0,"total_pot":300,"board_a":[0,1,2,3,4],"board_b":null,"rabbit_hunt_cards":[],"participants":[],"timeline":[],"anonymized":true,"text_summary":"Shared replay"}"#.utf8)
                )
            default:
                return MockHttpResponse(status: 404, contentType: "application/json", body: Data(#"{"error":"not_found"}"#.utf8))
            }
        }
        defer { MockURLProtocol.clearHandler() }

        let base = "http://127.0.0.1:8443"
        let tok = "jwt-roe"

        let created = try await api.createStandaloneTable(
            baseUrl: base,
            authJwt: tok,
            params: CreateTableParams(
                tableName: "ROE 10/20 • 8:00 PM",
                variant: .roe,
                timebankInitialMs: 30_000,
                timebankMaxChips: 5,
                requireBuyinApproval: true
            )
        ).get()
        XCTAssertEqual("ROE701", created.roomCode)
        let standaloneJson = try MiniJson.parseObject(recorded.value.last { $0.path == "/v1/tables/standalone" }!.body)
        XCTAssertEqual("ROE", standaloneJson.optString("variant"))
        XCTAssertEqual(true, standaloneJson.optBool("require_buyin_approval"))
        XCTAssertEqual(30_000, standaloneJson.optInt64("timebank_initial_ms"))
        XCTAssertEqual(5, standaloneJson.optInt64("timebank_max_chips"))

        _ = try await api.createClubTable(
            serverUrl: base,
            token: tok,
            clubId: 99,
            tableName: "ROE Club",
            variant: TableLaunchVariant.roe.rawValue,
            timebankInitialMs: 0,
            timebankMaxChips: 5,
            requireBuyinApproval: true
        ).get()
        let clubJson = try MiniJson.parseObject(recorded.value.last { $0.path == "/v1/tables/club" }!.body)
        XCTAssertEqual("ROE", clubJson.optString("variant"))
        XCTAssertEqual(true, clubJson.optBool("require_buyin_approval"))
        XCTAssertEqual(0, clubJson.optInt64("timebank_initial_ms"))
        XCTAssertEqual(0, clubJson.optInt64("timebank_max_chips"))

        let seatRes = try await api.seatPlayer(
            baseUrl: base,
            authJwt: tok,
            tableIdOrCode: "ROE701",
            seat: 2,
            buyin: 1000,
            displayName: "Bob"
        ).get()
        XCTAssertTrue(seatRes.pendingApproval)
        XCTAssertEqual(9001, seatRes.requestId)

        let topUpRes = try await api.topUpAtTable(
            baseUrl: base,
            authJwt: tok,
            tableIdOrCode: "ROE701",
            amount: 500
        ).get()
        XCTAssertTrue(topUpRes.pendingApproval)
        XCTAssertEqual(9002, topUpRes.requestId)

        let reqs = try await api.listBuyinRequests(
            baseUrl: base,
            authJwt: tok,
            tableIdOrCode: "ROE701"
        ).get()
        XCTAssertEqual(2, reqs.count)
        XCTAssertEqual("buy_in", reqs[0].kind)
        XCTAssertEqual("Bob", reqs[0].displayName)
        XCTAssertEqual("reload", reqs[1].kind)

        let decision = try await api.decideBuyinRequest(
            baseUrl: base,
            authJwt: tok,
            tableIdOrCode: "ROE701",
            requestId: 9001,
            approve: true
        ).get()
        XCTAssertTrue(decision.approved)
        XCTAssertEqual(9001, decision.requestId)
        let decBody = try MiniJson.parseObject(recorded.value.last { $0.path == "/v1/tables/ROE701/buyin-requests/9001/decision" }!.body)
        XCTAssertEqual(true, decBody.optBool("approve"))

        let sharedReplay = try await api.getSharedHandReplay(serverUrl: base, slug: "abc123").get()
        XCTAssertEqual(88, sharedReplay.handId)
        XCTAssertEqual(501, sharedReplay.tableId)
        XCTAssertTrue(sharedReplay.anonymized)
        XCTAssertEqual("Shared replay", sharedReplay.textSummary)
    }

    func testParsesClubAndTableNamesForHumanReadableDisplay() async throws {
        let api = makeMockApiClient { req in
            switch (req.method, req.path) {
            case ("GET", "/v1/tables/active"):
                return MockHttpResponse(
                    status: 200,
                    contentType: "application/json",
                    body: Data(#"{"tables":[{"table_id":701,"room_code":"ACT701","club_id":99,"club_name":"Sunday Sharks","table_name":"NLH 10/20 • 9:00 PM","variant":"Nlh","small_blind":10,"big_blind":20,"min_buyin":400,"max_buyin":2000,"max_seats":6,"seated_players":2,"can_terminate":true,"terminating":false}]}"#.utf8)
                )
            case ("GET", "/v1/tables/terminated"):
                return MockHttpResponse(
                    status: 200,
                    contentType: "application/json",
                    body: Data(#"{"tables":[{"table_id":702,"table_name":"PLO4 20/40 • 8:00 PM","club_id":99,"club_name":"Sunday Sharks","room_code":"TRM702","variant":"Plo4","small_blind":20,"big_blind":40,"max_seats":6,"created_at_ms":1700000000000,"terminated_at_ms":1700003600000}]}"#.utf8)
                )
            case ("GET", "/v1/tables/701/ledger"):
                return MockHttpResponse(
                    status: 200,
                    contentType: "application/json",
                    body: Data(#"{"table_id":701,"table_name":"NLH 10/20 • 9:00 PM","club_id":99,"club_name":"Sunday Sharks","room_code":"ACT701","status":"Running","variant":"Nlh","small_blind":10,"big_blind":20,"created_at_ms":1700000000000,"terminated_at_ms":null,"total_buy_in":1000,"total_chips_out":1000,"net_check":0,"rows":[]}"#.utf8)
                )
            case ("GET", "/v1/billing/history"):
                return MockHttpResponse(
                    status: 200,
                    contentType: "application/json",
                    body: Data(#"{"owner_id":1,"balance_centi_credits":500,"entries":[{"entry_id":9,"delta_centi_credits":-20,"balance_after_centi_credits":500,"kind":"table_tick","reason":"Table hosting charge","table_id":"701","table_name":"NLH 10/20 • 9:00 PM","created_at_secs":1700000100}],"next_cursor":null,"has_more":false}"#.utf8)
                )
            default:
                return MockHttpResponse(status: 404, contentType: "application/json", body: Data(#"{"error":"not_found"}"#.utf8))
            }
        }
        defer { MockURLProtocol.clearHandler() }

        let base = "http://127.0.0.1:8443"
        let tok = "jwt-names"

        let active = try await api.listActiveTables(baseUrl: base, authJwt: tok).get()
        XCTAssertEqual(1, active.count)
        XCTAssertEqual("Sunday Sharks", active[0].clubName)

        let terminated = try await api.listTerminatedTables(baseUrl: base, authJwt: tok).get()
        XCTAssertEqual(1, terminated.count)
        XCTAssertEqual("Sunday Sharks", terminated[0].clubName)

        let ledger = try await api.getTableLedger(serverUrl: base, token: tok, tableIdOrCode: "701").get()
        XCTAssertEqual("Sunday Sharks", ledger.clubName)

        let history = try await api.getBillingHistory(serverUrl: base, token: tok).get()
        XCTAssertEqual(1, history.entries.count)
        XCTAssertEqual("NLH 10/20 • 9:00 PM", history.entries[0].tableName)

        XCTAssertEqual("Poker Table", sanitizeDisplayTableName("Table #701"))
        XCTAssertEqual("Poker Table", sanitizeDisplayTableName("1797075569"))
        XCTAssertEqual("Sunday Game", sanitizeDisplayTableName(" Sunday Game "))
    }

    func testTournamentListLobbyAndResultsContractsEnforceClubPoolPrivacy() async throws {
        let requests = LockedBox<[RecordedMockRequest]>([])
        let directorMode = LockedBox(false)
        let api = makeMockApiClient { req in
            requests.withLock { $0.append(req) }
            let isDir = directorMode.value
            switch (req.method, req.path) {
            case ("GET", "/v1/clubs/7/tournaments"):
                return MockHttpResponse(
                    status: 200,
                    contentType: "application/json",
                    body: Data(#"{"tournaments":[{"id":11,"club_id":7,"creator_user_id":100,"name":"Friday PKO","status":"running","variant":"Nlh","table_size":9,"min_players":4,"max_players":27,"buyin_chips":1000,"starting_stack":10000,"start_mode":"Scheduled","entry_mode":"Reentry","bounty_mode":"Progressive","bounty_chips":400,"blind_speed":"Turbo","current_level":3,"small_blind":100,"big_blind":200,"ante":200,"big_blind_ante":true,"level_remaining_ms":245000,"late_reg_closed":false,"prize_pool_chips":15000,"bounty_pool_chips":10000,"players_remaining":14,"total_entries":25,"active_tables":2,"created_at_ms":1699990000000}],"upcoming":[],"live":[{"id":11,"club_id":7,"creator_user_id":100,"name":"Friday PKO","status":"running","variant":"Nlh","table_size":9,"min_players":4,"max_players":27,"buyin_chips":1000,"starting_stack":10000,"start_mode":"Scheduled","entry_mode":"Reentry","bounty_mode":"Progressive","bounty_chips":400,"blind_speed":"Turbo","current_level":3,"small_blind":100,"big_blind":200,"ante":200,"big_blind_ante":true,"level_remaining_ms":245000,"late_reg_closed":false,"prize_pool_chips":15000,"bounty_pool_chips":10000,"players_remaining":14,"total_entries":25,"active_tables":2,"created_at_ms":1699990000000,"club_pool_chips":1250,"club_pool_entry_bps":500}],"completed":[]}"#.utf8)
                )
            case ("GET", "/v1/clubs/7/tournaments/5"):
                return MockHttpResponse(
                    status: 200,
                    contentType: "application/json",
                    body: Data(#"{"id":5,"club_id":7,"creator_user_id":9,"name":"Quick SNG","status":"registering","config":{"variant":"Plo4","table_size":6,"min_players":2,"max_players":6,"starting_stack":5000,"buyin_chips":500,"start_mode":"Sng","entry_mode":"Freezeout","bounty_mode":"None","blind_speed":"Regular","payout_scheme":"Top2","allow_guest_link":true},"blind_levels":[],"current_level_idx":0,"level_remaining_ms":600000,"current_blinds":{"level":1,"small_blind":25,"big_blind":50,"ante":0,"big_blind_ante":false,"is_break":false},"next_blinds":null,"late_reg_closed":false,"prize_pool_chips":0,"bounty_pool_chips":0,"total_entries":0,"total_rebuys":0,"total_addons":0,"players_remaining":0,"avg_stack":0,"payouts":[],"standings":[],"tables":[],"events":[],"my_entry":null,"is_director":false,"invite_code":"ABCD2345","invite_url":"https://acekicker.app/tourney/ABCD2345","created_at_ms":1,"updated_at_ms":1}"#.utf8)
                )
            case ("GET", "/v1/clubs/7/tournaments/42/results"):
                let extra = isDir ? #","club_pool_chips":1400,"club_pool_entry_bps":500,"total_buyin_collected":28000"# : ""
                return MockHttpResponse(
                    status: 200,
                    contentType: "application/json",
                    body: Data((#"{"tournament_id":42,"club_id":7,"name":"Sunday Main Event","status":"finished","prize_pool_chips":21000,"bounty_pool_chips":5600,"total_payouts_chips":21000,"total_bounties_won_chips":5600,"total_entries":28,"total_rebuys":0,"total_addons":0,"payouts":[10500,6300,4200],"rankings":[],"is_director":"# + (isDir ? "true" : "false") + extra + "}").utf8)
                )
            default:
                return MockHttpResponse(status: 404, contentType: "application/json", body: Data(#"{"error":"not_found"}"#.utf8))
            }
        }
        defer { MockURLProtocol.clearHandler() }

        let base = "http://127.0.0.1:8443"
        let tok = "jwt-tourney"

        let list = try await api.listClubTournaments(serverUrl: base, token: tok, clubId: 7).get()
        XCTAssertEqual(list.tournaments.count, 1)
        XCTAssertNil(list.tournaments[0].clubPoolChips)
        XCTAssertNil(list.tournaments[0].clubPoolEntryBps)
        XCTAssertEqual(list.live[0].status, .running)
        XCTAssertEqual(list.live[0].clubPoolChips, 1250)
        XCTAssertEqual(list.live[0].clubPoolEntryBps, 500)

        let lobby = try await api.getTournamentLobby(serverUrl: base, token: tok, clubId: 7, tournamentId: 5).get()
        XCTAssertEqual(lobby.config.startMode, .sng)
        XCTAssertEqual(lobby.config.entryMode, .freezeout)
        XCTAssertEqual(lobby.config.bountyMode, .none)
        XCTAssertNil(lobby.clubPoolChips)
        XCTAssertNil(lobby.config.clubPoolEntryBps)
        XCTAssertEqual(lobby.inviteUrl, "https://acekicker.app/tourney/ABCD2345")

        let memberRes = try await api.getTournamentResults(serverUrl: base, token: tok, clubId: 7, tournamentId: 42).get()
        XCTAssertFalse(memberRes.isDirector)
        XCTAssertNil(memberRes.clubPoolChips)

        directorMode.withLock { $0 = true }
        let dirRes = try await api.getTournamentResults(serverUrl: base, token: tok, clubId: 7, tournamentId: 42).get()
        XCTAssertTrue(dirRes.isDirector)
        XCTAssertEqual(dirRes.clubPoolChips, 1400)
        XCTAssertEqual(dirRes.totalBuyinCollected, 28000)
        XCTAssertEqual(requests.value.count, 4)
    }

    // MARK: - 12. Layer 2 Cross-Repo JSON & Manifest Wire Goldens

    private static func contractsRootDir() throws -> URL {
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // ClubPokerTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // poker-ios
        let localDir = repoRoot.appendingPathComponent("contracts/v1", isDirectory: true)
        if FileManager.default.fileExists(atPath: localDir.path) {
            return localDir
        }
        let siblingDir = repoRoot
            .deletingLastPathComponent() // workspace
            .appendingPathComponent("poker-backend/contracts/v1", isDirectory: true)
        if FileManager.default.fileExists(atPath: siblingDir.path) {
            return siblingDir
        }
        XCTFail("Contracts directory not found at \(localDir.path) or \(siblingDir.path)")
        throw CocoaError(.fileNoSuchFile)
    }

    private func loadContractFile(_ relPath: String) throws -> Data {
        let url = try Self.contractsRootDir().appendingPathComponent(relPath)
        return try Data(contentsOf: url)
    }

    func testContractManifestChecksumsMatchAll18Goldens() throws {
        let manifestData = try loadContractFile("manifest.json")
        let manifestObj = try MiniJson.parseObject(String(decoding: manifestData, as: UTF8.self))
        XCTAssertEqual(1, manifestObj.optInt("schema_version"))
        XCTAssertEqual(1_766_500_000, manifestObj.optInt64("generated_at_secs"))

        let files = manifestObj.optObjList("files")
        XCTAssertEqual(18, files.count, "Expected 18 contract golden files in manifest.json")

        for entry in files {
            let relPath = try entry.reqString("path")
            let expectedBytes = try entry.reqInt64("bytes")
            let expectedSha = try entry.reqString("sha256")
            let data = try loadContractFile(relPath)
            XCTAssertEqual(Int(expectedBytes), data.count, "Byte size mismatch for \(relPath)")
            let actualSha = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            XCTAssertEqual(expectedSha, actualSha, "SHA-256 mismatch for \(relPath)")
        }
    }

    func testRemoteConfigDefaultGoldenDecodesCleanly() throws {
        let data = try loadContractFile("json/remote_config_default.json")
        let cfg = try JSONDecoder().decode(RemoteConfig.self, from: data)

        XCTAssertEqual(1, cfg.schemaVersion)
        XCTAssertEqual(1, cfg.configVersion)
        XCTAssertEqual(60, cfg.ttlSecs)
        XCTAssertFalse(cfg.maintenance.enabled)
        XCTAssertTrue(cfg.maintenance.allowActiveTables)
        XCTAssertEqual(1, cfg.ios.minSupportedBuild)
        XCTAssertEqual(50, cfg.ios.recommendedBuild)
        XCTAssertEqual("1.0", cfg.ios.latestVersion)
        XCTAssertEqual("1.0", cfg.ios.minSupportedVersion)
        XCTAssertEqual("https://apps.apple.com/app/id6846965652", cfg.ios.storeUrl)
        XCTAssertEqual("https://acekicker.app", cfg.urls.shareWebBaseUrl)
        XCTAssertEqual("https://acekicker.app/privacy", cfg.urls.privacyUrl)
        XCTAssertEqual("https://acekicker.app/terms", cfg.urls.termsUrl)
        XCTAssertEqual("support@acekicker.app", cfg.urls.supportEmail)
        XCTAssertFalse(cfg.auth.devLoginEnabled)
        XCTAssertFalse(cfg.auth.googleEnabled)
        XCTAssertFalse(cfg.auth.appleEnabled)
        XCTAssertFalse(cfg.auth.facebookEnabled)
        XCTAssertFalse(cfg.auth.phoneEnabled)
        XCTAssertEqual("https://www.facebook.com/v21.0/dialog/oauth", cfg.auth.facebookOauthDialogUrl)
        XCTAssertTrue(cfg.billing.iapEnabled.ios)
        XCTAssertFalse(cfg.billing.betaPurchaseEnabled)
        XCTAssertFalse(cfg.billing.promoRedemptionEnabled.ios)
        XCTAssertEqual(["pack_starter_10", "pack_regular_45", "pack_club_125"], cfg.billing.packSkus)
        XCTAssertEqual(100, cfg.billing.rates.hourlyRateCentiCredits)
        XCTAssertEqual(25, cfg.billing.rates.tickCostCentiCredits)
        XCTAssertEqual(900, cfg.billing.rates.tickDurationSecs)
        XCTAssertEqual(400, cfg.billing.rates.starterGrantCentiCredits)
        XCTAssertEqual(100, cfg.billing.rates.preflightMinCentiCredits)
        XCTAssertEqual(30, cfg.billing.historyPageSize)
        XCTAssertTrue(cfg.quickSeat.enabled)
        XCTAssertEqual(["NLH", "PLO4", "PLO5", "ROE"], cfg.quickSeat.variants)
        XCTAssertEqual("NLH", cfg.quickSeat.defaultVariant)
        XCTAssertEqual([9], cfg.quickSeat.allowedSeatCounts)
        XCTAssertEqual(10, cfg.quickSeat.smallBlind)
        XCTAssertEqual(20, cfg.quickSeat.bigBlind)
        XCTAssertEqual(2000, cfg.quickSeat.reloadAmount)
        XCTAssertEqual(4000, cfg.quickSeat.lookupMinMs)
        XCTAssertEqual(6800, cfg.quickSeat.lookupMaxMs)
        XCTAssertFalse(cfg.tables.clubPoolEnabled)
        XCTAssertEqual(1000, cfg.tables.clubPoolMaxBps)
        XCTAssertFalse(cfg.tournaments.enabled)
        XCTAssertEqual(90, cfg.tournaments.maxPlayers)
        XCTAssertEqual(10, cfg.tournaments.maxTablesPerTournament)
        XCTAssertFalse(cfg.stats.enabled)
        XCTAssertTrue(cfg.stats.opponentHudEnabled)
        XCTAssertEqual(30, cfg.stats.minHandsForArchetype)
        XCTAssertEqual(100, cfg.stats.minHandsForReliable)
        XCTAssertEqual(7, cfg.stats.proTrialDays)
        XCTAssertEqual(200, cfg.stats.creditPass24hCostCenti)
        XCTAssertEqual(500, cfg.stats.creditPass7dCostCenti)
        XCTAssertEqual(1500, cfg.stats.creditPass30dCostCenti)
        XCTAssertEqual(50, cfg.limits.handHistoryPageSize)
        XCTAssertEqual(40, cfg.limits.notificationsPageSize)
        XCTAssertEqual(150, cfg.limits.clubTablesPageSize)
        XCTAssertEqual(120, cfg.limits.chatMaxLength)
        XCTAssertEqual(5, cfg.limits.grievanceCategories.count)
        XCTAssertEqual(5000, cfg.limits.ws.heartbeatIntervalMs)
        XCTAssertEqual(20000, cfg.limits.ws.staleTimeoutMs)
        XCTAssertEqual(12000, cfg.limits.ws.foregroundStaleMs)
        XCTAssertEqual(8000, cfg.limits.ws.reconnectMaxBackoffMs)
    }

    func testStatsMeFreeAndProGoldensVerifyRedactionAndFullMetrics() throws {
        let free = try PokerApiClient.parseMyStatsResponse(try loadContractFile("json/stats_me_free.json"))
        XCTAssertEqual(101, free.userId)
        XCTAssertEqual("club", free.scopeKind)
        XCTAssertEqual(7, free.clubId)
        XCTAssertEqual("all", free.variant)
        XCTAssertEqual("all", free.format)
        XCTAssertFalse(free.isPro)
        XCTAssertTrue(free.proLocked)
        XCTAssertEqual(40, free.handsDealt)
        XCTAssertEqual("reliable", free.sampleConfidence)
        XCTAssertEqual("calling_station", free.archetype.key)
        XCTAssertEqual("Calling Station", free.archetype.label)
        XCTAssertEqual(72.5, free.basics.vpip, accuracy: 0.01)
        XCTAssertEqual(42.5, free.basics.pfr, accuracy: 0.01)
        XCTAssertEqual(85.0, free.basics.bbPer100, accuracy: 0.01)
        XCTAssertEqual(0.8, free.basics.af ?? -1, accuracy: 0.01)
        XCTAssertNil(free.advanced)
        XCTAssertNil(free.byPosition)
        XCTAssertNil(free.byStack)
        XCTAssertNil(free.sizing)
        XCTAssertNil(free.profitSplit)
        XCTAssertNil(free.leaks)
        XCTAssertNil(free.showdowns)
        XCTAssertTrue(free.complianceNotice.contains("No Cash Value"))

        let pro = try PokerApiClient.parseMyStatsResponse(try loadContractFile("json/stats_me_pro.json"))
        XCTAssertEqual(101, pro.userId)
        XCTAssertTrue(pro.isPro)
        XCTAssertFalse(pro.proLocked)
        XCTAssertEqual(40, pro.handsDealt)
        XCTAssertEqual(free.basics, pro.basics)
        XCTAssertNotNil(pro.advanced)
        XCTAssertEqual(57.1, pro.advanced?.atsPct ?? -1, accuracy: 0.01)
        XCTAssertEqual(25.0, pro.advanced?.cbetFlopPct ?? -1, accuracy: 0.01)
        XCTAssertNil(pro.advanced?.foldCbetFlopPct)
        XCTAssertNil(pro.advanced?.ritAcceptPct)
        XCTAssertEqual(20.0, pro.advanced?.threebetPct ?? -1, accuracy: 0.01)
        XCTAssertEqual(4, pro.byPosition?.count)
        XCTAssertEqual(["co", "btn", "sb", "bb"], pro.byPosition?.map(\.position))
        XCTAssertNil(pro.byPosition?.last?.atsPct)
        XCTAssertEqual(2, pro.byStack?.count)
        XCTAssertEqual(["b60_100", "gt100"], pro.byStack?.map(\.stackBucket))
        XCTAssertEqual(15, pro.sizing?.smallCnt)
        XCTAssertEqual(2, pro.sizing?.medCnt)
        XCTAssertEqual(88.2, pro.sizing?.smallPct ?? -1, accuracy: 0.01)
        XCTAssertEqual(3400, pro.profitSplit?.totalBbWonX100)
        XCTAssertEqual(-3200, pro.profitSplit?.showdownBbWonX100)
        XCTAssertEqual(6600, pro.profitSplit?.nonShowdownBbWonX100)
        XCTAssertEqual(2, pro.leaks?.count)
        XCTAssertEqual("Passive preflop entry gap", pro.leaks?.first?.title)
        XCTAssertEqual(7, pro.showdowns?.count)
        XCTAssertEqual(38_659_000_631_329, pro.showdowns?.first?.handId)
        XCTAssertEqual(["2d", "Ah"], pro.showdowns?.first?.holeCards)
        XCTAssertEqual(["Kd", "As", "4h", "3s", "9d"], pro.showdowns?.first?.boardCards)
        XCTAssertEqual("One Pair", pro.showdowns?.first?.handCategory)
    }

    func testTournamentLobbyMemberAndDirectorGoldensEnforcePrivacyIsolation() async throws {
        let memberData = try loadContractFile("json/tournament_lobby_member.json")
        let directorData = try loadContractFile("json/tournament_lobby_director.json")

        let api = makeMockApiClient { req in
            switch (req.method, req.path) {
            case ("GET", "/v1/clubs/7/tournaments/1"):
                let body = (req.authorization == "Bearer director-jwt") ? directorData : memberData
                return MockHttpResponse(status: 200, contentType: "application/json", body: body)
            default:
                return MockHttpResponse(status: 404, contentType: "application/json", body: Data(#"{"error":"not_found"}"#.utf8))
            }
        }
        defer { MockURLProtocol.clearHandler() }

        let member = try await api.getTournamentLobby(
            serverUrl: "http://127.0.0.1:8443",
            token: "member-jwt",
            clubId: 7,
            tournamentId: 1
        ).get()
        XCTAssertEqual(1, member.id)
        XCTAssertEqual(7, member.clubId)
        XCTAssertEqual("Friday Night PKO Championship", member.name)
        XCTAssertEqual(.registering, member.status)
        XCTAssertFalse(member.isDirector)
        XCTAssertNil(member.clubPoolChips, "Member lobby must omit club_pool_chips")
        XCTAssertNil(member.config.clubPoolEntryBps, "Member lobby must omit club_pool_entry_bps")
        XCTAssertNil(member.totalBuyinCollected, "Member lobby must omit total_buyin_collected")
        XCTAssertEqual(1, member.standings.count)
        XCTAssertEqual("Alice", member.standings[0].displayName)
        XCTAssertEqual(.registered, member.standings[0].status)
        XCTAssertEqual(2, member.events.count)
        XCTAssertFalse(member.events.contains { $0.kind == "ENTRY_PENDING" })
        XCTAssertEqual(23, member.blindLevels.count)
        XCTAssertEqual(750, member.prizePoolChips)
        XCTAssertEqual(200, member.bountyPoolChips)
        XCTAssertEqual("ACEKICK1", member.inviteCode)
        XCTAssertTrue(member.allowGuestLink)

        let director = try await api.getTournamentLobby(
            serverUrl: "http://127.0.0.1:8443",
            token: "director-jwt",
            clubId: 7,
            tournamentId: 1
        ).get()
        XCTAssertTrue(director.isDirector)
        XCTAssertEqual(50, director.clubPoolChips)
        XCTAssertEqual(500, director.config.clubPoolEntryBps)
        XCTAssertEqual(1000, director.totalBuyinCollected)
        XCTAssertEqual(2, director.standings.count)
        XCTAssertEqual("Bob", director.standings[1].displayName)
        XCTAssertEqual(.pending, director.standings[1].status)
        XCTAssertEqual(3, director.events.count)
        XCTAssertEqual("ENTRY_PENDING", director.events[0].kind)
        XCTAssertTrue(director.config.requireApproval)
        XCTAssertEqual(.reentry, director.config.entryMode)
        XCTAssertEqual(.progressive, director.config.bountyMode)
    }

    func testNotificationsInboxGoldenParsesActionRequiredResolvedAndEphemeralFyi() throws {
        let resp = try PokerApiClient.parseNotificationsResponse(try loadContractFile("json/notifications_inbox.json"))
        XCTAssertEqual(2, resp.unreadCount)
        XCTAssertEqual(1, resp.actionRequiredCount)
        XCTAssertEqual(3, resp.notifications.count)

        let fyi = resp.notifications[0]
        XCTAssertEqual(3, fyi.notificationId)
        XCTAssertEqual("CLUB_TABLE_STARTED", fyi.kind)
        XCTAssertEqual(7, fyi.clubId)
        XCTAssertEqual(9001, fyi.tableId)
        XCTAssertFalse(fyi.isRead)
        XCTAssertFalse(fyi.actionRequired)
        XCTAssertNil(fyi.resolvedAtSecs)
        XCTAssertNil(fyi.resolutionLabel)
        XCTAssertFalse(fyi.isActionablePending)

        let resolved = resp.notifications[1]
        XCTAssertEqual(2, resolved.notificationId)
        XCTAssertEqual("TABLE_BUYIN_REQUEST", resolved.kind)
        XCTAssertTrue(resolved.isRead)
        XCTAssertTrue(resolved.actionRequired)
        XCTAssertEqual(1_766_499_880, resolved.resolvedAtSecs)
        XCTAssertEqual("Approved", resolved.resolutionLabel)
        XCTAssertEqual(101, resolved.applicantUserId)
        XCTAssertFalse(resolved.isActionablePending)

        let pending = resp.notifications[2]
        XCTAssertEqual(1, pending.notificationId)
        XCTAssertEqual("CLUB_JOIN_REQUEST", pending.kind)
        XCTAssertFalse(pending.isRead)
        XCTAssertTrue(pending.actionRequired)
        XCTAssertNil(pending.resolvedAtSecs)
        XCTAssertNil(pending.resolutionLabel)
        XCTAssertEqual(203, pending.applicantUserId)
        XCTAssertTrue(pending.isActionablePending)
    }

    func testTournamentWsEventsGoldenParsesAll7Variants() throws {
        let raw = try String(decoding: loadContractFile("json/tournament_ws_events.json"), as: UTF8.self)
        let arr = try MiniJson.parseArray(raw)
        XCTAssertEqual(7, arr.count)

        let envelopes = try arr.map { item -> TournamentWsEnvelope in
            guard let obj = item.objectValue else {
                throw MiniJsonError.expectedObject
            }
            let pairs = obj.map { ($0.key, $0.value) }
            let text = MiniJson.stringifyObject(pairs)
            guard let parsed = TournamentWsEnvelope.parse(jsonText: text) else {
                throw MiniJsonError.missingField("TournamentWsEnvelope")
            }
            return parsed
        }

        XCTAssertEqual([1, 2, 3, 4, 5, 6, 7], envelopes.map(\.serverSeq))
        XCTAssertTrue(envelopes.allSatisfy { $0.tournamentId == 42 })

        guard case let .hudUpdate(hud) = envelopes[0].event else {
            return XCTFail("Expected hudUpdate at index 0")
        }
        XCTAssertEqual(.running, hud.status)
        XCTAssertEqual(3, hud.currentLevel)
        XCTAssertEqual(2, hud.currentLevelIdx)
        XCTAssertEqual(100, hud.smallBlind)
        XCTAssertEqual(200, hud.bigBlind)
        XCTAssertEqual(200, hud.ante)
        XCTAssertTrue(hud.bigBlindAnte)
        XCTAssertEqual(150, hud.nextSmallBlind)
        XCTAssertEqual(300, hud.nextBigBlind)
        XCTAssertEqual(300, hud.nextAnte)
        XCTAssertEqual(true, hud.nextBigBlindAnte)
        XCTAssertEqual(420_000, hud.levelRemainingMs)
        XCTAssertEqual(14, hud.playersRemaining)
        XCTAssertEqual(18, hud.totalEntries)
        XCTAssertEqual(2, hud.activeTables)
        XCTAssertEqual(12_857, hud.avgStack)
        XCTAssertEqual(13_500, hud.prizePoolChips)
        XCTAssertEqual(3, hud.paidPlaces)
        XCTAssertEqual(2, hud.pendingEntries)

        guard case let .tableMoved(moved) = envelopes[1].event else {
            return XCTFail("Expected tableMoved at index 1")
        }
        XCTAssertEqual(104, moved.userId)
        XCTAssertEqual(9102, moved.fromTableId)
        XCTAssertEqual(5, moved.fromSeat)
        XCTAssertEqual(9101, moved.toTableId)
        XCTAssertEqual(1, moved.toTableNumber)
        XCTAssertEqual(7, moved.toSeat)
        XCTAssertEqual(9450, moved.stackChips)
        XCTAssertFalse(moved.isFinalTable)
        XCTAssertEqual("balance", moved.reason)

        guard case let .breakStarted(bs) = envelopes[2].event else {
            return XCTFail("Expected breakStarted at index 2")
        }
        XCTAssertEqual(300, bs.durationSecs)
        XCTAssertEqual(300_000, bs.remainingMs)
        XCTAssertFalse(bs.manual)
        XCTAssertEqual("5-minute break.", bs.message)

        guard case let .breakEnded(be) = envelopes[3].event else {
            return XCTFail("Expected breakEnded at index 3")
        }
        XCTAssertEqual(4, be.currentLevel)
        XCTAssertEqual(150, be.smallBlind)
        XCTAssertEqual(300, be.bigBlind)
        XCTAssertEqual(300, be.ante)
        XCTAssertTrue(be.bigBlindAnte)

        guard case let .announcement(ann) = envelopes[4].event else {
            return XCTFail("Expected announcement at index 4")
        }
        XCTAssertEqual(1, ann.actorUserId)
        XCTAssertEqual("Final table starts in 2 minutes.", ann.message)

        guard case let .eliminated(elim) = envelopes[5].event else {
            return XCTFail("Expected eliminated at index 5")
        }
        XCTAssertEqual(109, elim.userId)
        XCTAssertEqual("Dave", elim.displayName)
        XCTAssertEqual(9101, elim.tableId)
        XCTAssertEqual(3, elim.seat)
        XCTAssertEqual(4, elim.finishRank)
        XCTAssertEqual([101], elim.eliminatedBy)
        XCTAssertEqual(100, elim.bountyLockedChips)
        XCTAssertEqual(100, elim.bountyHeadAddedChips)
        XCTAssertEqual(3, elim.playersRemaining)
        XCTAssertFalse(elim.canReenter)

        guard case let .finished(fin) = envelopes[6].event else {
            return XCTFail("Expected finished at index 6")
        }
        XCTAssertEqual(101, fin.winnerUserId)
        XCTAssertEqual("Alice", fin.winnerDisplayName)
        XCTAssertEqual(6_750, fin.winnerPayoutChips)
        XCTAssertEqual(1_100, fin.winnerBountiesWonChips)
        XCTAssertEqual(13_500, fin.prizePoolChips)
        XCTAssertEqual(18, fin.totalEntries)
    }

    // MARK: - 13. Mixed-Version (N-1 / N / N+1) JSON Compatibility

    func testMixedVersionJsonCompatForRemoteConfig() throws {
        // N-1: older server omits newly added sections and optional fields (including auth.providers.phone).
        let nMinus1 = Data(#"{"schema_version":1,"config_version":3,"maintenance":{"enabled":true},"auth":{"dev_login_enabled":false,"providers":{"apple":{"enabled":true}}}}"#.utf8)
        let oldCfg = try JSONDecoder().decode(RemoteConfig.self, from: nMinus1)
        XCTAssertEqual(1, oldCfg.schemaVersion)
        XCTAssertEqual(3, oldCfg.configVersion)
        XCTAssertTrue(oldCfg.maintenance.enabled)
        XCTAssertTrue(oldCfg.auth.appleEnabled)
        XCTAssertTrue(oldCfg.auth.phoneEnabled, "N-1 RemoteAuthConfig must default phoneEnabled to true when phone is omitted")
        XCTAssertEqual(RemoteConfig.default.tournaments.enabled, oldCfg.tournaments.enabled)
        XCTAssertEqual(RemoteConfig.default.stats.enabled, oldCfg.stats.enabled)
        XCTAssertEqual(RemoteConfig.default.quickSeat.enabled, oldCfg.quickSeat.enabled)
        XCTAssertEqual(RemoteConfig.default.limits, oldCfg.limits)

        // N server explicit kill-switch: auth.providers.phone.enabled = false must be obeyed.
        let killSwitch = Data(#"{"schema_version":1,"config_version":4,"auth":{"providers":{"phone":{"enabled":false}}}}"#.utf8)
        let killCfg = try JSONDecoder().decode(RemoteConfig.self, from: killSwitch)
        XCTAssertFalse(killCfg.auth.phoneEnabled)

        // N+1: newer server includes unknown top-level and nested fields.
        let nPlus1 = Data(
            #"""
            {
              "schema_version": 2,
              "config_version": 99,
              "ttl_secs": 120,
              "future_experiment": {"rollout_pct": 50, "variant": "felt_v3"},
              "maintenance": {"enabled": false, "allow_active_tables": true, "eta_secs": 300},
              "tournaments": {"enabled": true, "max_players": 180, "bounty_v2_enabled": true},
              "stats": {"enabled": true, "opponent_hud_enabled": false, "ai_coach_enabled": true},
              "quick_seat": {"enabled": true, "future_mode": "turbo"}
            }
            """#.utf8
        )
        let futureCfg = try JSONDecoder().decode(RemoteConfig.self, from: nPlus1)
        XCTAssertEqual(2, futureCfg.schemaVersion)
        XCTAssertEqual(99, futureCfg.configVersion)
        XCTAssertEqual(120, futureCfg.ttlSecs)
        XCTAssertFalse(futureCfg.maintenance.enabled)
        XCTAssertTrue(futureCfg.tournaments.enabled)
        XCTAssertEqual(180, futureCfg.tournaments.maxPlayers)
        XCTAssertTrue(futureCfg.stats.enabled)
        XCTAssertFalse(futureCfg.stats.opponentHudEnabled)
        XCTAssertTrue(futureCfg.quickSeat.enabled)
    }

    func testMixedVersionJsonCompatForMyStatsResponse() throws {
        // N-1: minimal payload missing optional nested objects and arrays.
        let nMinus1 = Data(#"{"user_id":42,"hands_dealt":12,"basics":{"vpip":33.3,"pfr":16.7,"bb_per_100":5.5}}"#.utf8)
        let oldStats = try PokerApiClient.parseMyStatsResponse(nMinus1)
        XCTAssertEqual(42, oldStats.userId)
        XCTAssertEqual("global_self", oldStats.scopeKind)
        XCTAssertNil(oldStats.clubId)
        XCTAssertFalse(oldStats.isPro)
        XCTAssertTrue(oldStats.proLocked)
        XCTAssertEqual(12, oldStats.handsDealt)
        XCTAssertEqual(33.3, oldStats.basics.vpip, accuracy: 0.01)
        XCTAssertEqual(16.7, oldStats.basics.pfr, accuracy: 0.01)
        XCTAssertEqual(5.5, oldStats.basics.bbPer100, accuracy: 0.01)
        XCTAssertNil(oldStats.advanced)
        XCTAssertNil(oldStats.byPosition)
        XCTAssertNil(oldStats.byStack)
        XCTAssertNil(oldStats.sizing)
        XCTAssertNil(oldStats.profitSplit)
        XCTAssertNil(oldStats.leaks)
        XCTAssertNil(oldStats.showdowns)
        XCTAssertTrue(oldStats.complianceNotice.contains("No Cash Value"))

        // N+1: extra unknown top-level and nested fields are ignored cleanly.
        let nPlus1 = Data(
            #"""
            {
              "user_id": 42,
              "scope_kind": "club",
              "club_id": 7,
              "is_pro": true,
              "pro_locked": false,
              "hands_dealt": 120,
              "sample_confidence": "reliable",
              "future_metric_v2": {"score": 9.4, "trend": "up"},
              "basics": {"vpip": 24.5, "pfr": 19.0, "bb_per_100": 11.2, "extra_stat": 4.2},
              "archetype": {"key": "tag", "label": "Tight Aggressive", "summary": "Solid", "future_badge": "gold"},
              "compliance_notice": "Play Chips only — No Cash Value."
            }
            """#.utf8
        )
        let futureStats = try PokerApiClient.parseMyStatsResponse(nPlus1)
        XCTAssertEqual(42, futureStats.userId)
        XCTAssertEqual(7, futureStats.clubId)
        XCTAssertTrue(futureStats.isPro)
        XCTAssertFalse(futureStats.proLocked)
        XCTAssertEqual(120, futureStats.handsDealt)
        XCTAssertEqual("tag", futureStats.archetype.key)
        XCTAssertEqual(24.5, futureStats.basics.vpip, accuracy: 0.01)
        XCTAssertEqual("Play Chips only — No Cash Value.", futureStats.complianceNotice)
    }

    func testMixedVersionJsonCompatForTournamentLobbyAndActiveTableView() async throws {
        // N-1 TournamentLobbyResponse omits optional fields (config, standings, tables, events, club_pool_chips, next_blinds, invite_code).
        let lobbyNMinus1 = Data(#"{"id":10,"club_id":7,"name":"Legacy SNG","status":"REGISTERING","config":{"variant":"Nlh"}}"#.utf8)
        // N+1 TournamentLobbyResponse adds unknown top-level and nested fields.
        let lobbyNPlus1 = Data(
            #"""
            {
              "id": 11,
              "club_id": 7,
              "name": "Future PKO",
              "status": "RUNNING",
              "is_director": false,
              "prize_pool_chips": 2500,
              "future_satellite_info": {"target_event_id": 99},
              "config": {
                "variant": "Plo4",
                "table_size": 6,
                "future_icm_flag": true
              },
              "current_blinds": {
                "level": 2,
                "small_blind": 50,
                "big_blind": 100,
                "ante": 10,
                "big_blind_ante": false,
                "future_timer_color": "amber"
              },
              "standings": [
                {
                  "user_id": 5,
                  "display_name": "Alice",
                  "status": "SEATED",
                  "stack_chips": 12000,
                  "future_chip_delta_1h": 2000
                }
              ]
            }
            """#.utf8
        )
        // N-1 omits optional fields; N+1 adds unknown fields.
        let activeTablesPayload = Data(
            #"""
            {
              "tables": [
                {"table_id": 1001},
                {
                  "table_id": 1002,
                  "room_code": "FUT123",
                  "table_name": "Future PLO4",
                  "variant": "Plo4",
                  "small_blind": 25,
                  "big_blind": 50,
                  "min_buyin": 1000,
                  "max_buyin": 5000,
                  "max_seats": 6,
                  "seated_players": 4,
                  "club_id": 7,
                  "club_name": "Sharks",
                  "is_hero_seated": true,
                  "is_hero_turn": true,
                  "tournament_id": 11,
                  "tournament_name": "Future PKO",
                  "future_table_theme": "emerald_v2",
                  "future_nested": {"x": 1}
                }
              ],
              "future_cursor": "abc"
            }
            """#.utf8
        )

        let recordedHeaders = LockedBox<[[String: String]]>([])
        let api = makeMockApiClient { req in
            recordedHeaders.withLock { $0.append(req.headers) }
            switch (req.method, req.path) {
            case ("GET", "/v1/clubs/7/tournaments/10"):
                return MockHttpResponse(status: 200, contentType: "application/json", body: lobbyNMinus1)
            case ("GET", "/v1/clubs/7/tournaments/11"):
                return MockHttpResponse(status: 200, contentType: "application/json", body: lobbyNPlus1)
            case ("GET", "/v1/tables/active"):
                return MockHttpResponse(status: 200, contentType: "application/json", body: activeTablesPayload)
            default:
                return MockHttpResponse(status: 404, contentType: "application/json", body: Data(#"{"error":"not_found"}"#.utf8))
            }
        }
        defer { MockURLProtocol.clearHandler() }

        let oldLobby = try await api.getTournamentLobby(
            serverUrl: "http://127.0.0.1:8443",
            token: "tok",
            clubId: 7,
            tournamentId: 10
        ).get()
        XCTAssertEqual(10, oldLobby.id)
        XCTAssertEqual(7, oldLobby.clubId)
        XCTAssertEqual("Legacy SNG", oldLobby.name)
        XCTAssertEqual(.registering, oldLobby.status)
        XCTAssertFalse(oldLobby.isDirector)
        XCTAssertNil(oldLobby.clubPoolChips)
        XCTAssertNil(oldLobby.nextBlinds)
        XCTAssertTrue(oldLobby.standings.isEmpty)
        XCTAssertTrue(oldLobby.events.isEmpty)

        let futureLobby = try await api.getTournamentLobby(
            serverUrl: "http://127.0.0.1:8443",
            token: "tok",
            clubId: 7,
            tournamentId: 11
        ).get()
        XCTAssertEqual(11, futureLobby.id)
        XCTAssertEqual(.running, futureLobby.status)
        XCTAssertEqual("Plo4", futureLobby.config.variant)
        XCTAssertEqual(6, futureLobby.config.tableSize)
        XCTAssertEqual(2, futureLobby.currentBlinds.level)
        XCTAssertEqual(100, futureLobby.currentBlinds.bigBlind)
        XCTAssertEqual(1, futureLobby.standings.count)
        XCTAssertEqual(12_000, futureLobby.standings[0].stackChips)

        let tables = try await api.listActiveTables(baseUrl: "http://127.0.0.1:8443", authJwt: "tok").get()
        XCTAssertEqual(2, tables.count)
        // N-1 defaults
        XCTAssertEqual(1001, tables[0].tableId)
        XCTAssertNil(tables[0].roomCode)
        XCTAssertEqual("Table", tables[0].tableName)
        XCTAssertEqual("Nlh", tables[0].variant)
        XCTAssertEqual(6, tables[0].maxSeats)
        XCTAssertFalse(tables[0].isHeroSeated)
        XCTAssertNil(tables[0].tournamentId)
        // N+1 populated + unknown fields ignored
        XCTAssertEqual(1002, tables[1].tableId)
        XCTAssertEqual("FUT123", tables[1].roomCode)
        XCTAssertEqual("Future PLO4", tables[1].tableName)
        XCTAssertTrue(tables[1].isHeroSeated)
        XCTAssertTrue(tables[1].isHeroTurn)
        XCTAssertEqual(11, tables[1].tournamentId)
        XCTAssertEqual("Future PKO", tables[1].tournamentName)

        // Verify client platform/version/build headers on HTTP requests
        XCTAssertEqual(3, recordedHeaders.value.count)
        for hdrs in recordedHeaders.value {
            let lower = Dictionary(uniqueKeysWithValues: hdrs.map { ($0.key.lowercased(), $0.value) })
            XCTAssertEqual("ios", lower["x-platform"])
            XCTAssertEqual("ios", lower["x-app-platform"])
            XCTAssertNotNil(lower["x-app-version"])
            XCTAssertFalse((lower["x-app-version"] ?? "").isEmpty)
            XCTAssertNotNil(lower["x-app-build"])
            XCTAssertFalse((lower["x-app-build"] ?? "").isEmpty)
        }
    }

    func testPlo5ApiModelsStoryCardAndStatsFilterContracts() {
        XCTAssertEqual(.plo5, TableLaunchVariant.fromWire("plo5"))
        XCTAssertEqual("PLO5", TableLaunchVariant.plo5.rawValue)
        XCTAssertEqual("5-Card Omaha (PLO5)", TableLaunchVariant.plo5.displayName)
        XCTAssertEqual("Plo5", TournamentConfig(variant: "Plo5").variantWireValue)
        XCTAssertEqual("Plo5", TournamentConfig(variant: "plo5").variantWireValue)
        XCTAssertTrue(statsVariantFilterOptions.contains { $0.id == "Plo5" && $0.label == "PLO5" })

        // Story card evaluates PLO5 using exact 2-of-5 + 3-of-5 rule (4 spades in hand + 2 spades on board is NOT a flush)
        let replay = HandReplayView(
            handId: 901,
            tableId: 7,
            variant: "PLO5",
            smallBlind: 25,
            bigBlind: 50,
            totalPot: 1200,
            winnerNames: ["Alice"],
            winningHand: "",
            boardA: [39 + 8, 39 + 7, 13 + 0, 26 + 1, 0 + 2], // Ts, 9s, 2d, 3h, 4c
            boardB: nil,
            rabbitHuntCards: [],
            participants: [
                ReplayParticipant(
                    seat: 0,
                    userId: 1,
                    displayName: "Alice",
                    avatarId: nil,
                    startingStack: 2000,
                    endingStack: 2600,
                    netDelta: 600,
                    holeCards: [39 + 12, 39 + 11, 39 + 10, 39 + 9, 12], // As Ks Qs Js Ac
                    revealedMask: 31
                ),
            ],
            anonymized: false,
            textSummary: ""
        )
        let story = HandStoryCardData.from(replay: replay, heroUserId: 1)
        XCTAssertEqual(5, story.featuredHoleCards.count)
        XCTAssertFalse(story.handRankLabel.localizedCaseInsensitiveContains("Flush"))
        XCTAssertTrue(story.handRankLabel.localizedCaseInsensitiveContains("Pocket Aces"))
    }

    // MARK: - Helpers

    private func makeMockApiClient(handler: @escaping @Sendable (RecordedMockRequest) -> MockHttpResponse) -> PokerApiClient {
        MockURLProtocol.setHandler(handler)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        return PokerApiClient(session: URLSession(configuration: config))
    }

    @MainActor
    private func waitUntil(timeoutSeconds: TimeInterval, condition: @escaping @MainActor () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while !condition() {
            if Date() >= deadline {
                XCTFail("Timed out waiting for condition")
                throw CancellationError()
            }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
    }

    private static func isJoinOrResumeFrame(_ data: Data) -> Bool {
        guard let decoded = try? ProtoCodec.decodeClientEnvelope(data) else { return false }
        if case .join = decoded.payload { return true }
        return false
    }
}

private final class LockedBox<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: T

    init(_ initial: T) {
        self.storage = initial
    }

    var value: T {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    func withLock<R>(_ body: (inout T) -> R) -> R {
        lock.lock()
        defer { lock.unlock() }
        return body(&storage)
    }
}

// MARK: - URLProtocol Mock

private struct RecordedMockRequest: Sendable {
    let method: String
    let path: String
    let query: String?
    let authorization: String?
    let body: String
    let headers: [String: String]
}

private struct MockHttpResponse: Sendable {
    let status: Int
    let contentType: String
    let body: Data
}

private final class MockURLProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    private static var handler: (@Sendable (RecordedMockRequest) -> MockHttpResponse)?

    static func setHandler(_ block: @escaping @Sendable (RecordedMockRequest) -> MockHttpResponse) {
        lock.lock()
        handler = block
        lock.unlock()
    }

    static func clearHandler() {
        lock.lock()
        handler = nil
        lock.unlock()
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lock.lock()
        let activeHandler = Self.handler
        Self.lock.unlock()

        guard let activeHandler, let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }

        let bodyData = readRequestBody(from: request)
        let recorded = RecordedMockRequest(
            method: request.httpMethod ?? "GET",
            path: url.path,
            query: url.query,
            authorization: request.value(forHTTPHeaderField: "Authorization"),
            body: String(data: bodyData, encoding: .utf8) ?? "",
            headers: request.allHTTPHeaderFields ?? [:]
        )

        let resp = activeHandler(recorded)
        let httpResp = HTTPURLResponse(
            url: url,
            statusCode: resp.status,
            httpVersion: "HTTP/1.1",
            headerFields: [
                "Content-Type": resp.contentType,
                "Content-Length": String(resp.body.count),
            ]
        )!

        client?.urlProtocol(self, didReceive: httpResp, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: resp.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private func readRequestBody(from request: URLRequest) -> Data {
        if let body = request.httpBody {
            return body
        }
        guard let stream = request.httpBodyStream else {
            return Data()
        }
        stream.open()
        defer { stream.close() }
        var data = Data()
        let bufferSize = 4096
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
        defer { buffer.deallocate() }
        while stream.hasBytesAvailable {
            let readCount = stream.read(buffer, maxLength: bufferSize)
            if readCount <= 0 { break }
            data.append(buffer, count: readCount)
        }
        return data
    }
}

// MARK: - NWListener Loopback WebSocket Server

private final class LoopbackWebSocketServer: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "clubpoker.test.ws.loopback")
    private let lock = NSLock()
    private var activeConnection: NWConnection?
    private var _receivedFrames: [Data] = []

    var receivedFrames: [Data] {
        lock.lock()
        defer { lock.unlock() }
        return _receivedFrames
    }

    init() throws {
        let params = NWParameters.tcp
        let wsOptions = NWProtocolWebSocket.Options()
        wsOptions.autoReplyPing = true
        params.defaultProtocolStack.applicationProtocols.insert(wsOptions, at: 0)
        self.listener = try NWListener(using: params, on: .any)
    }

    func start() async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            let resumed = LockedBox(false)
            listener.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    if let port = self.listener.port?.rawValue {
                        let shouldResume = resumed.withLock { val -> Bool in
                            guard !val else { return false }
                            val = true
                            return true
                        }
                        if shouldResume {
                            continuation.resume(returning: "http://127.0.0.1:\(port)")
                        }
                    }
                case let .failed(error):
                    let shouldResume = resumed.withLock { val -> Bool in
                        guard !val else { return false }
                        val = true
                        return true
                    }
                    if shouldResume {
                        continuation.resume(throwing: error)
                    }
                default:
                    break
                }
            }
            listener.newConnectionHandler = { [weak self] conn in
                self?.acceptConnection(conn)
            }
            listener.start(queue: queue)
        }
    }

    private func acceptConnection(_ conn: NWConnection) {
        lock.lock()
        activeConnection = conn
        lock.unlock()
        conn.start(queue: queue)
        receiveNext(on: conn)
    }

    private func receiveNext(on conn: NWConnection) {
        conn.receiveMessage { [weak self] content, context, _, error in
            guard let self else { return }
            if let content, !content.isEmpty {
                let isBinary = context?.protocolMetadata(definition: NWProtocolWebSocket.definition)
                    .flatMap { $0 as? NWProtocolWebSocket.Metadata }?.opcode == .binary
                if isBinary {
                    self.lock.lock()
                    self._receivedFrames.append(content)
                    self.lock.unlock()
                }
            }
            if error == nil {
                self.receiveNext(on: conn)
            }
        }
    }

    func sendBinaryFrame(_ data: Data) {
        lock.lock()
        let conn = activeConnection
        lock.unlock()
        guard let conn else { return }
        let meta = NWProtocolWebSocket.Metadata(opcode: .binary)
        let ctx = NWConnection.ContentContext(identifier: "ws-binary", metadata: [meta])
        conn.send(content: data, contentContext: ctx, isComplete: true, completion: .contentProcessed { _ in })
    }

    func close() {
        lock.lock()
        let conn = activeConnection
        activeConnection = nil
        lock.unlock()
        conn?.cancel()
        listener.cancel()
    }
}
