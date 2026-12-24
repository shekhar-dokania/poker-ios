import CryptoKit
import XCTest
@testable import ClubPokerCore

final class UiLogicAndValidationTests: XCTestCase {

    @MainActor
    func testFormatFriendlyErrorMapsBackendEngineVariants() {
        XCTAssertEqual(
            "Need at least 2 players to deal.",
            TableViewModel.formatFriendlyError("HTTP 400 (NotEnoughPlayers): NotEnoughPlayers")
        )
        XCTAssertEqual(
            "Need at least 2 players to deal.",
            TableViewModel.formatFriendlyError("InsufficientPlayers")
        )
        XCTAssertEqual(
            "Buy-in is outside the table limits.",
            TableViewModel.formatFriendlyError("HTTP 400 (InvalidBuyin): InvalidBuyin")
        )
        XCTAssertEqual(
            "Buy-in is outside the table limits.",
            TableViewModel.formatFriendlyError("InvalidBuyIn")
        )
        XCTAssertEqual(
            "You are already seated at this table.",
            TableViewModel.formatFriendlyError("HTTP 409 (PlayerAlreadySeated): PlayerAlreadySeated")
        )
        XCTAssertEqual(
            "You are already seated at this table.",
            TableViewModel.formatFriendlyError("AlreadySeated")
        )
        XCTAssertEqual(
            "That seat is already taken.",
            TableViewModel.formatFriendlyError("SeatOccupied")
        )
        XCTAssertEqual(
            "A hand is already in progress.",
            TableViewModel.formatFriendlyError("HandInProgress")
        )
        XCTAssertEqual(
            "Unexpected server error",
            TableViewModel.formatFriendlyError("Unexpected server error")
        )
    }

    func testLobbyValidatorAcceptsRoomCodesAnd13PlusDigitTableIdsUpTo20Chars() throws {
        XCTAssertEqual("DZ5VHJ", try LobbyInputValidator.validateRoomOrTableId("dz5vhj").get())
        XCTAssertEqual("1796931133615", try LobbyInputValidator.validateRoomOrTableId("1796931133615").get())
        XCTAssertEqual(
            "12345678901234567890",
            try LobbyInputValidator.validateRoomOrTableId("12345678901234567890").get()
        )

        XCTAssertThrowsError(try LobbyInputValidator.validateRoomOrTableId("").get())
        XCTAssertThrowsError(try LobbyInputValidator.validateRoomOrTableId("   ").get())
        XCTAssertThrowsError(try LobbyInputValidator.validateRoomOrTableId("ABC-123").get())
        XCTAssertThrowsError(try LobbyInputValidator.validateRoomOrTableId("123456789012345678901").get())

        XCTAssertEqual("1796931133615", LobbyInputValidator.sanitizeRoomOrTableId(" 179693-1133615 "))
        XCTAssertEqual(20, LobbyInputValidator.sanitizeRoomOrTableId(String(repeating: "a", count: 30)).count)
    }

    func testAuthFlowReducerHandles18PlusAgeGateAndCancelTransitions() {
        let unverifiedAuth = AuthResponse(
            accessToken: "jwt-age",
            userId: 99,
            displayName: "Alex",
            ageVerified: false,
            isNewUser: true
        )
        let outcome = AuthFlowReducer.handleAuthResponse(
            normalizedServerUrl: ServerEnvironment.localUrl,
            auth: unverifiedAuth
        )
        guard case let .requireAgeGate(gateState) = outcome else {
            return XCTFail("Expected requireAgeGate")
        }
        XCTAssertNotNil(gateState.pendingAgeSession)
        XCTAssertEqual(false, gateState.pendingAgeSession?.ageVerified)
        XCTAssertNil(gateState.ageDialogError)

        let confirming = AuthFlowReducer.startAgeConfirm(gateState)
        XCTAssertTrue(confirming.loading)

        let failed = AuthFlowReducer.failAgeConfirm(confirming, message: "HTTP 500: temporary failure")
        XCTAssertFalse(failed.loading)
        XCTAssertEqual("HTTP 500: temporary failure", failed.ageDialogError)
        XCTAssertNotNil(failed.pendingAgeSession)

        let (completedState, verifiedSession) = AuthFlowReducer.completeAgeConfirm(failed)
        XCTAssertFalse(completedState.loading)
        XCTAssertNil(completedState.pendingAgeSession)
        XCTAssertNil(completedState.ageDialogError)
        XCTAssertNotNil(verifiedSession)
        XCTAssertEqual(true, verifiedSession?.ageVerified)
        XCTAssertEqual(99, verifiedSession?.userId)

        let cancelled = AuthFlowReducer.cancelAgeGate(failed)
        XCTAssertFalse(cancelled.loading)
        XCTAssertNil(cancelled.pendingAgeSession)
        XCTAssertNil(cancelled.ageDialogError)

        var verifiedAuth = unverifiedAuth
        verifiedAuth.ageVerified = true
        let directOutcome = AuthFlowReducer.handleAuthResponse(
            normalizedServerUrl: "https://example.com",
            auth: verifiedAuth
        )
        guard case let .authenticated(session) = directOutcome else {
            return XCTFail("Expected authenticated")
        }
        XCTAssertEqual("https://example.com", session.serverUrl)
    }

