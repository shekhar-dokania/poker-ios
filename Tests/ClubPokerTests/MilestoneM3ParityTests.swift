import XCTest
@testable import ClubPoker
@testable import ClubPokerCore

final class MilestoneM3ParityTests: XCTestCase {

    // MARK: - Proto Codecs (Item 6 & Item 10)

    func testActivateTimebankClientEnvelopeRoundTrip() throws {
        let encoded = ProtoCodec.encodeActivateTimebank(
            clientMsgId: 91,
            handId: 777,
            turnToken: 19
        )
        let decoded = try ProtoCodec.decodeClientEnvelope(encoded)
        XCTAssertEqual(91, decoded.clientMsgId)
        XCTAssertEqual(
            .activateTimebank(ActivateTimebankCmd(handId: 777, turnToken: 19)),
            decoded.payload
        )

        let viaEnvelope = ProtoCodec.encodeClientEnvelope(
            ClientEnvelope(clientMsgId: 92, payload: .activateTimebank(ActivateTimebankCmd(handId: 888, turnToken: 21)))
        )
        let decoded2 = try ProtoCodec.decodeClientEnvelope(viaEnvelope)
        XCTAssertEqual(92, decoded2.clientMsgId)
        XCTAssertEqual(
            .activateTimebank(ActivateTimebankCmd(handId: 888, turnToken: 21)),
            decoded2.payload
        )
    }

    func testSnapshotPostHandRemainingMsAndTimebankActiveDecode() throws {
        func appendVarint(_ value: UInt64, to data: inout Data) {
            var v = value
            while true {
                if (v & ~0x7F) == 0 {
                    data.append(UInt8(v))
                    return
                }
                data.append(UInt8((v & 0x7F) | 0x80))
                v >>= 7
            }
        }

        var snapData = Data()
        appendVarint(8 << 3, to: &snapData); appendVarint(55, to: &snapData) // hand_id = 55
        appendVarint(9 << 3, to: &snapData); appendVarint(UInt64(Street.showdown.rawValue), to: &snapData)
        appendVarint(31 << 3, to: &snapData); appendVarint(4500, to: &snapData) // post_hand_remaining_ms = 4500
        appendVarint(32 << 3, to: &snapData); appendVarint(1, to: &snapData) // is_timebank_active = true

        var envData = Data()
        appendVarint(1 << 3, to: &envData); appendVarint(12, to: &envData)
        appendVarint((3 << 3) | 2, to: &envData)
        appendVarint(UInt64(snapData.count), to: &envData)
        envData.append(snapData)

        let decoded = try ProtoCodec.decodeServerEnvelope(envData)
        guard case let .snapshot(snap) = decoded.payload else {
            return XCTFail("Expected Snapshot")
        }
        XCTAssertEqual(55, snap.handId)
        XCTAssertEqual(.showdown, snap.street)
        XCTAssertEqual(4500, snap.postHandRemainingMs)
        XCTAssertTrue(snap.isTimebankActive)
    }

    func testDoubleBoardAwardPostHandTimeoutMsDecodes() throws {
        // DoubleBoardAwardEvent: field 3 = post_hand_timeout_ms = 5000 (0x18, 0x88, 0x27)
        let dbaBody = Data([0x18, 0x88, 0x27])
        var deltaBody = Data([0x08, 0x0E, 0x2A, UInt8(dbaBody.count)])
        deltaBody.append(dbaBody)
        var envBytes = Data([0x08, 0x05, 0x22, UInt8(deltaBody.count)])
        envBytes.append(deltaBody)

        let decoded = try ProtoCodec.decodeServerEnvelope(envBytes)
        guard case let .delta(d) = decoded.payload, case let .award(award) = d.kind else {
            return XCTFail("Expected DoubleBoardAwardEvent")
        }
        XCTAssertEqual(5000, award.postHandTimeoutMs)
    }

    func testFloorKickCommandEncodesBanFromClubFalseCleanly() throws {
        let bytes = ProtoCodec.encodeFloorKick(
            clientMsgId: 33,
            userId: 500,
            seat: 4,
            banFromClub: false,
            reason: "Removed by table manager"
        )
        let decoded = try ProtoCodec.decodeClientEnvelope(bytes)
        XCTAssertEqual(
            .floorCmd(.kick(KickPlayer(userId: 500, seat: 4, banFromClub: false, reason: "Removed by table manager"))),
            decoded.payload
        )
    }

