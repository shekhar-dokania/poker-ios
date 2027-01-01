import CryptoKit
import XCTest
@testable import ClubPokerCore

final class UiLogicAndValidationTests: XCTestCase {

    func testShouldKeepTableScreenAwakeRespectsLifecycleAndLocks() {
        XCTAssertTrue(
            shouldKeepTableScreenAwake(
                isForegroundActive: true,
                tableTerminated: false,
                takenOverByOtherDevice: false,
                hasTableLoadError: false,
                biometricLocked: false
            )
        )
        XCTAssertFalse(
            shouldKeepTableScreenAwake(
                isForegroundActive: false,
                tableTerminated: false,
                takenOverByOtherDevice: false,
                hasTableLoadError: false
            )
        )
        XCTAssertFalse(
            shouldKeepTableScreenAwake(
                isForegroundActive: true,
                tableTerminated: true,
                takenOverByOtherDevice: false,
                hasTableLoadError: false
            )
        )
        XCTAssertFalse(
            shouldKeepTableScreenAwake(
                isForegroundActive: true,
                tableTerminated: false,
                takenOverByOtherDevice: true,
                hasTableLoadError: false
            )
        )
        XCTAssertFalse(
            shouldKeepTableScreenAwake(
                isForegroundActive: true,
                tableTerminated: false,
                takenOverByOtherDevice: false,
                hasTableLoadError: true
            )
        )
        XCTAssertFalse(
            shouldKeepTableScreenAwake(
                isForegroundActive: true,
                tableTerminated: false,
                takenOverByOtherDevice: false,
                hasTableLoadError: false,
                biometricLocked: true
            )
        )
    }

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
            "Ace High",
            PokerHandEvaluator.evaluateLabel(holeCards: [card("Ad"), card("9c")], boardA: [], variant: .nlh)
        )
        XCTAssertEqual(
            "King High",
            PokerHandEvaluator.evaluateLabel(holeCards: [card("Kd"), card("7s")], boardA: [], variant: .nlh)
        )

        // All 10 postflop ranks
        XCTAssertEqual(
            "Ace High • Nine kicker",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("As"), card("9c")],
                boardA: [card("Kd"), card("7h"), card("4s"), card("2c"), card("8d")],
                variant: .nlh
            )
        )
        XCTAssertEqual(
            "Pair of Kings • Nine kicker",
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
            "Full House • Aces full of Kings",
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
            "Pair of Kings • Nine kicker",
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
            "Ace High",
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
            "Board Trips of Aces • Nine & Eight kickers",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("9d"), card("8d"), card("7h"), card("6h")],
                boardA: [card("Ac"), card("Ad"), card("Ah"), card("As"), card("2c")],
                variant: .plo4
            )
        )

        // PLO4 paired board shows hero's kicker edge
        XCTAssertEqual(
            "Board Pair of Sixes • Queen & Jack kickers",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("Qs"), card("Jh"), card("8s"), card("4c")],
                boardA: [card("6c"), card("6d"), card("2h")],
                variant: .plo4
            )
        )
        XCTAssertEqual(
            "Board Pair of Sixes • Five & Four kickers",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("3s"), card("2d"), card("5h"), card("4c")],
                boardA: [card("6c"), card("6d"), card("Kh"), card("9s"), card("8c")],
                variant: .plo4
            )
        )
        XCTAssertEqual(
            "Trips (Sixes) • Ace kicker",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("6s"), card("Ad")],
                boardA: [card("6c"), card("6d"), card("Kh")],
                variant: .nlh
            )
        )
        // NLH Ace Kicker / Queen Kicker / Playing the Board / Board Two Pair / Board Quads / Straight tie-break
        let akPair = PokerHandEvaluator.evaluateBestHand(
            holeCards: [card("As"), card("3d")],
            board: [card("7c"), card("7d"), card("Kh"), card("8s"), card("2c")],
            variant: .nlh
        )!
        XCTAssertEqual("Board Pair of Sevens • Ace kicker", akPair.label)
        XCTAssertEqual("Ace Kicker", akPair.shortLabel)

        let qkPair = PokerHandEvaluator.evaluateBestHand(
            holeCards: [card("Qs"), card("4d")],
            board: [card("7c"), card("7d"), card("Kh"), card("8s"), card("2c")],
            variant: .nlh
        )!
        XCTAssertEqual("Board Pair of Sevens • Queen kicker", qkPair.label)
        XCTAssertEqual("Queen Kicker", qkPair.shortLabel)

        let boardOnly = PokerHandEvaluator.evaluateBestHand(
            holeCards: [card("3s"), card("2d")],
            board: [card("7c"), card("7d"), card("Kh"), card("Qs"), card("9c")],
            variant: .nlh
        )!
        XCTAssertEqual("Playing the Board • Sevens", boardOnly.label)
        XCTAssertEqual("Board", boardOnly.shortLabel)

        XCTAssertEqual(
            "Board Two Pair • Ace kicker",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("As"), card("2d")],
                boardA: [card("Kd"), card("Kc"), card("Qh"), card("Qs"), card("3c")],
                variant: .nlh
            )
        )
        XCTAssertEqual(
            "Board Quads • Ace kicker",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("As"), card("2d")],
                boardA: [card("7c"), card("7d"), card("7h"), card("7s"), card("3c")],
                variant: .nlh
            )
        )
        XCTAssertEqual(
            "Playing the Board • Quads",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("3s"), card("2d")],
                boardA: [card("7c"), card("7d"), card("7h"), card("7s"), card("Kc")],
                variant: .nlh
            )
        )
        XCTAssertEqual(
            "Pair of Kings • Ace kicker",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("Ks"), card("Ad")],
                boardA: [card("Kh"), card("9c"), card("5d"), card("3s"), card("2c")],
                variant: .nlh
            )
        )
        XCTAssertEqual(
            "Playing the Board • Straight",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("3s"), card("2d")],
                boardA: [card("5c"), card("6d"), card("7h"), card("8s"), card("9c")],
                variant: .nlh
            )
        )
        XCTAssertEqual(
            "Nine-High Straight",
            PokerHandEvaluator.evaluateLabel(
                holeCards: [card("8d"), card("2c")],
                boardA: [card("5c"), card("6d"), card("7h"), card("8s"), card("9c")],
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
        XCTAssertEqual("Live", goodWithRtt.label)
        XCTAssertEqual(3, goodWithRtt.activeBars)
        XCTAssertEqual(.good, goodWithRtt.tone)
        XCTAssertEqual("Connected, good signal, 45 milliseconds", goodWithRtt.accessibilityLabel)

        let goodNoRtt = TableUiState(connectionState: .connected, rttMs: 0).connectivityBadge
        XCTAssertEqual("Live", goodNoRtt.label)
        XCTAssertEqual(3, goodNoRtt.activeBars)
        XCTAssertEqual(.good, goodNoRtt.tone)
        XCTAssertEqual("Connected, good signal", goodNoRtt.accessibilityLabel)

        let fair = TableUiState(connectionState: .connected, rttMs: 520).connectivityBadge
        XCTAssertEqual("Fair", fair.label)
        XCTAssertEqual(2, fair.activeBars)
        XCTAssertEqual(.fair, fair.tone)
        XCTAssertEqual("Connected, fair signal, 520 milliseconds", fair.accessibilityLabel)

        let weak = TableUiState(connectionState: .connected, rttMs: 1150).connectivityBadge
        XCTAssertEqual("Weak", weak.label)
        XCTAssertEqual(1, weak.activeBars)
        XCTAssertEqual(.poor, weak.tone)
        XCTAssertEqual("Connected, weak signal, 1150 milliseconds", weak.accessibilityLabel)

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
        XCTAssertEqual(["all", "Nlh", "Plo4", "Plo5"], statsVariantFilterOptions.map(\.id))
        XCTAssertEqual(["All", "NLH", "PLO4", "PLO5"], statsVariantFilterOptions.map(\.label))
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

    func testOfflineQueuedActionLabelsEvaluationAndReducerPreservation() {
        let hero = SeatView(
            seat: 0,
            userId: 7,
            displayName: "Hero",
            stack: 1000,
            streetBet: 20,
            status: .active
        )
        let villain = SeatView(
            seat: 1,
            userId: 8,
            displayName: "Villain",
            stack: 1000,
            streetBet: 60,
            status: .active
        )
        let facingBetState = TableUiState(
            smallBlind: 10,
            bigBlind: 20,
            handId: 42,
            street: .flop,
            actingSeat: 0,
            turnToken: 9,
            seats: [hero, villain],
            currentBet: 60,
            minRaiseTo: 100,
            heroUserId: 7
        )
        var noBetState = facingBetState
        noBetState.currentBet = 20
        noBetState.minRaiseTo = 40
        noBetState.seats = [
            hero,
            SeatView(seat: 1, userId: 8, displayName: "Villain", stack: 1000, streetBet: 20, status: .active),
        ]

        // isQueueableTurnAction
        XCTAssertTrue(isQueueableTurnAction(.fold))
        XCTAssertTrue(isQueueableTurnAction(.check))
        XCTAssertTrue(isQueueableTurnAction(.call))
        XCTAssertTrue(isQueueableTurnAction(.bet))
        XCTAssertTrue(isQueueableTurnAction(.raiseTo))
        XCTAssertTrue(isQueueableTurnAction(.allIn))
        XCTAssertFalse(isQueueableTurnAction(.postStraddle))

        // formatQueuedActionLabel
        XCTAssertEqual("Fold", formatQueuedActionLabel(kind: .fold, amount: 0, state: facingBetState))
        XCTAssertEqual("Check", formatQueuedActionLabel(kind: .check, amount: 0, state: noBetState))
        XCTAssertEqual("Call 40", formatQueuedActionLabel(kind: .call, amount: 0, state: facingBetState))
        XCTAssertEqual("Call", formatQueuedActionLabel(kind: .call, amount: 0, state: noBetState))
        XCTAssertEqual("Bet 50", formatQueuedActionLabel(kind: .bet, amount: 50, state: noBetState))
        XCTAssertEqual("Raise to 120", formatQueuedActionLabel(kind: .raiseTo, amount: 120, state: facingBetState))
        XCTAssertEqual("All-In", formatQueuedActionLabel(kind: .allIn, amount: 1020, state: facingBetState))

        func q(_ kind: ActionKind, _ amount: Int64 = 0, handId: UInt64 = 42, turnToken: UInt64 = 9, label: String = "Act") -> QueuedOfflineAction {
            QueuedOfflineAction(handId: handId, turnToken: turnToken, kind: kind, amount: amount, label: label)
        }

        // Valid .send for every queueable action kind
        XCTAssertEqual(.send, evaluateQueuedOfflineAction(q(.fold, label: "Fold"), state: facingBetState))
        XCTAssertEqual(.send, evaluateQueuedOfflineAction(q(.allIn, 1020, label: "All-In"), state: facingBetState))
        XCTAssertEqual(.send, evaluateQueuedOfflineAction(q(.check, label: "Check"), state: noBetState))
        XCTAssertEqual(.send, evaluateQueuedOfflineAction(q(.call, label: "Call 40"), state: facingBetState))
        XCTAssertEqual(.send, evaluateQueuedOfflineAction(q(.bet, 40, label: "Bet 40"), state: noBetState))
        XCTAssertEqual(.send, evaluateQueuedOfflineAction(q(.raiseTo, 120, label: "Raise to 120"), state: facingBetState))

        // Discards for table lifecycle / hand / turn state changes
        var terminated = facingBetState
        terminated.tableTerminated = true
        XCTAssertEqual(
            .discard(reasonMessage: "Table ended — queued Fold discarded"),
            evaluateQueuedOfflineAction(q(.fold, label: "Fold"), state: terminated)
        )

        var paused = facingBetState
        paused.isPaused = true
        XCTAssertEqual(
            .discard(reasonMessage: "Table paused — queued Fold discarded"),
            evaluateQueuedOfflineAction(q(.fold, label: "Fold"), state: paused)
        )

        XCTAssertEqual(
            .discard(reasonMessage: "Hand moved on — queued Fold discarded"),
            evaluateQueuedOfflineAction(q(.fold, handId: 41, label: "Fold"), state: facingBetState)
        )

        XCTAssertEqual(
            .discard(reasonMessage: "Turn expired — queued Fold discarded"),
            evaluateQueuedOfflineAction(q(.fold, turnToken: 8, label: "Fold"), state: facingBetState)
        )

        var notHeroTurn = facingBetState
        notHeroTurn.actingSeat = 1
        XCTAssertEqual(
            .discard(reasonMessage: "Turn expired — queued Fold discarded"),
            evaluateQueuedOfflineAction(q(.fold, label: "Fold"), state: notHeroTurn)
        )

        // Check when facing bet, call when no bet
        if case .discard = evaluateQueuedOfflineAction(q(.check, label: "Check"), state: facingBetState) {
        } else {
            XCTFail("Expected check when facing bet to discard")
        }
        if case .discard = evaluateQueuedOfflineAction(q(.call, label: "Call"), state: noBetState) {
        } else {
            XCTFail("Expected call when no bet to discard")
        }

        // Invalid bet / raise sizing
        if case .discard = evaluateQueuedOfflineAction(q(.bet, 0, label: "Bet 0"), state: noBetState) {
        } else {
            XCTFail("Expected zero bet to discard")
        }
        if case .discard = evaluateQueuedOfflineAction(q(.bet, 10, label: "Bet 10"), state: noBetState) {
        } else {
            XCTFail("Expected sub-BB non-all-in bet to discard")
        }
        if case .discard = evaluateQueuedOfflineAction(q(.bet, 2000, label: "Bet 2000"), state: noBetState) {
        } else {
            XCTFail("Expected over-stack bet to discard")
        }
        if case .discard = evaluateQueuedOfflineAction(q(.bet, 40, label: "Bet 40"), state: facingBetState) {
        } else {
            XCTFail("Expected bet when facing a bet to discard")
        }
        if case .discard = evaluateQueuedOfflineAction(q(.raiseTo, 60, label: "Raise to 60"), state: facingBetState) {
        } else {
            XCTFail("Expected raise equal to currentBet to discard")
        }
        if case .discard = evaluateQueuedOfflineAction(q(.raiseTo, 80, label: "Raise to 80"), state: facingBetState) {
        } else {
            XCTFail("Expected sub-minRaise non-all-in raise to discard")
        }
        if case .discard = evaluateQueuedOfflineAction(q(.raiseTo, 2000, label: "Raise to 2000"), state: facingBetState) {
        } else {
            XCTFail("Expected over-stack raise to discard")
        }
        if case .discard = evaluateQueuedOfflineAction(q(.raiseTo, 120, label: "Raise to 120"), state: noBetState) {
        } else {
            XCTFail("Expected raise when no bet to call to discard")
        }
        if case .discard = evaluateQueuedOfflineAction(q(.postStraddle, 40, label: "Straddle"), state: facingBetState) {
        } else {
            XCTFail("Expected postStraddle to discard")
        }

        // Short-stack all-in exceptions for bet (< bigBlind) and raiseTo (< minRaiseTo)
        var shortStackNoBet = noBetState
        shortStackNoBet.seats[0].stack = 10
        shortStackNoBet.seats[0].streetBet = 0
        shortStackNoBet.currentBet = 0
        XCTAssertEqual(.send, evaluateQueuedOfflineAction(q(.bet, 10, label: "Bet 10"), state: shortStackNoBet))

        var shortStackFacingBet = facingBetState
        shortStackFacingBet.seats[0].stack = 60
        shortStackFacingBet.seats[0].streetBet = 20
        // maxTotalBet = 80 > currentBet (60) and < minRaiseTo (100)
        XCTAssertEqual(.send, evaluateQueuedOfflineAction(q(.raiseTo, 80, label: "Raise to 80"), state: shortStackFacingBet))

        // TableStateReducer preserves queuedOfflineAction across Snapshot and Delta
        let queued = q(.call, label: "Call 40")
        var stateWithQueued = facingBetState
        stateWithQueued.queuedOfflineAction = queued

        let afterSnapshot = TableStateReducer.reduce(
            stateWithQueued,
            ServerEnvelope(
                serverSeq: 10,
                payload: .snapshot(TableSnapshot(tableId: "1", tableName: "T", handId: 42, street: .flop, actingSeat: 0, turnToken: 9, seats: [hero, villain], currentBet: 60, minRaiseTo: 100))
            )
        )
        XCTAssertEqual(queued, afterSnapshot.queuedOfflineAction)

        let afterDelta = TableStateReducer.reduce(
            afterSnapshot,
            ServerEnvelope(
                serverSeq: 11,
                payload: .delta(TableDelta(handId: 42, kind: .chat(ChatEvent(senderSeat: 1, senderName: "Villain", content: .text("gl")))))
            )
        )
        XCTAssertEqual(queued, afterDelta.queuedOfflineAction)
    }

    func testNetworkQualityTrackerHysteresisAndOverride() {
        let tracker = NetworkQualityTracker()

        // 1. Single RTT spike (even 1100ms) stays .good; 320ms stays .good
        let spike = tracker.onPongReceived(clientTsMs: 0, nowMs: 1_100)
        XCTAssertEqual(.good, spike.quality)
        XCTAssertEqual(1_100, spike.rttMs)

        // 2. Sustained high RTT degrades after 3 consecutive degraded pongs
        let stillGood = tracker.onPongReceived(clientTsMs: 5_000, nowMs: 6_100)
        XCTAssertEqual(.good, stillGood.quality)
        let sustainedPoor = tracker.onPongReceived(clientTsMs: 10_000, nowMs: 11_100)
        XCTAssertEqual(.poor, sustainedPoor.quality)

        // Soft degrade .good -> .fair requires 3 consecutive degraded pongs (500ms)
        let fairTracker = NetworkQualityTracker()
        XCTAssertEqual(.good, fairTracker.onPongReceived(clientTsMs: 0, nowMs: 500).quality)
        XCTAssertEqual(.good, fairTracker.onPongReceived(clientTsMs: 5_000, nowMs: 5_500).quality)
        XCTAssertEqual(.fair, fairTracker.onPongReceived(clientTsMs: 10_000, nowMs: 10_500).quality)

        // Normal cross-region RTT (320ms) stays .good
        let goodTracker = NetworkQualityTracker()
        XCTAssertEqual(.good, goodTracker.onPongReceived(clientTsMs: 0, nowMs: 320).quality)
        XCTAssertEqual(.good, goodTracker.onPongReceived(clientTsMs: 5_000, nowMs: 5_320).quality)
        XCTAssertEqual(.good, goodTracker.onPongReceived(clientTsMs: 10_000, nowMs: 10_320).quality)

        // 3. Stalled in-flight ping degrades via onTick (>= 3000ms -> .fair, >= 6000ms -> .poor)
        let stallTracker = NetworkQualityTracker()
        XCTAssertEqual(.good, stallTracker.onPingSent(nowMs: 1_000).quality)
        XCTAssertEqual(.good, stallTracker.onTick(nowMs: 3_999).quality)
        XCTAssertEqual(.fair, stallTracker.onTick(nowMs: 4_000).quality)
        XCTAssertEqual(.fair, stallTracker.onTick(nowMs: 6_999).quality)
        XCTAssertEqual(.poor, stallTracker.onTick(nowMs: 7_000).quality)

        // 4. Missed pings degrade immediately even with a fast next pong
        let missTracker = NetworkQualityTracker()
        XCTAssertEqual(.good, missTracker.onPingSent(nowMs: 0).quality)
        let missed1 = missTracker.onPingSent(nowMs: 5_000)
        XCTAssertEqual(1, missed1.missedPings)
        XCTAssertEqual(.fair, missed1.quality)
        let fastAfter1 = missTracker.onPongReceived(clientTsMs: 5_000, nowMs: 5_025)
        XCTAssertEqual(1, fastAfter1.missedPings)
        XCTAssertEqual(.fair, fastAfter1.quality)

        XCTAssertEqual(.fair, missTracker.onPingSent(nowMs: 10_000).quality)
        let missed2 = missTracker.onPingSent(nowMs: 15_000)
        XCTAssertEqual(2, missed2.missedPings)
        XCTAssertEqual(.poor, missed2.quality)
        let fastAfter2 = missTracker.onPongReceived(clientTsMs: 15_000, nowMs: 15_020)
        XCTAssertEqual(2, fastAfter2.missedPings)
        XCTAssertEqual(.poor, fastAfter2.quality)

        // 5. Step-wise recovery .poor -> .fair -> .good requiring 2 consecutive clean pongs per tier
        let recoveryTracker = NetworkQualityTracker()
        XCTAssertEqual(.poor, recoveryTracker.onUnexpectedDrop(nowMs: 0).quality)
        // Simulate reconnect where drop is preserved -> starts at .fair, wait for decay first to reach .good
        // First verify direct recovery from .poor with 2 drops aged out at 60_000ms
        XCTAssertEqual(.poor, recoveryTracker.onTick(nowMs: 60_000).quality)
        XCTAssertEqual(0, recoveryTracker.onTick(nowMs: 60_000).recentDrops)
        XCTAssertEqual(.poor, recoveryTracker.onPongReceived(clientTsMs: 60_100, nowMs: 60_140).quality)
        XCTAssertEqual(.fair, recoveryTracker.onPongReceived(clientTsMs: 65_000, nowMs: 65_040).quality)
        XCTAssertEqual(.fair, recoveryTracker.onPongReceived(clientTsMs: 70_000, nowMs: 70_040).quality)
        XCTAssertEqual(.good, recoveryTracker.onPongReceived(clientTsMs: 75_000, nowMs: 75_040).quality)

        // 6. Unexpected drops decay after 60s
        let dropTracker = NetworkQualityTracker()
        let dropped = dropTracker.onUnexpectedDrop(nowMs: 1_000)
        XCTAssertEqual(1, dropped.recentDrops)
        XCTAssertEqual(.poor, dropped.quality)
        let reconnected = dropTracker.reset(preserveDrops: true)
        XCTAssertEqual(1, reconnected.recentDrops)
        XCTAssertEqual(.fair, reconnected.quality)
        XCTAssertEqual(1, dropTracker.onTick(nowMs: 60_999).recentDrops)
        XCTAssertEqual(0, dropTracker.onTick(nowMs: 61_000).recentDrops)
        // Once decayed, 2 clean pongs recover .fair -> .good
        XCTAssertEqual(.fair, dropTracker.onPongReceived(clientTsMs: 62_000, nowMs: 62_030).quality)
        XCTAssertEqual(.good, dropTracker.onPongReceived(clientTsMs: 67_000, nowMs: 67_030).quality)

        // Fresh reset without preserveDrops clears drop history
        _ = dropTracker.onUnexpectedDrop(nowMs: 70_000)
        let hardReset = dropTracker.reset(preserveDrops: false)
        XCTAssertEqual(0, hardReset.recentDrops)
        XCTAssertEqual(.good, hardReset.quality)

        // 7. TableUiState.signalQuality honors networkQualityOverride when connected
        let overrideGood = TableUiState(connectionState: .connected, rttMs: 500, networkQualityOverride: .good)
        XCTAssertEqual(.good, overrideGood.signalQuality)

        let overridePoor = TableUiState(connectionState: .connected, rttMs: 20, networkQualityOverride: .poor)
        XCTAssertEqual(.poor, overridePoor.signalQuality)

        let fallbackGood = TableUiState(connectionState: .connected, rttMs: 320, networkQualityOverride: nil)
        XCTAssertEqual(.good, fallbackGood.signalQuality)

        let fallbackFair = TableUiState(connectionState: .connected, rttMs: 500, networkQualityOverride: nil)
        XCTAssertEqual(.fair, fallbackFair.signalQuality)

        let disconnectedOverride = TableUiState(connectionState: .disconnected, rttMs: 20, networkQualityOverride: .good)
        XCTAssertEqual(.poor, disconnectedOverride.signalQuality)
    }

    func testExplainShowdownWinCoversAllRuleBranches() {
        // Empty awards -> nil
        XCTAssertNil(explainShowdownWin(awards: [], variant: .nlh, isDoubleBoard: false))

        // Split pot takes precedence even on double-board PLO4
        let splitAward = BoardPotAward(boardIndex: 0, winnerSeats: [0, 2], amountEach: 500, handDescription: "Two Pair")
        let board1Award = BoardPotAward(boardIndex: 1, winnerSeats: [1], amountEach: 500, handDescription: "Flush")
        XCTAssertEqual(
            "Exact 5-card tie — pot split evenly.",
            explainShowdownWin(awards: [splitAward, board1Award], variant: .plo4, isDoubleBoard: true)
        )

        // Double-board NLH (flag and implicit via board indices)
        let board0Award = BoardPotAward(boardIndex: 0, winnerSeats: [0], amountEach: 500, handDescription: "Flush")
        XCTAssertEqual(
            "Double-board pot: each board awards half the pot to its best 5-card hand.",
            explainShowdownWin(awards: [board0Award], variant: .nlh, isDoubleBoard: true)
        )
        XCTAssertEqual(
            "Double-board pot: each board awards half the pot to its best 5-card hand.",
            explainShowdownWin(awards: [board0Award, board1Award], variant: .nlh, isDoubleBoard: false)
        )

        // Double-board PLO4
        XCTAssertEqual(
            "Double-board PLO4: each board awards half the pot using exactly 2 hole + 3 board cards.",
            explainShowdownWin(awards: [board0Award, board1Award], variant: .plo4, isDoubleBoard: false)
        )

        // Single-board PLO4
        XCTAssertEqual(
            "PLO4 rule: every player must use exactly 2 hole cards + 3 board cards (highlighted in gold).",
            explainShowdownWin(awards: [board0Award], variant: .plo4, isDoubleBoard: false)
        )

        // Kicker-decided NLH hands
        for desc in ["High Card Ace", "Pair of Kings", "Three of a Kind, Sevens"] {
            let award = BoardPotAward(boardIndex: 0, winnerSeats: [1], amountEach: 300, handDescription: desc)
            XCTAssertEqual(
                "Best 5-card combo wins — remaining highlighted cards play as kickers.",
                explainShowdownWin(awards: [award], variant: .nlh, isDoubleBoard: false)
            )
        }

        // Standard made hands (flush, full house, straight)
        let madeHand = BoardPotAward(boardIndex: 0, winnerSeats: [3], amountEach: 800, handDescription: "Full House")
        XCTAssertEqual(
            "Best 5-card hand (highlighted in gold) takes the pot.",
            explainShowdownWin(awards: [madeHand], variant: .nlh, isDoubleBoard: false)
        )
    }

    func testSelectSessionTopSwingsCoversThresholdDistinctnessAndNoLossFallback() {
        func makeHand(id: Int64, pot: Int64, delta: Int64?) -> HandHistorySummary {
            HandHistorySummary(
                handId: id,
                handNumber: id,
                timestampMs: 1_700_000_000_000 + id,
                totalPot: pot,
                viewerNetDelta: delta,
                wentToShowdown: true,
                hasRabbitHunt: false,
                bookmarked: false
            )
        }

        // Fewer than 3 hands -> []
        XCTAssertEqual([], selectSessionTopSwings(hands: []))
        XCTAssertEqual([], selectSessionTopSwings(hands: [makeHand(id: 1, pot: 100, delta: 50)]))
        XCTAssertEqual([], selectSessionTopSwings(hands: [makeHand(id: 1, pot: 100, delta: 50), makeHand(id: 2, pot: 200, delta: -40)]))

        // Distinct 3 selections: win, loss, pot
        let mixed = [
            makeHand(id: 1, pot: 500, delta: 220),   // biggest win
            makeHand(id: 2, pot: 450, delta: -180),  // biggest swing (loss)
            makeHand(id: 3, pot: 900, delta: 0),     // biggest pot
            makeHand(id: 4, pot: 200, delta: 80),
        ]
        let swings = selectSessionTopSwings(hands: mixed)
        XCTAssertEqual(3, swings.count)
        XCTAssertEqual(3, Set(swings.map(\.hand.handId)).count)
        XCTAssertEqual("Biggest Win", swings[0].tag)
        XCTAssertEqual(1, swings[0].hand.handId)
        XCTAssertEqual("+220 chips", swings[0].statLabel)
        XCTAssertEqual("win", swings[0].toneKey)
        XCTAssertEqual("Biggest Swing", swings[1].tag)
        XCTAssertEqual(2, swings[1].hand.handId)
        XCTAssertEqual("-180 chips", swings[1].statLabel)
        XCTAssertEqual("loss", swings[1].toneKey)
        XCTAssertEqual("Biggest Pot", swings[2].tag)
        XCTAssertEqual(3, swings[2].hand.handId)
        XCTAssertEqual("Pot 900", swings[2].statLabel)
        XCTAssertEqual("pot", swings[2].toneKey)

        // No-loss fallback: omits "Biggest Swing", keeps distinct "Biggest Win" and "Biggest Pot"
        let winsOnly = [
            makeHand(id: 10, pot: 800, delta: 400), // biggest win (also largest pot)
            makeHand(id: 11, pot: 650, delta: 200), // next largest pot
            makeHand(id: 12, pot: 300, delta: 100),
        ]
        let noLossSwings = selectSessionTopSwings(hands: winsOnly)
        XCTAssertEqual(2, noLossSwings.count)
        XCTAssertEqual(2, Set(noLossSwings.map(\.hand.handId)).count)
        XCTAssertEqual("Biggest Win", noLossSwings[0].tag)
        XCTAssertEqual(10, noLossSwings[0].hand.handId)
        XCTAssertEqual("Biggest Pot", noLossSwings[1].tag)
        XCTAssertEqual(11, noLossSwings[1].hand.handId)
        XCTAssertEqual("Pot 650", noLossSwings[1].statLabel)
        XCTAssertEqual("pot", noLossSwings[1].toneKey)

        // Neutral/nil deltas only -> returns only "Biggest Pot"
        let neutralOnly = [
            makeHand(id: 20, pot: 100, delta: nil),
            makeHand(id: 21, pot: 400, delta: 0),
            makeHand(id: 22, pot: 250, delta: nil),
        ]
        let neutralSwings = selectSessionTopSwings(hands: neutralOnly)
        XCTAssertEqual(1, neutralSwings.count)
        XCTAssertEqual("Biggest Pot", neutralSwings[0].tag)
        XCTAssertEqual(21, neutralSwings[0].hand.handId)
    }

    func testTableAwardsAndRematchDecoding() throws {
        let validJson = """
        {
          "table_id": 123,
          "table_name": "Friday Awards Game",
          "total_hands": 42,
          "awards": [
            {
              "key": "table_boss",
              "title": "Table Boss",
              "subtitle": "Biggest Play Chips gain",
              "winner_user_id": 7,
              "winner_name": "Alex",
              "stat_label": "+1,420 Play Chips"
            }
          ],
          "share_url": "https://acekicker.app"
        }
        """.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(TableAwardsResponse.self, from: validJson)
        XCTAssertEqual(123, decoded.tableId)
        XCTAssertEqual("Friday Awards Game", decoded.tableName)
        XCTAssertEqual(42, decoded.totalHands)
        XCTAssertEqual(1, decoded.awards.count)
        XCTAssertEqual("table_boss", decoded.awards[0].key)
        XCTAssertEqual("Table Boss", decoded.awards[0].title)
        XCTAssertEqual(7, decoded.awards[0].winnerUserId)
        XCTAssertEqual("Alex", decoded.awards[0].winnerName)
        XCTAssertEqual("+1,420 Play Chips", decoded.awards[0].statLabel)
        XCTAssertEqual("https://acekicker.app", decoded.shareUrl)

        let minimalJson = "{}".data(using: .utf8)!
        let emptyDecoded = try JSONDecoder().decode(TableAwardsResponse.self, from: minimalJson)
        XCTAssertEqual(0, emptyDecoded.tableId)
        XCTAssertTrue(emptyDecoded.awards.isEmpty)
        XCTAssertEqual("https://acekicker.app", emptyDecoded.shareUrl)

        let rematchJson = """
        {
          "table_id": 456,
          "room_code": "ABC123",
          "table_name": "Friday Awards Game",
          "invited_count": 1
        }
        """.data(using: .utf8)!
        let rematch = try JSONDecoder().decode(RematchTableResponse.self, from: rematchJson)
        XCTAssertEqual(456, rematch.tableId)
        XCTAssertEqual("ABC123", rematch.roomCode)
        XCTAssertEqual("Friday Awards Game", rematch.tableName)
        XCTAssertEqual(1, rematch.invitedCount)
    }

    func testComputeRailModeSummary() {
        let p1 = SeatView(seat: 0, userId: 10, displayName: "Alex", stack: 5_000, status: .active)
        let p2 = SeatView(seat: 1, userId: 20, displayName: "Sam", stack: 12_400, status: .active)
        let p3 = SeatView(seat: 2, userId: 30, displayName: "Mia", stack: 3_200, status: .active)

        // Non-tournament -> nil
        let cashState = TableUiState(seats: [p1, p2], heroUserId: 99, isTournamentMode: false)
        XCTAssertNil(computeRailModeSummary(state: cashState))

        // Seated hero -> nil
        let seatedHeroState = TableUiState(seats: [p1, p2], heroUserId: 10, isTournamentMode: true)
        XCTAssertNil(computeRailModeSummary(state: seatedHeroState))

        // Terminated tournament -> nil
        let endedState = TableUiState(tableTerminated: true, seats: [p1, p2], heroUserId: 99, isTournamentMode: true)
        XCTAssertNil(computeRailModeSummary(state: endedState))

        // Busted tournament spectator -> returns chip leader & isFinalTable
        let railState = TableUiState(seats: [p1, p2, p3], heroUserId: 99, isTournamentMode: true)
        let summary = computeRailModeSummary(state: railState)
        XCTAssertEqual(
            RailModeSummary(leaderName: "Sam", leaderStack: 12_400, activePlayerCount: 3, isFinalTable: true),
            summary
        )

        // 10 seated players -> isFinalTable is false
        let tenSeats = (0..<10).map { idx in
            SeatView(seat: idx, userId: Int64(idx + 1), displayName: "P\(idx)", stack: Int64((idx + 1) * 100), status: .active)
        }
        let tenState = TableUiState(seats: tenSeats, heroUserId: 99, isTournamentMode: true)
        let tenSummary = computeRailModeSummary(state: tenState)
        XCTAssertEqual(false, tenSummary?.isFinalTable)
        XCTAssertEqual("P9", tenSummary?.leaderName)
        XCTAssertEqual(1_000, tenSummary?.leaderStack)
    }

    func testClubGameScheduleAndRsvpDecoding() throws {
        let json = """
        {
          "schedules": [
            {
              "id": 77,
              "club_id": 12,
              "title": "Friday Night Hold'em",
              "variant": "PLO4",
              "small_blind": 25,
              "big_blind": 50,
              "max_seats": 9,
              "scheduled_start_ms": 1766563200000,
              "recurrence": "weekly",
              "in_count": 6,
              "maybe_count": 2,
              "out_count": 1,
              "viewer_rsvp": "in",
              "can_manage": true
            }
          ]
        }
        """.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(ClubSchedulesResponse.self, from: json)
        XCTAssertEqual(1, decoded.schedules.count)
        let s = decoded.schedules[0]
        XCTAssertEqual(77, s.id)
        XCTAssertEqual(12, s.clubId)
        XCTAssertEqual("Friday Night Hold'em", s.title)
        XCTAssertEqual("PLO4", s.variant)
        XCTAssertEqual(25, s.smallBlind)
        XCTAssertEqual(50, s.bigBlind)
        XCTAssertEqual(9, s.maxSeats)
        XCTAssertEqual(1766563200000, s.scheduledStartMs)
        XCTAssertEqual("weekly", s.recurrence)
        XCTAssertEqual(6, s.inCount)
        XCTAssertEqual(2, s.maybeCount)
        XCTAssertEqual(1, s.outCount)
        XCTAssertEqual("in", s.viewerRsvp)
        XCTAssertTrue(s.canManage)

        let minimal = "{}".data(using: .utf8)!
        let empty = try JSONDecoder().decode(ClubSchedulesResponse.self, from: minimal)
        XCTAssertTrue(empty.schedules.isEmpty)

        let cancelled = try JSONDecoder().decode(
            CancelClubScheduleResponse.self,
            from: "{\"cancelled\":true}".data(using: .utf8)!
        )
        XCTAssertTrue(cancelled.cancelled)
    }

    func testClubScheduleHelpersQuickTimesAutoTitleAndValidation() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let usLocale = Locale(identifier: "en_US_POSIX")
        // Thursday, Dec 24, 2026 14:15:00 UTC
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 14, minute: 15))!
        let nowMs = Int64(now.timeIntervalSince1970 * 1000.0)

        let defaultFri = defaultClubScheduleStartDate(now: now, calendar: cal)
        XCTAssertTrue(defaultFri > now)
        XCTAssertEqual(6, cal.component(.weekday, from: defaultFri))
        XCTAssertEqual(21, cal.component(.hour, from: defaultFri))

        let quickOptions = buildScheduleQuickTimeOptions(now: now, calendar: cal)
        XCTAssertEqual(4, quickOptions.count)
        XCTAssertEqual("Tonight 8 PM", quickOptions[0].label)
        XCTAssertEqual("Tomorrow 8 PM", quickOptions[1].label)
        XCTAssertEqual("Fri 9 PM", quickOptions[2].label)
        XCTAssertEqual("Sat 9 PM", quickOptions[3].label)
        for option in quickOptions {
            XCTAssertTrue(option.date > now, "\(option.label) should be in the future")
        }

        let lateNow = cal.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 20, minute: 10))!
        let lateOptions = buildScheduleQuickTimeOptions(now: lateNow, calendar: cal)
        XCTAssertEqual("In 2 hrs", lateOptions[0].label)
        XCTAssertTrue(lateOptions[0].date > lateNow)

        XCTAssertEqual(
            "Friday Night PLO4",
            formatAutoScheduleTitle(date: defaultFri, variant: "plo4", calendar: cal, locale: usLocale)
        )
        XCTAssertEqual(
            "Thursday Afternoon NLH",
            formatAutoScheduleTitle(date: now, variant: "NLH", calendar: cal, locale: usLocale)
        )

        let friMs = Int64(defaultFri.timeIntervalSince1970 * 1000.0)
        // Non-2x custom blinds (2/5) pass
        XCTAssertNil(
            validateClubScheduleInput(
                title: "Friday Night NLH",
                smallBlind: 2,
                bigBlind: 5,
                maxSeats: 9,
                scheduledStartMs: friMs,
                nowMs: nowMs
            )
        )
        XCTAssertNotNil(validateClubScheduleInput(title: "A", smallBlind: 5, bigBlind: 10, maxSeats: 6, scheduledStartMs: friMs, nowMs: nowMs))
        XCTAssertNotNil(validateClubScheduleInput(title: String(repeating: "x", count: 81), smallBlind: 5, bigBlind: 10, maxSeats: 6, scheduledStartMs: friMs, nowMs: nowMs))
        XCTAssertNotNil(validateClubScheduleInput(title: "Valid", smallBlind: 10, bigBlind: 5, maxSeats: 6, scheduledStartMs: friMs, nowMs: nowMs))
        XCTAssertNotNil(validateClubScheduleInput(title: "Valid", smallBlind: 0, bigBlind: 10, maxSeats: 6, scheduledStartMs: friMs, nowMs: nowMs))
        XCTAssertNotNil(validateClubScheduleInput(title: "Valid", smallBlind: 5, bigBlind: 10, maxSeats: 10, scheduledStartMs: friMs, nowMs: nowMs))
        XCTAssertNotNil(validateClubScheduleInput(title: "Valid", smallBlind: 5, bigBlind: 10, maxSeats: 6, scheduledStartMs: nowMs - 1000, nowMs: nowMs))
    }

    func testBroadcastStoryCardDataMatchupRitAndMuckedFallbacks() {
        let forbidden = ["rake", "real money", "cashout", "payout", "settlement", "withdraw", "deposit", "agent", "union"]
        let pWinner = ReplayParticipant(
            seat: 0, userId: 1, displayName: "Shekhar", avatarId: nil,
            startingStack: 2000, endingStack: 3420, netDelta: 1420,
            holeCards: [51, 38], revealedMask: 3
        )
        let pRunner = ReplayParticipant(
            seat: 1, userId: 2, displayName: "Vikram", avatarId: nil,
            startingStack: 2000, endingStack: 580, netDelta: -1420,
            holeCards: [24, 11], revealedMask: 3
        )
        let pThird = ReplayParticipant(
            seat: 2, userId: 3, displayName: "Rohan", avatarId: nil,
            startingStack: 1000, endingStack: 600, netDelta: -400,
            holeCards: [49, 36], revealedMask: 3
        )
        let cooler = HandReplayView(
            handId: 48,
            tableId: 7,
            variant: "NLH",
            smallBlind: 10,
            bigBlind: 20,
            totalPot: 2840,
            winnerNames: ["Shekhar"],
            winningHand: "Full House (Aces full of Sevens)",
            winningCards: [51, 38, 12, 18, 31],
            boardA: [12, 18, 39, 31, 7],
            boardB: nil,
            rabbitHuntCards: [],
            participants: [pWinner, pRunner, pThird],
            timeline: [
                ReplayTimelineEvent(street: "preflop", kind: "raise", seat: 0, amount: 60),
                ReplayTimelineEvent(street: "preflop", kind: "raise_to", seat: 1, amount: 180),
                ReplayTimelineEvent(street: "river", kind: "all_in", seat: 0, amount: 1200),
            ],
            anonymized: false,
            textSummary: ""
        )
        let data = HandStoryCardData.from(replay: cooler, heroUserId: 1)
        XCTAssertEqual("MONSTER POT \u{2022} 142 BB", data.headlineRibbon)
        XCTAssertEqual("NLH 10/20 \u{2022} HAND #48", data.stakesLine)
        XCTAssertEqual("2,840", data.potChipsFormatted)
        XCTAssertEqual("142 BB", data.potBbLabel)
        XCTAssertEqual("Shekhar", data.winnerDisplayName)
        XCTAssertEqual("Vikram", data.runnerUpName)
        XCTAssertEqual([24, 11], data.runnerUpHoleCards)
        XCTAssertEqual(1, data.extraShowdownOpponents)
        XCTAssertFalse(data.runnerUpHandLabel.isEmpty)
        XCTAssertEqual("3-Bet Preflop \u{2192} All-In River", data.actionLine)
        for term in forbidden {
            XCTAssertFalse(data.headlineRibbon.lowercased().contains(term))
            XCTAssertFalse(data.potSubtitle.lowercased().contains(term))
        }

        // Run It Twice
        var rit = cooler
        rit.boardB = [12, 18, 39, 31, 24]
        rit.boardAWinnerNames = ["Shekhar"]
        rit.boardBWinnerNames = ["Vikram"]
        rit.winningHandB = "Full House (Kings full of Sevens)"
        rit.participants = [
            ReplayParticipant(seat: 0, userId: 1, displayName: "Shekhar", avatarId: nil, startingStack: 2000, endingStack: 2000, netDelta: 0, holeCards: [51, 38], revealedMask: 3),
            ReplayParticipant(seat: 1, userId: 2, displayName: "Vikram", avatarId: nil, startingStack: 2000, endingStack: 2000, netDelta: 0, holeCards: [24, 11], revealedMask: 3),
        ]
        let ritData = HandStoryCardData.from(replay: rit)
        XCTAssertTrue(ritData.hasBoardB)
        XCTAssertEqual("RUN IT TWICE \u{2022} 142 BB", ritData.headlineRibbon)
        XCTAssertEqual("Vikram", ritData.runnerUpName)
        XCTAssertNil(ritData.actionLine)

        // Won without showdown (mucked)
        var mucked = cooler
        mucked.totalPot = 300
        mucked.winningHand = "Won without showdown"
        mucked.participants = [
            ReplayParticipant(seat: 0, userId: 1, displayName: "Shekhar", avatarId: nil, startingStack: 2000, endingStack: 2150, netDelta: 150, holeCards: [51, 38], revealedMask: 3),
            ReplayParticipant(seat: 1, userId: 2, displayName: "Vikram", avatarId: nil, startingStack: 2000, endingStack: 1850, netDelta: -150, holeCards: [nil, nil], revealedMask: 0),
        ]
        mucked.timeline = []
        let muckedData = HandStoryCardData.from(replay: mucked)
        XCTAssertNil(muckedData.runnerUpName)
        XCTAssertTrue(muckedData.runnerUpHoleCards.isEmpty)
        XCTAssertEqual("HAND OF THE NIGHT", muckedData.headlineRibbon)

        for rankIdx in 0...8 {
            let specs = storyCardPipSpecs(rankIndex: rankIdx)
            XCTAssertEqual(rankIdx + 2, specs.count)
            for pip in specs {
                XCTAssertTrue((0.30...0.70).contains(pip.x))
                XCTAssertTrue((0.18...0.82).contains(pip.y))
            }
        }
        XCTAssertTrue(storyCardPipSpecs(rankIndex: 12).isEmpty)

        // Ace Kicker Easter egg ribbon + kicker-first labels
        var aceKicker = cooler
        aceKicker.totalPot = 400
        aceKicker.winningHand = "One Pair"
        aceKicker.boardA = [5, 18, 37, 45, 0] // 7c 7d Kh 8s 2c
        aceKicker.participants = [
            ReplayParticipant(seat: 0, userId: 1, displayName: "Shekhar", avatarId: nil, startingStack: 2000, endingStack: 2200, netDelta: 200, holeCards: [51, 14], revealedMask: 3),
            ReplayParticipant(seat: 1, userId: 2, displayName: "Vikram", avatarId: nil, startingStack: 2000, endingStack: 1800, netDelta: -200, holeCards: [49, 15], revealedMask: 3),
        ]
        aceKicker.timeline = []
        let akData = HandStoryCardData.from(replay: aceKicker)
        XCTAssertEqual("ACE KICKER! \u{2022} 20 BB", akData.headlineRibbon)
        XCTAssertEqual("Board Pair of Sevens \u{2022} Ace kicker", akData.handRankLabel)
        XCTAssertEqual("Board Pair of Sevens \u{2022} Queen kicker", akData.runnerUpHandLabel)

        var boardQuads = aceKicker
        boardQuads.totalPot = 200
        boardQuads.winningHand = "Four of a Kind"
        boardQuads.boardA = [5, 18, 31, 44, 1] // 7c 7d 7h 7s 3c
        boardQuads.participants = [
            ReplayParticipant(seat: 0, userId: 1, displayName: "Shekhar", avatarId: nil, startingStack: 2000, endingStack: 2100, netDelta: 100, holeCards: [51, 13], revealedMask: 3),
            ReplayParticipant(seat: 1, userId: 2, displayName: "Vikram", avatarId: nil, startingStack: 2000, endingStack: 1900, netDelta: -100, holeCards: [49, 15], revealedMask: 3),
        ]
        let bqData = HandStoryCardData.from(replay: boardQuads)
        XCTAssertEqual("ACE KICKER!", bqData.headlineRibbon)
        XCTAssertEqual("Board Quads \u{2022} Ace kicker", bqData.handRankLabel)
    }

    func testFormatYourTurnAlertCopy() {
        let callCopy = formatYourTurnAlertCopy(tableName: "Home Game", toCall: 250, remainingSeconds: 18)
        XCTAssertEqual("Your Turn at Home Game", callCopy.title)
        XCTAssertEqual("250 Play Chips to call • 18s left to act.", callCopy.body)

        let checkCopy = formatYourTurnAlertCopy(tableName: "   ", toCall: 0, remainingSeconds: 0)
        XCTAssertEqual("Your Turn at your table", checkCopy.title)
        XCTAssertEqual("Check or bet — tap to return to the table.", checkCopy.body)
    }

    func testResolveNotificationDeepLinkWave3Kinds() {
        XCTAssertEqual(
            .openTable(tableId: 404),
            resolveNotificationDeepLink(kind: "YOUR_TURN", clubId: 12, tableId: 404)
        )
        XCTAssertEqual(
            .openClubDetail(clubId: 12),
            resolveNotificationDeepLink(kind: "YOUR_TURN", clubId: 12, tableId: nil)
        )
        XCTAssertEqual(
            .openClubDetail(clubId: 12),
            resolveNotificationDeepLink(kind: "CLUB_GAME_SCHEDULED", clubId: 12, tableId: nil)
        )
        XCTAssertEqual(
            .openClubDetail(clubId: 12),
            resolveNotificationDeepLink(kind: "CLUB_GAME_REMINDER", clubId: 12, tableId: nil)
        )
        XCTAssertEqual(
            .openClubs,
            resolveNotificationDeepLink(kind: "CLUB_GAME_REMINDER", clubId: nil, tableId: nil)
        )
    }

    func testEncodeLiveActivityCardCodesAndPrefDefault() {
        let cards = [PokerCard(51), PokerCard(37), PokerCard(21), PokerCard(7), PokerCard(0), PokerCard(1)]
        XCTAssertEqual(["As", "Kh", "Td", "9c", "2c"], encodeLiveActivityCardCodes(cards, maxCount: 5))
        XCTAssertEqual(["As", "Kh", "Td", "9c"], encodeLiveActivityCardCodes(cards, maxCount: 4))

        let suiteName = "clubpoker.live_activity_pref.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = UserPreferencesStore(defaults: defaults)
        XCTAssertTrue(store.loadDisplayPrefs().showLiveActivityCards)
        store.setShowLiveActivityCards(false)
        XCTAssertFalse(store.loadDisplayPrefs().showLiveActivityCards)
    }

    func testComputeCanRaiseGuardsAllInOpponents() {
        let hero = SeatView(seat: 0, userId: 1, stack: 1000, streetBet: 100, status: .active, holeCardCount: 2)

        // Heads-up opponent all-in -> cannot raise
        let huAllIn = SeatView(seat: 1, userId: 2, stack: 0, streetBet: 500, status: .allIn, holeCardCount: 2)
        XCTAssertFalse(computeCanRaise(maxTotal: 1100, currentBet: 500, heroSeat: 0, seats: [hero, huAllIn]))

        // 3-way: 1 all-in + 1 active opponent with chips behind -> can raise
        let activeOpp = SeatView(seat: 2, userId: 3, stack: 600, streetBet: 500, status: .active, holeCardCount: 2)
        XCTAssertTrue(computeCanRaise(maxTotal: 1100, currentBet: 500, heroSeat: 0, seats: [hero, huAllIn, activeOpp]))

        // 3-way: 2 opponents both all-in -> cannot raise
        let secondAllIn = SeatView(seat: 2, userId: 3, stack: 0, streetBet: 500, status: .allIn, holeCardCount: 2)
        XCTAssertFalse(computeCanRaise(maxTotal: 1100, currentBet: 500, heroSeat: 0, seats: [hero, huAllIn, secondAllIn]))

        // Folded opponent with chips -> cannot raise
        let foldedOpp = SeatView(seat: 2, userId: 3, stack: 900, streetBet: 0, status: .folded, holeCardCount: 0)
        XCTAssertFalse(computeCanRaise(maxTotal: 1100, currentBet: 500, heroSeat: 0, seats: [hero, huAllIn, foldedOpp]))

        // Sitting-out opponent with chips -> cannot raise
        let sittingOutOpp = SeatView(seat: 2, userId: 3, stack: 900, streetBet: 0, status: .sittingOut, holeCardCount: 0)
        XCTAssertFalse(computeCanRaise(maxTotal: 1100, currentBet: 500, heroSeat: 0, seats: [hero, huAllIn, sittingOutOpp]))

        // Hero cannot exceed currentBet -> cannot raise even with active opponent
        XCTAssertFalse(computeCanRaise(maxTotal: 500, currentBet: 500, heroSeat: 0, seats: [hero, activeOpp]))

        // Active seat with stack but no cards and no street bet -> cannot raise
        let waitingOpp = SeatView(seat: 2, userId: 3, stack: 900, streetBet: 0, status: .active, holeCardCount: 0)
        XCTAssertFalse(computeCanRaise(maxTotal: 1100, currentBet: 500, heroSeat: 0, seats: [hero, huAllIn, waitingOpp]))
    }

    func testTableFloorAndCoHostPermissionMatrix() {
        let coHost = TableUiState(
            ownerId: 10,
            canTerminate: false,
            serverCanManageFloor: true,
            serverCanManageCoHosts: false,
            coHostUserIds: [20],
            heroUserId: 20
        )
        XCTAssertTrue(coHost.canManageTable)
        XCTAssertFalse(coHost.canEndTable)
        XCTAssertFalse(coHost.canManageCoHosts)

        let fundingOnly = TableUiState(
            ownerId: 10,
            canTerminate: false,
            serverCanManageFloor: false,
            serverCanManageCoHosts: false,
            heroUserId: 10
        )
        XCTAssertTrue(fundingOnly.isFundingOwner)
        XCTAssertFalse(fundingOnly.canManageTable)

        let legacy = TableUiState(
            ownerId: 10,
            canTerminate: false,
            serverCanManageFloor: nil,
            heroUserId: 10
        )
        XCTAssertTrue(legacy.canManageTable)

        var quickSeat = TableUiState(
            ownerId: 10,
            canTerminate: true,
            serverCanManageFloor: true,
            serverCanManageCoHosts: true,
            isQuickSeat: true,
            heroUserId: 10
        )
        XCTAssertFalse(quickSeat.canManageTable)
        XCTAssertFalse(quickSeat.canEndTable)
        XCTAssertFalse(quickSeat.canManageCoHosts)

        quickSeat.isQuickSeat = false
        quickSeat.isTournamentMode = true
        XCTAssertFalse(quickSeat.canManageTable)
        XCTAssertFalse(quickSeat.canEndTable)
        XCTAssertFalse(quickSeat.canManageCoHosts)
    }

    func testExtractsGameScheduleInviteCodesAcrossHostsAndCustomSchemes() {
        XCTAssertEqual(extractGameScheduleInviteCode("https://acekicker.app/game/abcd2345"), "ABCD2345")
        XCTAssertEqual(extractGameScheduleInviteCode("https://staging.acekicker.app/game/WXYZ6789"), "WXYZ6789")
        XCTAssertEqual(extractGameScheduleInviteCode("clubpoker://game/game2345"), "GAME2345")
        XCTAssertEqual(extractGameScheduleInviteCode("acekicker://game/game6789"), "GAME6789")
        XCTAssertNil(extractGameScheduleInviteCode("https://evil.example/game/ABCD2345"))
        XCTAssertNil(extractGameScheduleInviteCode("https://acekicker.app/game/bad!"))
        XCTAssertNil(extractGameScheduleInviteCode("https://acekicker.app/tourney/ABCD2345"))
    }

    func testTableHostIdentificationAndCoHostToggleEligibility() {
        let clubState = TableUiState(
            ownerId: 1,
            clubId: 99,
            serverCanManageFloor: true,
            serverCanManageCoHosts: true,
            coHostUserIds: [20],
            launchedByUserId: 20,
            launchedByName: "MemberHost",
            clubManagerUserIds: [1, 5],
            heroUserId: 1
        )
        XCTAssertTrue(clubState.isTableHostUser(20))
        XCTAssertFalse(clubState.isTableHostUser(5))
        XCTAssertTrue(clubState.canToggleCoHost(for: 20))
        XCTAssertFalse(clubState.canToggleCoHost(for: 1))
        XCTAssertFalse(clubState.canToggleCoHost(for: 5))
        XCTAssertTrue(clubState.canToggleCoHost(for: 30))

        var privateState = clubState
        privateState.clubId = nil
        privateState.clubManagerUserIds = []
        XCTAssertTrue(privateState.isTableHostUser(20))
        XCTAssertFalse(privateState.canToggleCoHost(for: 20))
        XCTAssertTrue(privateState.canToggleCoHost(for: 30))

        var quickSeat = clubState
        quickSeat.isQuickSeat = true
        XCTAssertFalse(quickSeat.isTableHostUser(20))
        XCTAssertFalse(quickSeat.canToggleCoHost(for: 30))
    }

    func testStatGlossaryCoverageComplianceAndSmallSampleGuidance() {
        let requiredKeys = [
            "hands", "vpip", "pfr", "bb_per_100", "af", "afq", "wtsd", "wsd", "wwsf",
            "archetype", "sample_confidence",
            "profit_split", "showdown_bb_per_100", "non_showdown_bb_per_100", "recent_showdowns",
            "preflop_frequencies", "threebet", "fold_to_3bet", "fourbet", "limp", "limp_fold",
            "ats", "fold_bb_steal", "squeeze", "straddle",
            "postflop_frequencies", "saw_flop", "cbet_flop", "fold_cbet_flop", "xr_flop",
            "turn_barrel", "fold_turn", "river_bet", "fold_river", "donk_flop",
            "river_bluff", "rit_accept", "bet_sizing",
            "positions", "stack_depth", "top_leaks", "h2h", "h2h_net_chips", "h2h_3bet", "h2h_cbet_win",
            "tournament_career", "itm", "wins", "avg_rank", "chip_prizes", "kos", "bounties",
            "entries", "rebuys_addons",
        ]
        for key in requiredKeys {
            guard let entry = StatGlossary.byKey(key) else {
                return XCTFail("Missing glossary key: \(key)")
            }
            XCTAssertFalse(entry.badge.isEmpty, "Blank badge for \(key)")
            XCTAssertFalse(entry.fullName.isEmpty, "Blank fullName for \(key)")
            XCTAssertFalse(entry.summary.isEmpty, "Blank summary for \(key)")
            XCTAssertFalse(entry.typicalRange.isEmpty, "Blank typicalRange for \(key)")
            XCTAssertFalse(entry.tip.isEmpty, "Blank tip for \(key)")
        }

        let banned = ["rake", "real money", "cashout", "agent", "union", "payout", "withdraw", "deposit", "settlement"]
        for entry in StatGlossary.entries {
            let haystack = "\(entry.fullName) \(entry.summary) \(entry.typicalRange) \(entry.tip)".lowercased()
            for term in banned {
                XCTAssertFalse(haystack.contains(term), "Found banned term '\(term)' in \(entry.key)")
            }
        }

        let earlyBb = StatGlossary.interpretValue(key: "bb_per_100", numericValue: 310.0, handsDealt: 18)
        XCTAssertNotNil(earlyBb)
        XCTAssertTrue(earlyBb!.localizedCaseInsensitiveContains("Early sample"))

        let strongBb = StatGlossary.interpretValue(key: "bb_per_100", numericValue: 12.5, handsDealt: 500)
        XCTAssertNotNil(strongBb)
        XCTAssertTrue(strongBb!.localizedCaseInsensitiveContains("strong"))

        let balancedVpip = StatGlossary.interpretValue(key: "vpip", numericValue: 24.0)
        XCTAssertNotNil(balancedVpip)
        XCTAssertTrue(balancedVpip!.localizedCaseInsensitiveContains("Balanced"))

        let hint = StatGlossary.smallSampleHint(handsDealt: 18, bbPer100: 310.0)
        XCTAssertNotNil(hint)
        XCTAssertTrue(hint!.contains("18"))
        XCTAssertTrue(hint!.contains("+310"))
        XCTAssertTrue(hint!.contains("+5 to +15"))

        XCTAssertNil(StatGlossary.smallSampleHint(handsDealt: 0, bbPer100: 0.0))
        XCTAssertNil(StatGlossary.smallSampleHint(handsDealt: 120, bbPer100: 12.0))
    }

    func testClubMemberNicknameLockDefaultAndSuggestionsParsing() throws {
        let member = ClubMemberView(
            userId: 42,
            nickname: "BossMan",
            role: "Member",
            status: "Active"
        )
        XCTAssertFalse(member.nicknameLocked)

        let raw = """
        {"code":"club_nickname_taken","message":"That nickname is already taken.","suggestions":["BossMan 2","BossManPro","BossAce"]}
        """
        let obj = try MiniJson.parseObject(raw)
        XCTAssertEqual(obj.optStringList("suggestions"), ["BossMan 2", "BossManPro", "BossAce"])
    }

    func testTimeZoneCountrySearchKeywords() {
        XCTAssertTrue(timeZoneSearchKeywords("Asia/Kolkata").contains("india"))
        XCTAssertTrue(timeZoneSearchKeywords("Europe/London").contains("uk"))
        XCTAssertTrue(timeZoneSearchKeywords("America/Los_Angeles").contains("usa"))
        XCTAssertEqual(timeZoneSearchKeywords("Mars/Olympus"), "")
    }

    func testSmartEventTimeDstNoteCalendarIcsAndLegacyScheduleDecoding() throws {
        let laTz = TimeZone(identifier: "America/Los_Angeles")!
        let nyTz = TimeZone(identifier: "America/New_York")!
        // 2026-12-26T05:00:00Z == Fri Dec 25, 2026 9:00 PM PST == Sat Dec 26, 2026 12:00 AM EST
        let eventMs: Int64 = 1_798_261_200_000
        let nowMs: Int64 = eventMs - 45 * 60_000

        let sameZone = formatSmartEventTime(
            scheduledStartMs: eventMs,
            eventTimeZoneId: "America/Los_Angeles",
            viewerTimeZone: laTz,
            nowMs: nowMs,
            locale: Locale(identifier: "en_US_POSIX")
        )
        XCTAssertFalse(sameZone.isCrossTimezone)
        XCTAssertNil(sameZone.hostZoneNote)
        XCTAssertTrue(sameZone.primaryLocalLabel.contains("9:00 PM PST"))
        XCTAssertEqual(sameZone.countdownLabel, "In 45m")
        XCTAssertTrue(sameZone.shareLabel.contains("9:00 PM PST (UTC-8)"))

        let crossZone = formatSmartEventTime(
            scheduledStartMs: eventMs,
            eventTimeZoneId: "America/Los_Angeles",
            viewerTimeZone: nyTz,
            nowMs: nowMs,
            locale: Locale(identifier: "en_US_POSIX")
        )
        XCTAssertTrue(crossZone.isCrossTimezone)
        XCTAssertTrue(crossZone.primaryLocalLabel.contains("12:00 AM EST"))
        XCTAssertEqual(crossZone.hostZoneNote, "Host: Fri 9:00 PM PST")

        // DST spring-forward boundary in America/Los_Angeles (2026-03-08 09:30Z -> 10:30Z)
        let dstBoundary = Date(timeIntervalSince1970: 1_772_964_000) // 2026-03-08T10:00:00Z
        let dstNote = detectDstTransitionNote(date: dstBoundary, timeZone: laTz)
        XCTAssertNotNil(dstNote)
        XCTAssertTrue(dstNote!.contains("spring forward"))

        // RFC 5545 calendar.ics helper
        let ics = buildCalendarIcsString(
            uid: "game-1@acekicker.app",
            title: "Friday, Play Chips",
            description: "Line 1\nLine 2; semi",
            startMs: eventMs,
            durationMs: 2 * 3_600_000,
            isWeekly: true,
            inviteUrl: "https://acekicker.app/game/ABCDEFGH",
            nowMs: 1_798_000_000_000
        )
        XCTAssertTrue(ics.contains("BEGIN:VCALENDAR\r\n"))
        XCTAssertTrue(ics.contains("DTSTART:20261226T050000Z\r\n"))
        XCTAssertTrue(ics.contains("DTEND:20261226T070000Z\r\n"))
        XCTAssertTrue(ics.contains("RRULE:FREQ=WEEKLY\r\n"))
        XCTAssertTrue(ics.contains("SUMMARY:Friday\\, Play Chips\r\n"))
        XCTAssertTrue(ics.contains("DESCRIPTION:Line 1\\nLine 2\\; semi\r\n"))
        XCTAssertTrue(ics.contains("URL:https://acekicker.app/game/ABCDEFGH\r\n"))
        XCTAssertTrue(ics.contains("TRIGGER:-PT15M\r\n"))
        XCTAssertTrue(ics.hasSuffix("END:VCALENDAR\r\n"))

        // Backward-compatible schedule decoding without timezone defaults to UTC
        let legacyJson = Data("""
        {"id":1,"club_id":2,"title":"Legacy Game","variant":"NLH","small_blind":5,"big_blind":10,"max_seats":9,"scheduled_start_ms":1798261200000,"recurrence":"once"}
        """.utf8)
        let decoded = try JSONDecoder().decode(ClubGameSchedule.self, from: legacyJson)
        XCTAssertEqual(decoded.timezone, "UTC")
        XCTAssertNil(decoded.launchedTableId)
        XCTAssertFalse(decoded.isLive)

        let now: Int64 = 1_800_000_000_000
        let liveJson = Data("""
        {"id":10,"club_id":2,"title":"Live Game","variant":"NLH","small_blind":10,"big_blind":20,"max_seats":6,"scheduled_start_ms":\(now - 5 * 3_600_000),"recurrence":"once","timezone":"UTC","launched_table_id":77}
        """.utf8)
        let live = try JSONDecoder().decode(ClubGameSchedule.self, from: liveJson)
        XCTAssertEqual(live.launchedTableId, 77)
        XCTAssertTrue(live.isLive)

        var unlaunchedRecent = live
        unlaunchedRecent.id = 11
        unlaunchedRecent.launchedTableId = nil
        unlaunchedRecent.scheduledStartMs = now - 3_600_000

        var unlaunchedExpired = live
        unlaunchedExpired.id = 12
        unlaunchedExpired.launchedTableId = nil
        unlaunchedExpired.scheduledStartMs = now - 3 * 3_600_000

        var weeklyOld = live
        weeklyOld.id = 13
        weeklyOld.launchedTableId = nil
        weeklyOld.recurrence = "weekly"
        weeklyOld.scheduledStartMs = now - 4 * 3_600_000

        let visible = filterVisibleClubSchedules([live, unlaunchedRecent, unlaunchedExpired, weeklyOld], nowMs: now)
        XCTAssertEqual(visible.map(\.id), [10, 11, 13])

        XCTAssertEqual(
            "Friday Night PLO5",
            formatAutoScheduleTitle(
                date: Date(timeIntervalSince1970: 1_798_261_200),
                variant: "plo5",
                calendar: {
                    var cal = Calendar(identifier: .gregorian)
                    cal.timeZone = TimeZone(identifier: "America/Los_Angeles")!
                    return cal
                }(),
                locale: Locale(identifier: "en_US_POSIX")
            )
        )
        XCTAssertEqual(["NLH", "PLO4", "PLO5", "ROE"], RemoteQuickSeatConfig().variants)
        XCTAssertTrue(TableLaunchVariant.allCases.contains(.plo5))

        // Unknown future Remote Config variants (e.g. PLO6) are filtered out cleanly
        let futureVariantsJson = Data("""
        {"variants":["nlh","plo5","plo6","short_deck"],"default_variant":"plo6"}
        """.utf8)
        let filteredCfg = try JSONDecoder().decode(RemoteQuickSeatConfig.self, from: futureVariantsJson)
        XCTAssertEqual(["NLH", "PLO5"], filteredCfg.variants)
        XCTAssertEqual("NLH", filteredCfg.defaultVariant)

        // When all decoded variants are unknown, fall back to client-supported defaults
        let onlyUnknownJson = Data("""
        {"variants":["plo6"],"default_variant":"plo6"}
        """.utf8)
        let fallbackCfg = try JSONDecoder().decode(RemoteQuickSeatConfig.self, from: onlyUnknownJson)
        XCTAssertEqual(["NLH", "PLO4", "PLO5", "ROE"], fallbackCfg.variants)
        XCTAssertEqual("NLH", fallbackCfg.defaultVariant)
    }
}