    func testServerEnvironmentMatchesPresetsAndFormatsShortLabels() {
        XCTAssertEqual("https://api.acekicker.app", ServerEnvironment.flyUrl)
        XCTAssertEqual("https://staging-api.acekicker.app", ServerEnvironment.flySandboxUrl)
        XCTAssertEqual(.fly, ServerEnvironment.presetFor(ServerEnvironment.flyUrl))
        XCTAssertEqual(.fly, ServerEnvironment.presetFor("https://api.acekicker.app/"))
        XCTAssertEqual(.flySandbox, ServerEnvironment.presetFor(ServerEnvironment.flySandboxUrl))
        XCTAssertEqual(.flySandbox, ServerEnvironment.presetFor("https://staging-api.acekicker.app/"))
        XCTAssertEqual(.local, ServerEnvironment.presetFor("http://127.0.0.1:8443/"))
        XCTAssertEqual(.local, ServerEnvironment.presetFor("http://localhost:8443"))
        #if DEBUG
        XCTAssertEqual(.lan, ServerEnvironment.presetFor(ServerEnvironment.macLanUrl))
        #endif
        XCTAssertEqual(.custom, ServerEnvironment.presetFor("https://poker.example.com:9443"))

        XCTAssertEqual("Prod", ServerPreset.fly.label)
        XCTAssertEqual(ServerEnvironment.flyUrl, ServerPreset.fly.url)
        XCTAssertEqual("Prod", ServerEnvironment.shortLabel(ServerEnvironment.flyUrl))
        XCTAssertEqual("Staging", ServerPreset.flySandbox.label)
        XCTAssertEqual(ServerEnvironment.flySandboxUrl, ServerPreset.flySandbox.url)
        XCTAssertEqual("Staging", ServerEnvironment.shortLabel(ServerEnvironment.flySandboxUrl))
        XCTAssertEqual("Local :8443", ServerEnvironment.shortLabel("http://127.0.0.1:8443"))
        #if DEBUG
        XCTAssertEqual("LAN :8443", ServerEnvironment.shortLabel(ServerEnvironment.macLanUrl))
        #endif
        XCTAssertEqual("poker.example.com:9443", ServerEnvironment.shortLabel("https://poker.example.com:9443"))

        #if DEBUG
        XCTAssertEqual(ServerEnvironment.localUrl, ServerEnvironment.defaultServerUrl)
        #elseif CLUBPOKER_SANDBOX_BUILD
        XCTAssertEqual(ServerEnvironment.flySandboxUrl, ServerEnvironment.defaultServerUrl)
        #else
        XCTAssertEqual(ServerEnvironment.flyUrl, ServerEnvironment.defaultServerUrl)
        #endif

        // Debug allows any valid server URL
        XCTAssertEqual(
            "https://custom.example.com",
            ServerEnvironment.resolveAllowedServerUrl(
                "https://custom.example.com/",
                allowsFullPicker: true,
                allowsSandboxProdSwitch: true,
                defaultUrl: ServerEnvironment.localUrl
            )
        )
        // TestFlight sandbox build allows only Fly Sandbox or Fly Prod (defaults to Sandbox)
        XCTAssertEqual(
            ServerEnvironment.flyUrl,
            ServerEnvironment.resolveAllowedServerUrl(
                "https://api.acekicker.app/",
                allowsFullPicker: false,
                allowsSandboxProdSwitch: true,
                defaultUrl: ServerEnvironment.flySandboxUrl
            )
        )
        XCTAssertEqual(
            ServerEnvironment.flySandboxUrl,
            ServerEnvironment.resolveAllowedServerUrl(
                "http://127.0.0.1:8443",
                allowsFullPicker: false,
                allowsSandboxProdSwitch: true,
                defaultUrl: ServerEnvironment.flySandboxUrl
            )
        )
        // App Store release build stays strictly locked to Fly Prod
        XCTAssertEqual(
            ServerEnvironment.flyUrl,
            ServerEnvironment.resolveAllowedServerUrl(
                ServerEnvironment.flySandboxUrl,
                allowsFullPicker: false,
                allowsSandboxProdSwitch: false,
                defaultUrl: ServerEnvironment.flyUrl
            )
        )
    }

    func testTableStateReducerPopulatesNumericTableIdAndCompactTopBarCodeFormatsLongIds() {
        let initial = TableUiState(tableIdOrCode: "UCTWSR", heroUserId: 1)
        XCTAssertNil(initial.numericTableId)

        let afterSnap = TableStateReducer.reduce(
            initial,
            ServerEnvelope(
                serverSeq: 1,
                payload: .snapshot(TableSnapshot(tableId: "1796931133605", tableName: "Audit Table"))
            )
        )
        XCTAssertEqual(1796931133605, afterSnap.numericTableId)

        XCTAssertEqual("UCTWSR", formatCompactTableCode(roomCode: "UCTWSR", tableIdOrCode: "1796931133605"))
        XCTAssertEqual("ID …3615", formatCompactTableCode(roomCode: nil, tableIdOrCode: "1796931133615"))
        XCTAssertEqual("42", formatCompactTableCode(roomCode: nil, tableIdOrCode: "42"))
    }

    func testHandHistoryPaginationOnlyShowsLoadMoreOnFullPages() {
        XCTAssertFalse(hasMoreHandHistoryPages(returnedCount: 0))
        XCTAssertFalse(hasMoreHandHistoryPages(returnedCount: 3))
        XCTAssertFalse(hasMoreHandHistoryPages(returnedCount: HAND_HISTORY_PAGE_SIZE - 1))
        XCTAssertTrue(hasMoreHandHistoryPages(returnedCount: HAND_HISTORY_PAGE_SIZE))
        XCTAssertTrue(hasMoreHandHistoryPages(returnedCount: HAND_HISTORY_PAGE_SIZE + 5))
    }