    // MARK: - Reducer Transitions (Items 5, 6, 10)

    func testFoldActionClearsHoleCardsAndTimebankFlag() {
        let initial = TableUiState(
            handId: 10,
            street: .flop,
            actingSeat: 1,
            turnToken: 3,
            turnRemainingMs: 12_000,
            isTimebankActive: true,
            seats: [
                SeatView(seat: 0, userId: 1, displayName: "Hero", stack: 900, status: .active, holeCards: [PokerCard(0), PokerCard(13)], holeCardCount: 2),
                SeatView(seat: 1, userId: 2, displayName: "Villain", stack: 900, status: .active, holeCardCount: 2),
            ],
            heroUserId: 1
        )

        let afterFold = TableStateReducer.reduce(
            initial,
            ServerEnvelope(
                serverSeq: 2,
                payload: .delta(
                    TableDelta(
                        handId: 10,
                        kind: .action(
                            ActionApplied(
                                seat: 1,
                                actionKind: .fold,
                                amount: 0,
                                newStack: 900,
                                potTotal: 100,
                                nextActorSeat: 0,
                                turnRemainingMs: 20_000
                            )
                        )
                    )
                )
            )
        )

        XCTAssertEqual(.folded, afterFold.seats[1].status)
        XCTAssertEqual(0, afterFold.seats[1].holeCardCount)
        XCTAssertTrue(afterFold.seats[1].holeCards.isEmpty)
        XCTAssertFalse(afterFold.isTimebankActive)
    }

    func testTimebankSnapshotExpandsTurnTotalMsAndAwardSetsPostHandCountdown() {
        let initial = TableUiState(
            handId: 10,
            street: .turn,
            actingSeat: 0,
            turnToken: 4,
            turnRemainingMs: 4_000,
            turnTotalMs: 20_000,
            isTimebankActive: false,
            seats: [
                SeatView(seat: 0, userId: 1, displayName: "Hero", stack: 900, status: .active, timebankRemainingMs: 30_000),
                SeatView(seat: 1, userId: 2, displayName: "Bob", stack: 900, status: .active),
            ],
            heroUserId: 1
        )

        let afterTbSnap = TableStateReducer.reduce(
            initial,
            ServerEnvelope(
                serverSeq: 3,
                payload: .snapshot(
                    TableSnapshot(
                        handId: 10,
                        street: .turn,
                        actingSeat: 0,
                        turnToken: 4,
                        turnRemainingMs: 34_000,
                        seats: [
                            SeatView(seat: 0, userId: 1, displayName: "Hero", stack: 900, status: .active, timebankRemainingMs: 30_000),
                            SeatView(seat: 1, userId: 2, displayName: "Bob", stack: 900, status: .active),
                        ],
                        isTimebankActive: true
                    )
                )
            )
        )
        XCTAssertTrue(afterTbSnap.isTimebankActive)
        XCTAssertEqual(34_000, afterTbSnap.turnRemainingMs)
        XCTAssertEqual(34_000, afterTbSnap.turnTotalMs)

        let afterAward = TableStateReducer.reduce(
            afterTbSnap,
            ServerEnvelope(
                serverSeq: 4,
                payload: .delta(
                    TableDelta(
                        handId: 10,
                        kind: .award(
                            DoubleBoardAwardEvent(
                                awards: [BoardPotAward(winnerSeats: [0], amountEach: 200)],
                                postHandTimeoutMs: 5_000
                            )
                        )
                    )
                )
            )
        )
        XCTAssertFalse(afterAward.isTimebankActive)
        XCTAssertEqual(5_000, afterAward.postHandRemainingMs)
        XCTAssertEqual(5_000, afterAward.postHandTotalMs)

        let afterDeal = TableStateReducer.reduce(
            afterAward,
            ServerEnvelope(
                serverSeq: 5,
                payload: .delta(
                    TableDelta(
                        handId: 11,
                        kind: .deal(DealEvent(street: .preflop, nextActorSeat: 1, turnRemainingMs: 20_000, turnToken: 1, potTotal: 30))
                    )
                )
            )
        )
        XCTAssertEqual(0, afterDeal.postHandRemainingMs)
        XCTAssertEqual(0, afterDeal.postHandTotalMs)
        XCTAssertFalse(afterDeal.isTimebankActive)
    }

    // MARK: - Countdowns & Ticker (Item 6)

