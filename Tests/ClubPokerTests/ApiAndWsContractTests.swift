import Combine
import Foundation
import Network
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

        let ws = PokerWebSocketClient()
        XCTAssertNil(ws.sendPlayerAction(handId: 1, turnToken: 1, kind: .check))
        XCTAssertFalse(ws.sendAction(handId: 1, turnToken: 1, kind: .check))
        XCTAssertFalse(ws.sendEnvelope(Data([0x08, 0x01])))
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
            body: String(data: bodyData, encoding: .utf8) ?? ""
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