    func testNineMaxSeatRingGeometryFitsInsideViewportWithoutHorizontalOrVerticalOverlap() {
        let viewports: [(Float, Float)] = [
            (411, 340),
            (411, 560),
        ]
        for (w, h) in viewports {
            let geom = computeSeatRingGeometry(widthDp: w, heightDp: h, totalSeats: 9)
            XCTAssertTrue(geom.compact)
            XCTAssertEqual(9, geom.seats.count)

            for seat in geom.seats {
                XCTAssertGreaterThanOrEqual(seat.left, 0, "Seat \(seat.visualSlot) left < 0 on \(w)x\(h)")
                XCTAssertLessThanOrEqual(seat.right, w, "Seat \(seat.visualSlot) right > \(w) on \(w)x\(h)")
                XCTAssertGreaterThanOrEqual(seat.top, 0, "Seat \(seat.visualSlot) top < 0 on \(w)x\(h)")
                XCTAssertLessThanOrEqual(seat.bottom, h, "Seat \(seat.visualSlot) bottom > \(h) on \(w)x\(h)")
            }

            for i in 0..<geom.seats.count {
                for j in (i + 1)..<geom.seats.count {
                    let a = geom.seats[i]
                    let b = geom.seats[j]
                    let xOverlap = a.left < b.right && a.right > b.left
                    let yOverlap = a.top < b.bottom && a.bottom > b.top
                    XCTAssertFalse(xOverlap && yOverlap, "Seats \(i) and \(j) overlap on \(w)x\(h)")
                }
            }
        }

        for (w, h) in [(Float(380), Float(500)), (411, 340), (426, 580)] {
            for seatCount in [2, 6] {
                let geom = computeSeatRingGeometry(widthDp: w, heightDp: h, totalSeats: seatCount)
                XCTAssertFalse(geom.compact)
                for seat in geom.seats {
                    XCTAssertTrue(seat.left >= 0 && seat.right <= w)
                    XCTAssertTrue(seat.top >= 0 && seat.bottom <= h)
                }
                for i in 0..<geom.seats.count {
                    for j in (i + 1)..<geom.seats.count {
                        let a = geom.seats[i]
                        let b = geom.seats[j]
                        let xOverlap = a.left < b.right && a.right > b.left
                        let yOverlap = a.top < b.bottom && a.bottom > b.top
                        XCTAssertFalse(xOverlap && yOverlap, "\(seatCount)-max seats \(i) and \(j) overlap on \(w)x\(h)")
                    }
                }
            }
        }

        let sixMax = computeSeatRingGeometry(widthDp: 380, heightDp: 500, totalSeats: 6)
        let boardTop: Float = 500 * 0.43
        let boardBottom: Float = 500 * 0.57
        for seat in sixMax.seats {
            let hitsBoardBand = seat.bottom > boardTop && seat.top < boardBottom
            XCTAssertFalse(hitsBoardBand, "Seat \(seat.visualSlot) intrudes into center community board band")
        }

        for seatCount in [2, 6, 9] {
            let geom = computeSeatRingGeometry(widthDp: 384, heightDp: 490, totalSeats: seatCount)
            let keepOutTop = geom.cy - 70
            let cardsTop = geom.cy - 10
            let keepOutBottom = geom.cy + 56
            let keepOutLeft = geom.cx - 122
            let keepOutRight = geom.cx + 122
            let potLeft = geom.cx - 52
            let potRight = geom.cx + 52
            let visHalfW: Float = seatCount >= 7 ? 28 : 31
            for seat in geom.seats {
                let (bx, by) = computeBetChipCenter(pos: seat, geom: geom)
                let hitsCards = (bx + 39) > keepOutLeft && (bx - 39) < keepOutRight &&
                    (by + 13) > cardsTop && (by - 13) < keepOutBottom
                let hitsPot = (bx + visHalfW) > potLeft && (bx - visHalfW) < potRight &&
                    (by + 13) > keepOutTop && (by - 13) < cardsTop
                XCTAssertFalse(hitsCards || hitsPot, "\(seatCount)-max seat \(seat.visualSlot) wager overlaps keep-out zone")
            }

            let dualKeepOutBottom = geom.cy + 92
            for seat in geom.seats {
                let (bx, by) = computeBetChipCenter(pos: seat, geom: geom, hasDualBoard: true)
                let hitsX = (bx + 39) > keepOutLeft && (bx - 39) < keepOutRight
                let hitsY = (by + 13) > keepOutTop && (by - 13) < dualKeepOutBottom
                XCTAssertFalse(hitsX && hitsY, "\(seatCount)-max seat \(seat.visualSlot) wager overlaps dual-board keep-out zone")
            }
        }

        // Verify every player's bet chip is closer to its own seat than any other seat & never collides with another chip
        for (w, h) in [(Float(430), Float(520)), (412, 490), (412, 460), (412, 430), (393, 460), (375, 420)] {
            for seatCount in [2, 6, 9] {
                let geom = computeSeatRingGeometry(
                    widthDp: w,
                    heightDp: h,
                    totalSeats: seatCount,
                    edgeMarginDp: 14,
                    bottomMarginDp: seatCount >= 7 ? 26 : 24
                )
                let chips = geom.seats.map { seat in (seat.visualSlot, computeBetChipCenter(pos: seat, geom: geom)) }
                for (slot, chip) in chips {
                    let (bx, by) = chip
                    let ownSeat = geom.seats.first { $0.visualSlot == slot }!
                    let ownDist = hypot(bx - ownSeat.centerX, by - ownSeat.centerY)
                    for other in geom.seats where other.visualSlot != slot {
                        let otherDist = hypot(bx - other.centerX, by - other.centerY)
                        XCTAssertLessThan(
                            ownDist,
                            otherDist,
                            "\(seatCount)-max \(w)x\(h) seat \(slot) chip (\(bx),\(by)) is closer to seat \(other.visualSlot)"
                        )
                    }
                }
                for i in 0..<chips.count {
                    for j in (i + 1)..<chips.count {
                        let (si, ci) = chips[i]
                        let (sj, cj) = chips[j]
                        let collides = abs(ci.x - cj.x) < 64 && abs(ci.y - cj.y) < 26
                        XCTAssertFalse(
                            collides,
                            "\(seatCount)-max \(w)x\(h) chips collide: seat \(si) vs seat \(sj)"
                        )
                    }
                }
            }
        }
    }

    func testLobbyWalletLabelFormatsDecimalCreditsAccurately() {
        XCTAssertEqual("4.00 Credits • Runway ›", formatLobbyWalletLabel(400))
        XCTAssertEqual("3.75 Credits • Runway ›", formatLobbyWalletLabel(375))
        XCTAssertEqual("0.25 Credits • Runway ›", formatLobbyWalletLabel(25))
        XCTAssertEqual("0.00 Credits • Runway ›", formatLobbyWalletLabel(0))
        XCTAssertEqual("Hosting Credits ›", formatLobbyWalletLabel(nil))
    }