    func testCountdownSecondsRoundingAndAdvanceCountdowns() {
        XCTAssertEqual(0, formatCountdownSeconds(0))
        XCTAssertEqual(0, formatCountdownSeconds(-50))
        XCTAssertEqual(1, formatCountdownSeconds(1))
        XCTAssertEqual(1, formatCountdownSeconds(100))
        XCTAssertEqual(1, formatCountdownSeconds(1000))
        XCTAssertEqual(2, formatCountdownSeconds(1001))
        XCTAssertEqual(5, formatCountdownSeconds(5000))

        let active = TableUiState(
            actingSeat: 0,
            turnRemainingMs: 1_500,
            postHandRemainingMs: 4_200,
            isPaused: false,
            ritOffered: true,
            ritRemainingMs: 800
        )
        let ticked = TableStateReducer.advanceCountdowns(active, deltaMs: 100)
        XCTAssertEqual(1_400, ticked.turnRemainingMs)
        XCTAssertEqual(700, ticked.ritRemainingMs)
        XCTAssertEqual(4_100, ticked.postHandRemainingMs)

        var paused = active
        paused.isPaused = true
        let pausedTick = TableStateReducer.advanceCountdowns(paused, deltaMs: 100)
        XCTAssertEqual(1_500, pausedTick.turnRemainingMs)
        XCTAssertEqual(800, pausedTick.ritRemainingMs)
        XCTAssertEqual(4_200, pausedTick.postHandRemainingMs)
    }

    @MainActor
    func testTableViewModel100msTickerDecrementsAllCountdowns() async throws {
        let vm = TableViewModel(
            api: PokerApiClient(),
            session: UserSession(serverUrl: "http://127.0.0.1:8443", accessToken: "t", userId: 1, displayName: "Hero", ageVerified: true),
            tableIdOrCode: "1",
            roomCode: nil,
            autoConnect: false
        )
        defer { vm.cleanup() }

        var st = TableUiState(
            actingSeat: 0,
            turnRemainingMs: 1_000,
            postHandRemainingMs: 1_000,
            isPaused: false,
            ritOffered: true,
            ritRemainingMs: 1_000
        )
        st.connectionState = .connected
        vm.setUiStateForTesting(st)

        try await Task.sleep(nanoseconds: 350_000_000)
        XCTAssertLessThan(vm.uiState.turnRemainingMs, 1_000)
        XCTAssertLessThan(vm.uiState.ritRemainingMs, 1_000)
        XCTAssertLessThan(vm.uiState.postHandRemainingMs, 1_000)
    }

    // MARK: - Fold When Check Available & Bug 2 Defense-in-Depth (Item 3)

    func testCanFoldAndCanDragToFoldWorkWhenToCallIsZero() {
        XCTAssertTrue(canHeroFold(isHeroTurn: true, isPending: false))
        XCTAssertFalse(canHeroFold(isHeroTurn: false, isPending: false))
        XCTAssertFalse(canHeroFold(isHeroTurn: true, isPending: true))
        XCTAssertFalse(canHeroFold(isHeroTurn: true, isFolded: true, isPending: false))
        XCTAssertFalse(canHeroFold(isHeroTurn: true, isAllIn: true, isPending: false))

        XCTAssertTrue(canHeroDragToFold(isHeroTurn: true, isFolded: false, isSittingOut: false, isPending: false))
        // Bug 2 defense-in-depth: reconnected in-hand hero with stale sittingOut status can still fold/drag-to-fold on their turn
        XCTAssertTrue(canHeroDragToFold(isHeroTurn: true, isFolded: false, isSittingOut: true, isPending: false))
        XCTAssertFalse(canHeroDragToFold(isHeroTurn: false, isFolded: false, isSittingOut: false, isPending: false))
        XCTAssertFalse(canHeroDragToFold(isHeroTurn: true, isFolded: true, isSittingOut: false, isPending: false))
        XCTAssertFalse(canHeroDragToFold(isHeroTurn: true, isFolded: false, isAllIn: true, isPending: false))
        XCTAssertFalse(canHeroDragToFold(isHeroTurn: true, isFolded: false, isSittingOut: false, isPending: true))
    }

    // MARK: - UserPreferencesStore (Items 7 & 10)

    func testUserPreferencesStorePersistsRealFeltGuideAndTimebankDefaults() {
        let suiteName = "clubpoker.m3tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = UserPreferencesStore(defaults: defaults)

        XCTAssertFalse(store.loadDisplayPrefs().hasSeenRealFeltGuide)
        store.markRealFeltGuideSeen()
        XCTAssertTrue(store.loadDisplayPrefs().hasSeenRealFeltGuide)
        XCTAssertTrue(defaults.bool(forKey: "has_seen_real_felt_guide"))

        store.setHasSeenRealFeltGuide(false)
        XCTAssertFalse(store.loadDisplayPrefs().hasSeenRealFeltGuide)

        let initialTableDefaults = store.loadTableCreationDefaults()
        XCTAssertEqual(30_000, initialTableDefaults.timebankInitialMs)
        XCTAssertEqual(3, initialTableDefaults.timebankMaxChips)
        XCTAssertFalse(initialTableDefaults.requireBuyinApproval)
        XCTAssertEqual(.nlh, initialTableDefaults.variant)

        var updated = initialTableDefaults
        updated.timebankInitialMs = 60_000
        updated.timebankMaxChips = 5
        updated.requireBuyinApproval = true
        updated.variant = .roe
        store.saveTableCreationDefaults(updated)
        let reloadedDefaults = store.loadTableCreationDefaults()
        XCTAssertEqual(60_000, reloadedDefaults.timebankInitialMs)
        XCTAssertEqual(5, reloadedDefaults.timebankMaxChips)
        XCTAssertTrue(reloadedDefaults.requireBuyinApproval)
        XCTAssertEqual(.roe, reloadedDefaults.variant)

        updated.timebankInitialMs = 0
        store.saveTableCreationDefaults(updated)
        XCTAssertEqual(0, store.loadTableCreationDefaults().timebankInitialMs)
    }

    // MARK: - Keep-Out & Replay / Live Geometry (Bugs 3, 4, 5)

    func testComputeBetChipCenterAvoidsExpandedDualAndSingleBoardKeepOutAcrossSizes() {
        let liveArenas: [(w: Float, h: Float, boardHalfW: Float, dualBoardHalfH: Float)] = [
            (356, 355, 74.5, 52),  // 360x780 Real-World arena
            (371, 325, 74.5, 50),  // 375x667 iPhone SE Real-World arena
            (389, 387, 84.5, 58),  // 393x852 iPhone Pro Real-World arena
            (426, 431, 102.5, 66), // 430x932 Pro Max Real-World arena
        ]
        for arena in liveArenas {
            let compactArena = arena.h < 365 || arena.w < 380
            for seatCount in [2, 6, 9] {
                let geom = computeSeatRingGeometry(
                    widthDp: arena.w,
                    heightDp: arena.h,
                    totalSeats: seatCount,
                    edgeMarginDp: 18,
                    bottomMarginDp: compactArena ? 12 : 16
                )
                for hasDualBoard in [false, true] {
                    let boardTop = geom.cy - (hasDualBoard ? arena.dualBoardHalfH : 44)
                    let boardBottom = geom.cy + (hasDualBoard ? max(arena.dualBoardHalfH, geom.cy < 170 ? 70 : 66) : 44)
                    let boardLeft = geom.cx - arena.boardHalfW
                    let boardRight = geom.cx + arena.boardHalfW

                    // 1. Side seats stay horizontally clear of R1/R2 board
                    for seat in geom.seats {
                        let actualSeatHalfW: Float = geom.compact ? 32 : 37
                        let seatLeft = seat.centerX - actualSeatHalfW
                        let seatRight = seat.centerX + actualSeatHalfW
                        let hitsBoardX = seatRight > boardLeft && seatLeft < boardRight
                        let hitsBoardY = seat.bottom > boardTop && seat.top < boardBottom
                        XCTAssertFalse(
                            hitsBoardX && hitsBoardY,
                            "Live \(seatCount)-max \(arena.w)x\(arena.h) dual=\(hasDualBoard) seat \(seat.visualSlot) overlaps center board"
                        )
                    }

                    // 2. Bet chips stay strictly outside POT+R1+R2 board & Hero avatar box
                    for seat in geom.seats {
                        let (bx, by) = computeBetChipCenter(
                            pos: seat,
                            geom: geom,
                            heroInDock: false,
                            hasDualBoard: hasDualBoard
                        )
                        let hitsBoard: Bool
                        if hasDualBoard {
                            let hitsX = (bx + 39) > boardLeft && (bx - 39) < boardRight
                            let hitsY = (by + 13) > boardTop && (by - 13) < boardBottom
                            hitsBoard = hitsX && hitsY
                        } else {
                            let cardsTop = geom.cy - 10
                            let visHalfW: Float = geom.compact ? 28 : 31
                            let hitsCards = (bx + 39) > boardLeft && (bx - 39) < boardRight &&
                                (by + 13) > cardsTop && (by - 13) < boardBottom
                            let hitsPot = (bx + visHalfW) > (geom.cx - 50) && (bx - visHalfW) < (geom.cx + 50) &&
                                (by + 13) > boardTop && (by - 13) < cardsTop
                            hitsBoard = hitsCards || hitsPot
                        }
                        XCTAssertFalse(
                            hitsBoard,
                            "Live \(seatCount)-max \(arena.w)x\(arena.h) dual=\(hasDualBoard) seat \(seat.visualSlot) bet chip (\(bx), \(by)) overlaps board"
                        )
                        if seat.visualSlot == 0 {
                            let avatarHalfW: Float = geom.compact ? 21 : 27
                            let hitsHeroX = (bx + 39) > (seat.centerX - avatarHalfW) && (bx - 39) < (seat.centerX + avatarHalfW)
                            let hitsHeroY = (by + 13) > (seat.centerY - avatarHalfW) && (by - 13) < (seat.centerY + avatarHalfW)
                            XCTAssertFalse(
                                hitsHeroX && hitsHeroY,
                                "Live \(seatCount)-max \(arena.w)x\(arena.h) dual=\(hasDualBoard) Slot 0 chip (\(bx), \(by)) overlaps Hero avatar"
                            )
                        }
                    }
                }
            }
        }
    }