    func testFormatUserFriendlyErrorSanitizesTechnicalErrorsAndPreservesCleanMessages() {
        XCTAssertEqual(
            "That seat is already taken.",
            formatUserFriendlyError("HTTP 400 (server_error): SeatOccupied(3)")
        )
        XCTAssertEqual(
            "Something went wrong. Please try again.",
            formatUserFriendlyError("ClubNotFound(ClubId(42))")
        )
        XCTAssertEqual(
            "Something went wrong on our end. Please try again.",
            formatUserFriendlyError("HTTP 500 (ledger_error): sqlx error: relation \"foo\" does not exist", statusCode: 500)
        )
        XCTAssertEqual(
            "Your session has expired. Please sign in again.",
            formatUserFriendlyError("HTTP 401 (unauthorized): InvalidToken(\"jwt\")", statusCode: 401)
        )
        XCTAssertEqual(
            "Couldn't connect to the server. Please check your internet connection.",
            URLError(.notConnectedToInternet).userFriendlyMessage
        )
        XCTAssertEqual(
            "This club name is already taken.",
            formatUserFriendlyError("HTTP 409 (conflict): This club name is already taken.")
        )
        XCTAssertEqual(
            "Invalid promo code.",
            formatUserFriendlyError("promo_not_found", errorCode: "invalid_promo_code")
        )
    }

    func testFundingOwnerGuardControlsLowCreditsAlertAndZeroBalancePausedCard() {
        let alert = LowCreditsAlert(remainingMinutes: 10, balanceCentiCredits: 25)

        let ownerState = TableUiState(
            ownerId: 42,
            lowCreditsAlert: alert,
            heroUserId: 42
        )
        XCTAssertTrue(ownerState.isFundingOwner)
        XCTAssertTrue(ownerState.showLowCreditsAlertPill)

        var dismissedOwner = ownerState
        dismissedOwner.lowCreditsAlert?.dismissed = true
        XCTAssertFalse(dismissedOwner.showLowCreditsAlertPill)

        var terminatedOwner = ownerState
        terminatedOwner.tableTerminated = true
        XCTAssertFalse(terminatedOwner.showLowCreditsAlertPill)

        var ownerZeroPaused = ownerState
        ownerZeroPaused.isPaused = true
        ownerZeroPaused.pausedZeroBalance = true
        XCTAssertEqual(.refillAndResume, resolvePausedTableCardAction(ownerZeroPaused))
        XCTAssertFalse(ownerZeroPaused.showLowCreditsAlertPill)

        let nonOwnerState = TableUiState(
            ownerId: 42,
            canTerminate: true,
            lowCreditsAlert: alert,
            heroUserId: 99
        )
        XCTAssertFalse(nonOwnerState.isFundingOwner)
        XCTAssertFalse(nonOwnerState.showLowCreditsAlertPill)

        var nonOwnerZeroPaused = nonOwnerState
        nonOwnerZeroPaused.isPaused = true
        nonOwnerZeroPaused.pausedZeroBalance = true
        XCTAssertEqual(.waitingForHostRefill, resolvePausedTableCardAction(nonOwnerZeroPaused))

        let unknownOwnerState = TableUiState(
            ownerId: nil,
            lowCreditsAlert: alert,
            heroUserId: 42
        )
        XCTAssertFalse(unknownOwnerState.isFundingOwner)
        XCTAssertFalse(unknownOwnerState.showLowCreditsAlertPill)

        var unknownZeroPaused = unknownOwnerState
        unknownZeroPaused.isPaused = true
        unknownZeroPaused.pausedZeroBalance = true
        XCTAssertEqual(.waitingForHostRefill, resolvePausedTableCardAction(unknownZeroPaused))

        var floorPaused = nonOwnerState
        floorPaused.isPaused = true
        floorPaused.pausedZeroBalance = false
        XCTAssertEqual(.resumeFloor, resolvePausedTableCardAction(floorPaused))

        var regularPlayerPaused = unknownOwnerState
        regularPlayerPaused.isPaused = true
        regularPlayerPaused.pausedZeroBalance = false
        XCTAssertEqual(.waitingForHostResume, resolvePausedTableCardAction(regularPlayerPaused))
    }

    @MainActor
    func testWebSocketHeartbeatAndForegroundResyncContracts() async {
        // Heartbeat must be <= 25s so Fly.io's 60s idle proxy never drops idle players.
        XCTAssertLessThanOrEqual(PokerWebSocketClient.heartbeatIntervalSec, 25.0)
        XCTAssertGreaterThan(PokerWebSocketClient.heartbeatIntervalSec, 0.0)
        XCTAssertGreaterThan(PokerWebSocketClient.staleConnectionTimeoutSec, PokerWebSocketClient.heartbeatIntervalSec)
        XCTAssertGreaterThan(PokerWebSocketClient.foregroundStaleThresholdSec, 0.0)

        let ws = PokerWebSocketClient()
        let tokenResolved = expectation(description: "Token provider invoked on foreground resync")
        tokenResolved.assertForOverFulfill = false

        ws.connect(
            baseUrl: "http://127.0.0.1:1",
            tableIdOrCode: "42",
            authJwt: "initial-jwt",
            tokenProvider: { _ in
                tokenResolved.fulfill()
                return "refreshed-jwt"
            }
        )

        // Simulate stale socket upon foreground resume
        ws.setLastReceivedFrameAtForTesting(Date().addingTimeInterval(-(PokerWebSocketClient.foregroundStaleThresholdSec + 5.0)))
        ws.ensureConnectedOrResync()
        XCTAssertEqual(.reconnecting, ws.connectionState)
        await fulfillment(of: [tokenResolved], timeout: 2.0)

        // Explicit user disconnect must prevent foreground resync from reopening
        ws.disconnect()
        XCTAssertEqual(.disconnected, ws.connectionState)
        ws.ensureConnectedOrResync()
        XCTAssertEqual(.disconnected, ws.connectionState)
    }

    @MainActor
    func testTableViewModelHandleForegroundResumeNoOpWhenNotConnectedOrTerminated() {
        let vm = TableViewModel(
            api: PokerApiClient(),
            session: UserSession(
                serverUrl: ServerEnvironment.flyUrl,
                accessToken: "jwt-token",
                userId: 7,
                displayName: "BetaPlayer",
                ageVerified: true
            ),
            tableIdOrCode: "42",
            roomCode: "BETAFM",
            autoConnect: false
        )
        vm.handleForegroundResume()
        XCTAssertEqual(.disconnected, vm.uiState.connectionState)
        vm.cleanup()
    }