    func testReplayPokerTableGeometryHasZeroOverlapOnAllDevices() {
        let replaySizes: [(w: Float, h: Float, boardHalfW: Float, dualHalfH: Float, singleHalfH: Float)] = [
            (359, 227, 57, 36, 25),   // 375x667 iPhone SE preview box
            (344, 260, 57, 36, 25),   // 360x780 preview box
            (377, 255.4, 69, 43, 30), // 393x852 preview box (250 <= h < 260 boundary)
            (393, 255.4, 69, 43, 30), // 393x255.4 full-width boundary
            (377, 285, 69, 43, 30),   // 393x852 taller preview box
            (414, 300, 69, 43, 30),   // 430x932 preview box
        ]
        for size in replaySizes {
            for seatCount in [2, 6, 9] {
                let geom = computeSeatRingGeometry(
                    widthDp: size.w,
                    heightDp: size.h,
                    totalSeats: seatCount,
                    edgeMarginDp: 6,
                    bottomMarginDp: 6,
                    isReplay: true
                )
                for hasDualBoard in [false, true] {
                    let boardTop = geom.cy - (hasDualBoard ? size.dualHalfH : size.singleHalfH)
                    let boardBottom = geom.cy + (hasDualBoard ? size.dualHalfH : size.singleHalfH)
                    let boardLeft = geom.cx - size.boardHalfW
                    let boardRight = geom.cx + size.boardHalfW

                    for seat in geom.seats {
                        // Seat pod bounds vs board bounds
                        let podHalfW: Float = geom.compact ? 29 : 33
                        let podTop = seat.centerY - 24
                        let podBottom = seat.centerY + 24
                        let podLeft = seat.centerX - podHalfW
                        let podRight = seat.centerX + podHalfW
                        let seatHitsBoardX = podRight > boardLeft && podLeft < boardRight
                        let seatHitsBoardY = podBottom > boardTop && podTop < boardBottom
                        XCTAssertFalse(
                            seatHitsBoardX && seatHitsBoardY,
                            "Replay \(seatCount)-max \(size.w)x\(size.h) dual=\(hasDualBoard) seat \(seat.visualSlot) overlaps board"
                        )

                        // Bet chip vs board AND vs ALL seat pods
                        let (bx, by) = computeBetChipCenter(
                            pos: seat,
                            geom: geom,
                            heroInDock: false,
                            hasDualBoard: hasDualBoard,
                            isReplay: true
                        )
                        let pillL = bx - 26
                        let pillR = bx + 26
                        let pillT = by - 9
                        let pillB = by + 9

                        let hitsBoardX = pillR > boardLeft && pillL < boardRight
                        let hitsBoardY = pillB > boardTop && pillT < boardBottom
                        XCTAssertFalse(
                            hitsBoardX && hitsBoardY,
                            "Replay \(seatCount)-max \(size.w)x\(size.h) dual=\(hasDualBoard) seat \(seat.visualSlot) chip (\(bx), \(by)) overlaps board"
                        )

                        for otherSeat in geom.seats {
                            let otherHalfW: Float = geom.compact ? 29 : 33
                            let otherL = otherSeat.centerX - otherHalfW
                            let otherR = otherSeat.centerX + otherHalfW
                            let otherT = otherSeat.centerY - 24
                            let otherB = otherSeat.centerY + 24
                            let hitsSeatX = pillR > otherL && pillL < otherR
                            let hitsSeatY = pillB > otherT && pillT < otherB
                            XCTAssertFalse(
                                hitsSeatX && hitsSeatY,
                                "Replay \(seatCount)-max \(size.w)x\(size.h) dual=\(hasDualBoard) seat \(seat.visualSlot) chip (\(bx), \(by)) overlaps seat \(otherSeat.visualSlot)"
                            )
                        }
                    }
                }
            }
        }
    }