    func testIsBenignCancellationErrorRecognizesWrappedTransportCancel() {
        XCTAssertTrue(isBenignCancellationError(CancellationError()))
        XCTAssertTrue(isBenignCancellationError(URLError(.cancelled)))
        XCTAssertTrue(isBenignCancellationError(PokerApiError.transport("cancelled")))
        XCTAssertTrue(isBenignCancellationError(PokerApiError.transport(" Canceled ")))
        XCTAssertFalse(isBenignCancellationError(PokerApiError.transport("The Internet connection appears to be offline.")))
    }

    func testPokerApiClientDisablesUrlCache() {
        let client = PokerApiClient()
        XCTAssertEqual(.reloadIgnoringLocalCacheData, client.session.configuration.requestCachePolicy)
        XCTAssertNil(client.session.configuration.urlCache)
    }

    func testFairDealTamperedCommitAndZeroFiatFormattingSanity() {
        func hex(_ data: Data) -> String {
            data.map { String(format: "%02x", $0) }.joined()
        }

        // Unavailable when no ceremony recorded
        let emptyReplay = HandReplayView(
            handId: 1, tableId: 1, variant: "Nlh", smallBlind: 10, bigBlind: 20, totalPot: 40,
            boardA: [], boardB: nil, rabbitHuntCards: [], participants: [], anonymized: false,
            textSummary: "", seedCeremony: nil
        )
        XCTAssertEqual(.unavailable, verifySeedCeremony(emptyReplay).status)

        // Build valid proof, then verify mismatch on tampered serverCommit and mismatched verified flag
        let serverSeed = Data(repeating: 0x42, count: 32)
        let clientSecret = Data(repeating: 0x24, count: 32)
        let clientCommit = Data(SHA256.hash(data: clientSecret))
        var preimage = Data("CP_SEED_V1".utf8)
        preimage.append(serverSeed)
        preimage.append(clientSecret)
        let finalSeed = Data(SHA256.hash(data: preimage))

        let baseReplay = HandReplayView(
            handId: 9, tableId: 1, variant: "Nlh", smallBlind: 10, bigBlind: 20, totalPot: 40,
            boardA: [], boardB: nil, rabbitHuntCards: [], participants: [], anonymized: false,
            textSummary: "",
            seedCeremony: SeedCeremonyProof(
                serverSeed: hex(serverSeed),
                serverCommit: hex(Data(SHA256.hash(data: serverSeed))),
                finalSeed: hex(finalSeed),
                contributions: [
                    SeedCeremonyContribution(
                        seat: 0, playerId: 1, clientCommit: hex(clientCommit),
                        clientSecret: hex(clientSecret), verified: true
                    )
                ],
                serverVerified: true
            )
        )
        XCTAssertEqual(.verified, verifySeedCeremony(baseReplay).status)

        var badServerCommit = baseReplay
        badServerCommit.seedCeremony?.serverCommit = String(repeating: "aa", count: 32)
        let serverMismatch = verifySeedCeremony(badServerCommit)
        XCTAssertEqual(.mismatch, serverMismatch.status)
        XCTAssertFalse(serverMismatch.serverCommitValid)

        var badFlag = baseReplay
        badFlag.seedCeremony?.contributions[0].verified = false
        let flagMismatch = verifySeedCeremony(badFlag)
        XCTAssertEqual(.mismatch, flagMismatch.status)
        XCTAssertFalse(flagMismatch.finalSeedValid)

        // Zero-fiat formatting sanity checks across chips, credits, notices & errors
        let samples = [
            formatChipAmount(chips: 1250, bigBlind: 50, displayInBigBlinds: false),
            formatChipAmount(chips: 1250, bigBlind: 50, displayInBigBlinds: true),
            formatCredits(400),
            formatSignedCreditDelta(-25),
            formatLobbyWalletLabel(375),
            HOSTING_CREDITS_DISCLOSURE_COPY,
            STATS_COMPLIANCE_DEFAULT_NOTICE,
            formatUserFriendlyError("InsufficientCredits", statusCode: 402, errorCode: "billing_error"),
            formatUserFriendlyError("insufficient_credits", statusCode: 402, errorCode: "insufficient_credits"),
            formatUserFriendlyError("stats_disabled", statusCode: 403, errorCode: "stats_disabled"),
            formatUserFriendlyError("pro_required", statusCode: 403, errorCode: "pro_required"),
        ]
        let fiatSymbols = ["₹", "$", "€", "£"]
        let banned = ["rake", "real money", "real-money", "cashout", "cash out", "cash-out", "agent", "union", "withdraw", "withdrawal", "deposit", "payout", "settlement", "debt", "upi", "inr", "usd"]
        for s in samples {
            for sym in fiatSymbols {
                XCTAssertFalse(s.contains(sym), "Unexpected fiat symbol '\(sym)' in: \(s)")
            }
            let lower = s.lowercased()
            for term in banned {
                let re = try! NSRegularExpression(pattern: "\\b" + NSRegularExpression.escapedPattern(for: term) + "\\b")
                let range = NSRange(lower.startIndex..<lower.endIndex, in: lower)
                XCTAssertNil(re.firstMatch(in: lower, range: range), "Unexpected compliance term '\(term)' in: \(s)")
            }
        }
    }

    private func card(_ code: String) -> PokerCard {
        let chars = Array(code)
        precondition(chars.count == 2, "Invalid card code: \(code)")
        let rankMap: [Character: Int] = [
            "2": 0, "3": 1, "4": 2, "5": 3, "6": 4, "7": 5, "8": 6,
            "9": 7, "T": 8, "J": 9, "Q": 10, "K": 11, "A": 12,
        ]
        let suitMap: [Character: Int] = [
            "c": 0, "d": 1, "h": 2, "s": 3,
        ]
        let r = rankMap[chars[0]]!
        let s = suitMap[chars[1]]!
        return PokerCard(s * 13 + r)
    }