    func testRealWorldTier2GeometryNeverCollidesWheelWithCardsOrOverflowsTier3() {
        let configs: [(w: CGFloat, tier2H: CGFloat)] = [
            (375, 98),  // iPhone SE compact Tier 2 with large Tier 1
            (375, 145), // iPhone SE normal Tier 2
            (360, 150), // Compact Android-parity width
            (393, 175), // iPhone 16/17 Pro
            (430, 195), // iPhone Pro Max
        ]
        for cfg in configs {
            for cardCount in [2, 4] {
                let targetSize = computeFeltMatCardSize(
                    matWidthDp: Float(cfg.w),
                    matHeightDp: Float(cfg.tier2H),
                    cardCount: cardCount,
                    hasContextualPrompt: cfg.tier2H < 130
                )
                for normX: Float in [0.0, 0.15, 0.25, 0.49, 0.50, 0.75, 0.85, 1.0] {
                    let gActiveHidden = computeRealWorldTier2Geometry(
                        totalWidth: cfg.w,
                        tier2Height: cfg.tier2H,
                        tier2TopY: 320,
                        tier2BottomY: 320 + cfg.tier2H,
                        normX: normX,
                        normY: 0.5,
                        cardCount: cardCount,
                        wheelActive: true,
                        avoidWheelOverlap: false,
                        targetCardSize: targetSize
                    )
                    let gActive = computeRealWorldTier2Geometry(
                        totalWidth: cfg.w,
                        tier2Height: cfg.tier2H,
                        tier2TopY: 320,
                        tier2BottomY: 320 + cfg.tier2H,
                        normX: normX,
                        normY: 0.5,
                        cardCount: cardCount,
                        wheelActive: true,
                        avoidWheelOverlap: true,
                        targetCardSize: targetSize
                    )
                    let gIdle = computeRealWorldTier2Geometry(
                        totalWidth: cfg.w,
                        tier2Height: cfg.tier2H,
                        tier2TopY: 320,
                        tier2BottomY: 320 + cfg.tier2H,
                        normX: normX,
                        normY: 0.5,
                        cardCount: cardCount,
                        wheelActive: false,
                        avoidWheelOverlap: false,
                        targetCardSize: targetSize
                    )
                    // 1. Wheel must fit vertically inside Tier 2 (zero Tier 3 overflow)
                    let verticalReserve: CGFloat = cfg.tier2H >= 185 ? 28 : 8
                    XCTAssertLessThanOrEqual(
                        gActiveHidden.wheelSize + verticalReserve,
                        cfg.tier2H + 0.01,
                        "Wheel overflows Tier 2 height on \(cfg.w)x\(cfg.tier2H)"
                    )
                    XCTAssertLessThanOrEqual(
                        gActive.wheelSize + verticalReserve,
                        cfg.tier2H + 0.01,
                        "Wheel overflows Tier 2 height on \(cfg.w)x\(cfg.tier2H)"
                    )
                    // 2. Option A: wheel avoids cards regardless of hide-hole-cards pref, and idle cards stay centered
                    XCTAssertEqual(gActiveHidden, gActive)
                    XCTAssertEqual(gIdle.cardsCenterX, cfg.w / 2, accuracy: 0.01)

                    // 3. Cards must fit vertically and horizontally inside Tier 2 bounds and never overlap wheel or chip zone
                    let chipZoneH = computeHeroChipStackZoneHeightDp(playHeightDp: cfg.tier2H, reserveChipStackSpace: true)
                    XCTAssertLessThanOrEqual(
                        gActive.cardHeight,
                        cfg.tier2H,
                        "Cards overflow Tier 2 height on \(cfg.w)x\(cfg.tier2H)"
                    )
                    XCTAssertGreaterThanOrEqual(
                        gActive.cardsCenterY - gActive.cardHeight * 0.5,
                        chipZoneH - 0.5,
                        "Cards overlap chip zone on \(cfg.w)x\(cfg.tier2H)"
                    )
                    let cardsLeft = gActive.cardsCenterX - gActive.totalCardsWidth * 0.5
                    let cardsRight = gActive.cardsCenterX + gActive.totalCardsWidth * 0.5
                    XCTAssertGreaterThanOrEqual(cardsLeft, 7.9, "Cards clipped left at \(cfg.w) normX=\(normX)")
                    XCTAssertLessThanOrEqual(cardsRight, cfg.w - 7.9, "Cards clipped right at \(cfg.w) normX=\(normX)")

                    let wheelLeft = gActive.restingWheelX
                    let wheelRight = gActive.restingWheelX + gActive.wheelSize
                    let noOverlap = cardsRight <= wheelLeft + 0.5 || cardsLeft >= wheelRight - 0.5
                    XCTAssertTrue(
                        noOverlap,
                        "Cards [\(cardsLeft), \(cardsRight)] overlap wheel [\(wheelLeft), \(wheelRight)] at \(cfg.w)x\(cfg.tier2H) normX=\(normX) count=\(cardCount)"
                    )
                }
            }
        }
        let targetRoomy = computeFeltMatCardSize(
            matWidthDp: 393,
            matHeightDp: 210,
            cardCount: 2,
            hasContextualPrompt: false
        )
        let roomyHiddenGeo = computeRealWorldTier2Geometry(
            totalWidth: 393,
            tier2Height: 210,
            tier2TopY: 320,
            tier2BottomY: 530,
            normX: 0.04,
            normY: 0.5,
            cardCount: 2,
            wheelActive: true,
            avoidWheelOverlap: false,
            targetCardSize: targetRoomy
        )
        XCTAssertGreaterThanOrEqual(roomyHiddenGeo.wheelSize, 158, "Expected compact floating wheel on 393x210, got \(roomyHiddenGeo.wheelSize)")
        XCTAssertLessThanOrEqual(roomyHiddenGeo.wheelSize, 166, "Floating wheel should stay <= 166pt, got \(roomyHiddenGeo.wheelSize)")
        XCTAssertLessThanOrEqual(roomyHiddenGeo.cardHeight, 122.01, "Expected shrunk real-table 2-card height, got \(roomyHiddenGeo.cardHeight)")

        let roomyGeo = computeRealWorldTier2Geometry(
            totalWidth: 393,
            tier2Height: 210,
            tier2TopY: 320,
            tier2BottomY: 530,
            normX: 0.04,
            normY: 0.5,
            cardCount: 2,
            wheelActive: true,
            avoidWheelOverlap: true,
            targetCardSize: targetRoomy
        )
        XCTAssertEqual(roomyHiddenGeo, roomyGeo)
        XCTAssertGreaterThanOrEqual(roomyGeo.cardWidth, 78, "Expected crisp 2-card NLH width beside wheel, got \(roomyGeo.cardWidth)")

        let roomyPloGeo = computeRealWorldTier2Geometry(
            totalWidth: 393,
            tier2Height: 210,
            tier2TopY: 320,
            tier2BottomY: 530,
            normX: 0.04,
            normY: 0.5,
            cardCount: 4,
            wheelActive: true,
            avoidWheelOverlap: true,
            targetCardSize: targetRoomy
        )
        XCTAssertGreaterThanOrEqual(roomyPloGeo.wheelSize, 154, "Expected PLO4 floating wheel >= 154pt on 393x210, got \(roomyPloGeo.wheelSize)")
        XCTAssertGreaterThanOrEqual(roomyPloGeo.cardWidth, 60, "Expected readable 4-card PLO4 width beside wheel, got \(roomyPloGeo.cardWidth)")
        XCTAssertGreaterThanOrEqual(
            roomyPloGeo.cardWidth + roomyPloGeo.cardSpacing,
            36,
            "Expected exposed PLO4 card index strip >= 36pt"
        )

        let tightPloGeo = computeRealWorldTier2Geometry(
            totalWidth: 393,
            tier2Height: 130,
            tier2TopY: 400,
            tier2BottomY: 530,
            normX: 0.04,
            normY: 0.5,
            cardCount: 4,
            wheelActive: false,
            targetCardSize: targetRoomy
        )
        XCTAssertGreaterThan(tightPloGeo.cardSpacing, 0, "Expected positive spacing for 4-card PLO4")
        XCTAssertLessThanOrEqual(tightPloGeo.cardHeight, 112, "Expected PLO4 cards to fit comfortably inside tight Tier 2 height")
    }

    func testComputePreviewStepCountStopsPriorToShowdownAndPotAwardEvents() {
        let events: [ReplayTimelineEvent] = [
            ReplayTimelineEvent(street: "Preflop", kind: "post_sb", seat: 0, amount: 10, label: "SB 10"),
            ReplayTimelineEvent(street: "Preflop", kind: "call", seat: 1, amount: 20, label: "Call 20"),
            ReplayTimelineEvent(street: "Flop", kind: "board_dealt", amount: 0, cards: [10, 20, 30], label: "Flop"),
            ReplayTimelineEvent(street: "Flop", kind: "bet", seat: 0, amount: 40, label: "Bet 40"),
            ReplayTimelineEvent(street: "Flop", kind: "pot_award", seat: 0, amount: 80, label: "Won 80"),
            ReplayTimelineEvent(street: "Showdown", kind: "showdown", seat: 0, amount: 0, category: "Pair", label: "Pair"),
        ]
        let replay = HandReplayView(
            handId: 101,
            tableId: 1,
            variant: "NLH",
            smallBlind: 10,
            bigBlind: 20,
            dealerSeat: 0,
            totalPot: 80,
            boardA: [10, 20, 30, 40, 50],
            boardB: nil,
            rabbitHuntCards: [],
            participants: [],
            timeline: events,
            anonymized: false,
            textSummary: ""
        )

        XCTAssertEqual(2, computePreviewStepCount(for: .pre, in: replay))
        XCTAssertEqual(4, computePreviewStepCount(for: .flop, in: replay))
        XCTAssertEqual(6, computePreviewStepCount(for: .showdown, in: replay))
    }