    func testPokerHandEvaluatorNlhPreflopAndAllTenRanks() {
        // Empty hole cards -> nil
        XCTAssertNil(PokerHandEvaluator.evaluateLabel(holeCards: [], boardA: [], variant: .nlh))

        // Preflop NLH
        XCTAssertEqual(
            "Pocket Aces",
            PokerHandEvaluator.evaluateLabel(holeCards: [card("As"), card("Ah")], boardA: [], variant: .nlh)
        )
        XCTAssertEqual(
            "Pocket Twos",
            PokerHandEvaluator.evaluateLabel(holeCards: [card("2c"), card("2d")], boardA: [], variant: .nlh)
        )
        XCTAssertEqual(
            "Ace-High",
            PokerHandEvaluator.evaluateLabel(holeCards: [card("Ad"), card("9c")], boardA: [], variant: .nlh)
        )
        XCTAssertEqual(
            "King-High",
            PokerHandEvaluator.evaluateLabel(holeCards: [card("Kd"), card("7s")], boardA: [], variant: .nlh)
        )

        // All 10 postflop ranks
        XCTAssertEqual(
            "Ace-High • 9",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("As"), card("9c")],
                boardA: [card("Kd"), card("7h"), card("4s"), card("2c"), card("8d")],
                variant: .nlh
            )
        )
        XCTAssertEqual(
            "Pair of Kings • 9",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("Ks"), card("9c")],
                boardA: [card("Kd"), card("7h"), card("4s"), card("2c"), card("8d")],
                variant: .nlh
            )
        )
        XCTAssertEqual(
            "Two Pair • Aces & Tens",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("As"), card("Th")],
                boardA: [card("Ad"), card("Tc"), card("4s"), card("2c"), card("8d")],
                variant: .nlh
            )
        )
        XCTAssertEqual(
            "Set of Sevens",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("7s"), card("7c")],
                boardA: [card("7d"), card("Th"), card("4s"), card("2c"), card("Kd")],
                variant: .nlh
            )
        )
        // Wheel straight (A-2-3-4-5)
        XCTAssertEqual(
            "Five-High Straight",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("As"), card("2d")],
                boardA: [card("3c"), card("4h"), card("5s"), card("Kd"), card("9c")],
                variant: .nlh
            )
        )
        // Broadway straight beats wheel in comparison
        let wheelEval = PokerHandEvaluator.evaluateBestHand(
            holeCards: [card("As"), card("2d")],
            board: [card("3c"), card("4h"), card("5s")],
            variant: .nlh
        )!
        let sixHighEval = PokerHandEvaluator.evaluateBestHand(
            holeCards: [card("6s"), card("2d")],
            board: [card("3c"), card("4h"), card("5s")],
            variant: .nlh
        )!
        XCTAssertLessThan(wheelEval, sixHighEval)

        XCTAssertEqual(
            "Ace-High Flush",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("As"), card("4s")],
                boardA: [card("Ks"), card("9s"), card("2s"), card("7c"), card("3d")],
                variant: .nlh
            )
        )
        XCTAssertEqual(
            "Aces over Kings",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("As"), card("Ah")],
                boardA: [card("Ad"), card("Kc"), card("Ks"), card("2c"), card("3d")],
                variant: .nlh
            )
        )
        XCTAssertEqual(
            "Quad Queens",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("Qs"), card("Qh")],
                boardA: [card("Qd"), card("Qc"), card("5s"), card("2c"), card("3d")],
                variant: .nlh
            )
        )
        XCTAssertEqual(
            "Straight Flush",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("9h"), card("8h")],
                boardA: [card("7h"), card("6h"), card("5h"), card("Ac"), card("Kd")],
                variant: .nlh
            )
        )
        // Wheel straight flush is Straight Flush, NOT Royal Flush
        XCTAssertEqual(
            "Straight Flush",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("Ah"), card("2h")],
                boardA: [card("3h"), card("4h"), card("5h"), card("Kc"), card("Qd")],
                variant: .nlh
            )
        )
        XCTAssertEqual(
            "Royal Flush",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("As"), card("Ks")],
                boardA: [card("Qs"), card("Js"), card("Ts"), card("2c"), card("3d")],
                variant: .nlh
            )
        )

        // Flop (3 cards) & Turn (4 cards)
        XCTAssertEqual(
            "Pair of Kings • 9",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("Kd"), card("9c")],
                boardA: [card("Ks"), card("4h"), card("2d")],
                variant: .nlh
            )
        )
        XCTAssertEqual(
            "Ace-High Flush",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("As"), card("9s")],
                boardA: [card("Ks"), card("4s"), card("2s"), card("Jd")],
                variant: .nlh
            )
        )
    }

    func testPokerHandEvaluatorExactPlo4AndDoubleBoard() {
        // Preflop PLO4 (only 2 cards can play)
        XCTAssertEqual(
            "Pocket Aces",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("As"), card("Ah"), card("Ks"), card("Kh")],
                boardA: [],
                variant: .plo4
            )
        )
        XCTAssertEqual(
            "Ace-High",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("As"), card("Kd"), card("Qc"), card("Jh")],
                boardA: [],
                variant: .plo4
            )
        )

        // Critical PLO4 Trap 1: 3 spades on board + 1 spade in hand is NOT a flush!
        XCTAssertEqual(
            "Two Pair • Aces & Kings",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("Js"), card("Ah"), card("Kh"), card("Qh")],
                boardA: [card("As"), card("Ks"), card("Qs"), card("2c"), card("3d")],
                variant: .plo4
            )
        )

        // Critical PLO4 Trap 2: 4 spades in hand + 1 spade on board is NOT a flush!
        XCTAssertNotEqual(
            "Flush",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("2s"), card("3s"), card("4s"), card("5s")],
                boardA: [card("As"), card("Kd"), card("Qc"), card("7h"), card("8d")],
                variant: .plo4
            )
        )

        // Critical PLO4 Trap 3: Quads on board CANNOT be played as Four of a Kind!
        XCTAssertEqual(
            "Board Aces • 9-8",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("9d"), card("8d"), card("7h"), card("6h")],
                boardA: [card("Ac"), card("Ad"), card("Ah"), card("As"), card("2c")],
                variant: .plo4
            )
        )

        // PLO4 paired board shows hero's kicker edge
        XCTAssertEqual(
            "Board Sixes • Q-J",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("Qs"), card("Jh"), card("8s"), card("4c")],
                boardA: [card("6c"), card("6d"), card("2h")],
                variant: .plo4
            )
        )
        XCTAssertEqual(
            "Board Sixes • 5-4",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("3s"), card("2d"), card("5h"), card("4c")],
                boardA: [card("6c"), card("6d"), card("Kh"), card("9s"), card("8c")],
                variant: .plo4
            )
        )
        XCTAssertEqual(
            "Trips • Sixes • A",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("6s"), card("Ad")],
                boardA: [card("6c"), card("6d"), card("Kh")],
                variant: .nlh
            )
        )

        // Valid PLO4 Flush (2 spades in hand + 3 spades on board)
        XCTAssertEqual(
            "Ace-High Flush",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("As"), card("4s"), card("9h"), card("8d")],
                boardA: [card("Ks"), card("Qs"), card("2s"), card("Jc"), card("Tc")],
                variant: .plo4
            )
        )

        // Valid PLO4 Wheel Straight (exact 2 from hand + 3 from board)
        XCTAssertEqual(
            "Five-High Straight",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("As"), card("2d"), card("Kh"), card("Qc")],
                boardA: [card("3c"), card("4h"), card("5s"), card("Kd"), card("9c")],
                variant: .plo4
            )
        )

        // Double-Board Bomb Pot (NLH)
        XCTAssertEqual(
            "A: Flush • B: Two Pair",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("As"), card("Ts")],
                boardA: [card("Ks"), card("9s"), card("4s"), card("2c"), card("3d")],
                boardB: [card("Ah"), card("Th"), card("7c"), card("2d"), card("5h")],
                variant: .nlh,
                isDoubleBoard: true
            )
        )

        // Double-Board Bomb Pot (PLO4)
        XCTAssertEqual(
            "A: Flush • B: Two Pair",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("As"), card("Ts"), card("7d"), card("6c")],
                boardA: [card("Ks"), card("9s"), card("4s"), card("2c"), card("3d")],
                boardB: [card("Ah"), card("Th"), card("7c"), card("2d"), card("5h")],
                variant: .plo4,
                isDoubleBoard: true
            )
        )

        // Double-Board Bomb Pot preflop (before flops dealt) falls back cleanly
        XCTAssertEqual(
            "Pocket Aces",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("As"), card("Ah")],
                boardA: [],
                boardB: [],
                variant: .nlh,
                isDoubleBoard: true
            )
        )
    }

    func testShowHandStrengthPreferenceDefaultsTrueAndPersists() {
        let suiteName = "com.clubpoker.tests.handstrength.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = UserPreferencesStore(defaults: defaults)
        XCTAssertTrue(store.loadDisplayPrefs().showHandStrength)

        store.setShowHandStrength(false)
        XCTAssertFalse(store.loadDisplayPrefs().showHandStrength)

        store.setShowHandStrength(true)
        XCTAssertTrue(store.loadDisplayPrefs().showHandStrength)
    }

    func testConnectivityBadgeStatesAndRttFormatting() {
        let goodWithRtt = TableUiState(connectionState: .connected, rttMs: 45).connectivityBadge
        XCTAssertEqual("Live · 45ms", goodWithRtt.label)
        XCTAssertEqual(3, goodWithRtt.activeBars)
        XCTAssertEqual(.good, goodWithRtt.tone)
        XCTAssertEqual("Connected, good signal, 45 milliseconds", goodWithRtt.accessibilityLabel)

        let goodNoRtt = TableUiState(connectionState: .connected, rttMs: 0).connectivityBadge
        XCTAssertEqual("Live", goodNoRtt.label)
        XCTAssertEqual(3, goodNoRtt.activeBars)
        XCTAssertEqual(.good, goodNoRtt.tone)
        XCTAssertEqual("Connected, good signal", goodNoRtt.accessibilityLabel)

        let fair = TableUiState(connectionState: .connected, rttMs: 180).connectivityBadge
        XCTAssertEqual("Fair · 180ms", fair.label)
        XCTAssertEqual(2, fair.activeBars)
        XCTAssertEqual(.fair, fair.tone)
        XCTAssertEqual("Connected, fair signal, 180 milliseconds", fair.accessibilityLabel)

        let weak = TableUiState(connectionState: .connected, rttMs: 420).connectivityBadge
        XCTAssertEqual("Weak · 420ms", weak.label)
        XCTAssertEqual(1, weak.activeBars)
        XCTAssertEqual(.poor, weak.tone)
        XCTAssertEqual("Connected, weak signal, 420 milliseconds", weak.accessibilityLabel)

        let connecting = TableUiState(connectionState: .connecting).connectivityBadge
        XCTAssertEqual("Connecting", connecting.label)
        XCTAssertEqual(1, connecting.activeBars)
        XCTAssertEqual(.fair, connecting.tone)
        XCTAssertEqual("Connecting to table", connecting.accessibilityLabel)

        let reconnecting = TableUiState(connectionState: .reconnecting).connectivityBadge
        XCTAssertEqual("Reconnecting", reconnecting.label)
        XCTAssertEqual(1, reconnecting.activeBars)
        XCTAssertEqual(.fair, reconnecting.tone)
        XCTAssertEqual("Reconnecting to table", reconnecting.accessibilityLabel)

        let offline = TableUiState(connectionState: .disconnected).connectivityBadge
        XCTAssertEqual("Offline", offline.label)
        XCTAssertEqual(0, offline.activeBars)
        XCTAssertEqual(.poor, offline.tone)
        XCTAssertEqual("Offline, disconnected from table", offline.accessibilityLabel)
    }

    func testTableTopBarMinTouchTargetMeetsAppleHigAndWcagMinimum() {
        XCTAssertGreaterThanOrEqual(
            tableTopBarMinTouchTarget,
            44.0,
            "Table top-bar controls must meet the 44x44pt Apple HIG / WCAG 2.2 AA minimum hit target"
        )
    }

    func testRemoteConfigSentryTagsReflectMixedFlagStates() {
        var config = RemoteConfig.default
        config.tournaments.enabled = true
        config.stats.enabled = false
        config.stats.opponentHudEnabled = true
        config.quickSeat.enabled = false
        config.maintenance.enabled = true

        XCTAssertEqual(
            [
                "rc_tournaments": "true",
                "rc_stats": "false",
                "rc_opponent_hud": "true",
                "rc_quick_seat": "false",
                "rc_maintenance": "true",
            ],
            SentryScrubber.remoteConfigTags(for: config)
        )

        config.tournaments.enabled = false
        config.stats.enabled = true
        config.stats.opponentHudEnabled = false
        config.quickSeat.enabled = true
        config.maintenance.enabled = false

        XCTAssertEqual(
            [
                "rc_tournaments": "false",
                "rc_stats": "true",
                "rc_opponent_hud": "false",
                "rc_quick_seat": "true",
                "rc_maintenance": "false",
            ],
            SentryScrubber.remoteConfigTags(for: config)
        )
    }

    func testTableScreenPrivacyDefaultAndPersistenceRoundtrip() {
        let suiteName = "clubpoker.tests.screenprivacy.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = UserPreferencesStore(defaults: defaults)
        XCTAssertFalse(store.loadDisplayPrefs().tableScreenPrivacy)

        store.setTableScreenPrivacy(true)
        XCTAssertTrue(store.loadDisplayPrefs().tableScreenPrivacy)

        store.setTableScreenPrivacy(false)
        XCTAssertFalse(store.loadDisplayPrefs().tableScreenPrivacy)
    }

    func testShouldMaskHoleCardsForScreenCaptureTruthTable() {
        XCTAssertFalse(shouldMaskHoleCardsForScreenCapture(isCaptured: false, privacyEnabled: false))
        XCTAssertFalse(shouldMaskHoleCardsForScreenCapture(isCaptured: false, privacyEnabled: true))
        XCTAssertFalse(shouldMaskHoleCardsForScreenCapture(isCaptured: true, privacyEnabled: false))
        XCTAssertTrue(shouldMaskHoleCardsForScreenCapture(isCaptured: true, privacyEnabled: true))
    }

    func testInstallDeviceIdIsLowercasedUuidFormat() {
        let deviceId = InstallDeviceIdentity.installDeviceId()
        XCTAssertTrue(InstallDeviceIdentity.isValidLowercasedUuid(deviceId))
        XCTAssertEqual(deviceId, deviceId.lowercased())
        XCTAssertEqual(deviceId, InstallDeviceIdentity.installDeviceId())
        XCTAssertFalse(InstallDeviceIdentity.isValidLowercasedUuid(deviceId.uppercased()))
        XCTAssertFalse(InstallDeviceIdentity.isValidLowercasedUuid("not-a-uuid"))
        XCTAssertFalse(InstallDeviceIdentity.isValidLowercasedUuid(""))
    }

    func testStatsVariantFilterOptionsExcludeRoe() {
        XCTAssertEqual(["all", "Nlh", "Plo4"], statsVariantFilterOptions.map(\.id))
        XCTAssertEqual(["All", "NLH", "PLO4"], statsVariantFilterOptions.map(\.label))
        XCTAssertFalse(statsVariantFilterOptions.contains {
            $0.id.caseInsensitiveCompare("roe") == .orderedSame ||
                $0.label.caseInsensitiveCompare("roe") == .orderedSame
        })
    }

    func testPokerColorsMeetWcagAaContrast() {
        XCTAssertEqual(PokerColorHex.emeraldAction, 0x167A52)

        let pairs: [(name: String, fg: UInt32, bg: UInt32)] = [
            ("white on emeraldAction", PokerColorHex.white, PokerColorHex.emeraldAction),
            ("textPrimary on emeraldAction", PokerColorHex.textPrimary, PokerColorHex.emeraldAction),
            ("white on crimsonFold", PokerColorHex.white, PokerColorHex.crimsonFold),
            ("white on callSlate", PokerColorHex.white, PokerColorHex.callSlate),
            ("onGold on gold", PokerColorHex.onGold, PokerColorHex.gold),
            ("textPrimary on deepBg", PokerColorHex.textPrimary, PokerColorHex.deepBg),
            ("textPrimary on surfaceDark", PokerColorHex.textPrimary, PokerColorHex.surfaceDark),
            ("textPrimary on surfaceElevated", PokerColorHex.textPrimary, PokerColorHex.surfaceElevated),
            ("textMuted on deepBg", PokerColorHex.textMuted, PokerColorHex.deepBg),
            ("textMuted on surfaceDark", PokerColorHex.textMuted, PokerColorHex.surfaceDark),
            ("textMuted on surfaceElevated", PokerColorHex.textMuted, PokerColorHex.surfaceElevated),
            ("gold on deepBg", PokerColorHex.gold, PokerColorHex.deepBg),
            ("gold on surfaceDark", PokerColorHex.gold, PokerColorHex.surfaceDark),
            ("errorTint on deepBg", PokerColorHex.errorTint, PokerColorHex.deepBg),
            ("errorTint on surfaceDark", PokerColorHex.errorTint, PokerColorHex.surfaceDark),
        ]

        for pair in pairs {
            let ratio = PokerColorContrast.ratio(fgHex: pair.fg, bgHex: pair.bg)
            XCTAssertGreaterThanOrEqual(
                ratio,
                4.5,
                "\(pair.name) contrast ratio \(String(format: "%.2f", ratio)):1 is below WCAG 2.2 AA (4.5:1)"
            )
        }
    }

    func testPokerScreenStateKindCoversAllSixStatesWithUniqueIds() {
        let kinds = PokerScreenStateKind.allCases
        XCTAssertEqual(6, kinds.count)
        let ids = kinds.map(\.accessibilityId)
        XCTAssertEqual(
            Set(["state_loading", "state_empty", "state_error", "state_offline", "state_disabled", "state_content"]),
            Set(ids)
        )
        XCTAssertEqual(ids.count, Set(ids).count)
    }
}