    // MARK: - WebSocket Disconnected Timebank Guard & Release Lockdown Check

    @MainActor
    func testDisconnectedTimebankGuardAndFlyReleaseUrl() {
        let ws = PokerWebSocketClient()
        XCTAssertFalse(ws.sendActivateTimebank(handId: 10, turnToken: 2))
        XCTAssertEqual("https://api.acekicker.app", ServerEnvironment.flyUrl)
    }

    @MainActor
    func testPlo5ShowCardsMaskSupportsFiveHoleCards() {
        let vm = TableViewModel(
            api: PokerApiClient(),
            session: UserSession(serverUrl: "http://127.0.0.1:8443", accessToken: "t", userId: 1, displayName: "Hero", ageVerified: true),
            tableIdOrCode: "1",
            roomCode: nil,
            autoConnect: false
        )
        defer { vm.cleanup() }

        let fiveCards = [51, 50, 49, 48, 47].map(PokerCard.init)
        let st = TableUiState(
            variant: .plo5,
            handId: 99,
            street: .showdown,
            seats: [
                SeatView(seat: 0, userId: 1, displayName: "Hero", stack: 1000, status: .active, holeCards: fiveCards, holeCardCount: 5),
                SeatView(seat: 1, userId: 2, displayName: "Opp", stack: 1000, status: .active, holeCardCount: 5),
            ],
            heroUserId: 1
        )
        vm.setUiStateForTesting(st)

        vm.showCards(mask: .custom, customMask: 0b10000)
        XCTAssertEqual(0b10000, vm.uiState.showMuckCustomMask)
        XCTAssertEqual(.custom, vm.uiState.showMuckChoice)
        XCTAssertTrue(computeShowMuckPending(state: vm.uiState, hero: vm.uiState.heroSeat))

        vm.showCards(mask: .both)
        XCTAssertEqual(0b11111, vm.uiState.showMuckCustomMask)
        XCTAssertEqual(.both, vm.uiState.showMuckChoice)
        XCTAssertFalse(computeShowMuckPending(state: vm.uiState, hero: vm.uiState.heroSeat))
    }
}
