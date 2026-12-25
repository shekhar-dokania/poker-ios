import CryptoKit
import XCTest
@testable import ClubPokerCore

final class TableStateReducerTests: XCTestCase {

    func testTableStateReducerHydratesSnapshotAndAppliesDeltas() {
        let initial = TableUiState(tableIdOrCode: "ROOM01", heroUserId: 1)
        let snap = TableSnapshot(
            tableId: "1",
            tableName: "Friday Night",
            maxSeats: 6,
            smallBlind: 10,
            bigBlind: 20,
            seats: [
                SeatView(seat: 0, userId: 1, displayName: "Alice", stack: 1000, status: .active),
                SeatView(seat: 1, userId: 2, displayName: "Bob", stack: 1000, status: .active),
            ]
        )
        let afterSnap = TableStateReducer.reduce(
            initial,
            ServerEnvelope(serverSeq: 1, payload: .snapshot(snap))
        )
        XCTAssertEqual("Friday Night", afterSnap.tableName)
        XCTAssertEqual(2, afterSnap.seatedCount)
        XCTAssertTrue(afterSnap.canDealNextHand)

        var ended = afterSnap
        ended.handId = 1
        ended.street = .showdown
        XCTAssertFalse(ended.canDealNextHand)

        var showdownWithCombo = afterSnap
        showdownWithCombo.handId = 1
        showdownWithCombo.street = .showdown
        showdownWithCombo.lastAwards = [
            BoardPotAward(
                boardIndex: 0,
                potIndex: 0,
                winnerSeats: [0],
                amountEach: 400,
                handDescription: "Full House, Aces full of Kings",
                winningCards: [12, 25, 38, 11, 24].map { PokerCard($0) }
            )
        ]
        XCTAssertEqual(Set([12, 25, 38, 11, 24]), showdownWithCombo.winningCardsBoardA)
        XCTAssertEqual("Full House, Aces full of Kings", showdownWithCombo.winningHandSummary)
        XCTAssertEqual(Set([0]), showdownWithCombo.winningSeatIndices)

        let deal = DealEvent(
            street: .preflop,
            viewerHoleCards: [PokerCard(51), PokerCard(38)],
            dealerSeat: 0,
            nextActorSeat: 0,
            turnRemainingMs: 20_000,
            turnToken: 5,
            potTotal: 30
        )
        let afterDeal = TableStateReducer.reduce(
            afterSnap,
            ServerEnvelope(serverSeq: 2, payload: .delta(TableDelta(handId: 10, kind: .deal(deal))))
        )
        XCTAssertEqual(.preflop, afterDeal.street)
        XCTAssertTrue(afterDeal.isHeroTurn)
        XCTAssertEqual(2, afterDeal.heroSeat?.holeCards.count)
        XCTAssertEqual(30, afterDeal.potTotal)

        let action = ActionApplied(
            seat: 0,
            actionKind: .raiseTo,
            amount: 60,
            newStack: 940,
            potTotal: 80,
            nextActorSeat: 1,
            turnRemainingMs: 20_000
        )
        let afterAct = TableStateReducer.reduce(
            afterDeal,
            ServerEnvelope(serverSeq: 3, payload: .delta(TableDelta(handId: 10, kind: .action(action))))
        )
        XCTAssertFalse(afterAct.isHeroTurn)
        XCTAssertEqual(1, afterAct.actingSeat)
        XCTAssertEqual(940, afterAct.heroSeat?.stack)
        XCTAssertEqual(80, afterAct.potTotal)
        XCTAssertEqual(60, afterAct.heroSeat?.streetBet)
        XCTAssertEqual(afterDeal.turnToken + 1, afterAct.turnToken)
    }

    func testRitOfferPopulatesAndClearsEligibleSeatsAcrossDealAndSnapshot() {
        let base = TableUiState(
            tableIdOrCode: "ROOM01",
            handId: 10,
            street: .flop,
            seats: [
                SeatView(seat: 0, userId: 1, displayName: "Alice", stack: 1000, status: .allIn),
                SeatView(seat: 1, userId: 2, displayName: "Bob", stack: 1000, status: .allIn),
                SeatView(seat: 2, userId: 3, displayName: "Carol", stack: 500, status: .folded),
            ],
            heroUserId: 1
        )

        let afterOffer = TableStateReducer.reduce(
            base,
            ServerEnvelope(
                serverSeq: 4,
                payload: .delta(
                    TableDelta(
                        handId: 10,
                        kind: .ritOffer(
                            RitOfferEvent(
                                timeoutMs: 8_000,
                                eligibleSeats: [0, 1],
                                isResolved: false,
                                accepted: false
                            )
                        )
                    )
                )
            )
        )
        XCTAssertTrue(afterOffer.ritOffered)
        XCTAssertEqual(8_000, afterOffer.ritRemainingMs)
        XCTAssertEqual([0, 1], afterOffer.ritEligibleSeats)

        let afterSnapNoRit = TableStateReducer.reduce(
            afterOffer,
            ServerEnvelope(
                serverSeq: 5,
                payload: .snapshot(
                    TableSnapshot(handId: 10, street: .turn, seats: base.seats, ritOffered: false)
                )
            )
        )
        XCTAssertFalse(afterSnapNoRit.ritOffered)
        XCTAssertTrue(afterSnapNoRit.ritEligibleSeats.isEmpty)

        let afterDeal = TableStateReducer.reduce(
            afterOffer,
            ServerEnvelope(
                serverSeq: 6,
                payload: .delta(
                    TableDelta(
                        handId: 10,
                        kind: .deal(DealEvent(street: .turn))
                    )
                )
            )
        )
        XCTAssertFalse(afterDeal.ritOffered)
        XCTAssertTrue(afterDeal.ritEligibleSeats.isEmpty)
    }

    func testDoubleBoardAwardRabbitHuntAndSnapshotStaleAwardClearing() {
        let base = TableUiState(
            tableIdOrCode: "1",
            handId: 10,
            street: .river,
            seats: [
                SeatView(seat: 0, userId: 1, displayName: "Alice", stack: 1000, status: .active),
                SeatView(seat: 1, userId: 2, displayName: "Bob", stack: 1000, status: .active),
            ],
            rabbitHuntAvailable: true,
            heroUserId: 1
        )

        let awardEvent = DoubleBoardAwardEvent(
            awards: [
                BoardPotAward(
                    boardIndex: 0,
                    potIndex: 0,
                    winnerSeats: [0],
                    amountEach: 500,
                    handDescription: "Flush, Ace high"
                ),
                BoardPotAward(
                    boardIndex: 1,
                    potIndex: 0,
                    winnerSeats: [1],
                    amountEach: 500,
                    handDescription: "Two Pair"
                ),
            ],
            revealedHands: [
                RevealedHand(seat: 1, cards: [PokerCard(12), PokerCard(25)])
            ]
        )

        let afterAward = TableStateReducer.reduce(
            base,
            ServerEnvelope(
                serverSeq: 7,
                payload: .delta(TableDelta(handId: 10, kind: .award(awardEvent)))
            )
        )
        XCTAssertEqual(.showdown, afterAward.street)
        XCTAssertNil(afterAward.actingSeat)
        XCTAssertEqual(2, afterAward.lastAwards.count)
        XCTAssertEqual([PokerCard(12), PokerCard(25)], afterAward.seats.first { $0.seat == 1 }?.holeCards)
        XCTAssertEqual([PokerCard(12), PokerCard(25)], afterAward.revealedHandsBySeat[1])
        XCTAssertTrue((afterAward.lastActionBanner ?? "").contains("Alice won 500"))

        let afterRabbit = TableStateReducer.reduce(
            afterAward,
            ServerEnvelope(
                serverSeq: 8,
                payload: .delta(
                    TableDelta(
                        handId: 10,
                        kind: .rabbitHunt(
                            RabbitHuntEvent(
                                fromStreet: .turn,
                                cards: [PokerCard(40), PokerCard(41)],
                                notDealt: false,
                                requestedBySeat: 0
                            )
                        )
                    )
                )
            )
        )
        XCTAssertEqual([PokerCard(40), PokerCard(41)], afterRabbit.rabbitHuntCards)
        XCTAssertFalse(afterRabbit.rabbitHuntAvailable)

        let sameHandSnap = TableStateReducer.reduce(
            afterRabbit,
            ServerEnvelope(
                serverSeq: 9,
                payload: .snapshot(
                    TableSnapshot(handId: 10, street: .showdown, seats: afterRabbit.seats)
                )
            )
        )
        XCTAssertEqual(2, sameHandSnap.lastAwards.count)
        XCTAssertEqual(2, sameHandSnap.rabbitHuntCards.count)

        let newHandSnap = TableStateReducer.reduce(
            afterRabbit,
            ServerEnvelope(
                serverSeq: 10,
                payload: .snapshot(
                    TableSnapshot(handId: 11, street: .preflop, seats: afterRabbit.seats)
                )
            )
        )
        XCTAssertTrue(newHandSnap.lastAwards.isEmpty)
        XCTAssertTrue(newHandSnap.rabbitHuntCards.isEmpty)
        XCTAssertTrue(newHandSnap.revealedHandsBySeat.isEmpty)
    }

    func testChatTextAndPresetReactionUpdateFeedAndSeatReactions() {
        let base = TableUiState(tableIdOrCode: "1", heroUserId: 1)

        let afterText = TableStateReducer.reduce(
            base,
            ServerEnvelope(
                serverSeq: 1,
                payload: .delta(
                    TableDelta(
                        handId: 10,
                        kind: .chat(
                            ChatEvent(
                                senderSeat: 2,
                                senderUserId: 3,
                                senderName: "Carol",
                                content: .text("Nice call!")
                            )
                        )
                    )
                )
            )
        )
        XCTAssertEqual(1, afterText.chatMessages.count)
        XCTAssertFalse(afterText.chatMessages[0].isReaction)
        XCTAssertEqual("Nice call!", afterText.chatMessages[0].text)
        XCTAssertEqual("Nice call!", afterText.seatReactions[2])

        let afterReaction = TableStateReducer.reduce(
            afterText,
            ServerEnvelope(
                serverSeq: 2,
                payload: .delta(
                    TableDelta(
                        handId: 10,
                        kind: .chat(
                            ChatEvent(
                                senderSeat: 1,
                                senderUserId: 2,
                                senderName: "Bob",
                                content: .presetReaction(PresetReaction.fire.id)
                            )
                        )
                    )
                )
            )
        )
        XCTAssertEqual(2, afterReaction.chatMessages.count)
        XCTAssertTrue(afterReaction.chatMessages[1].isReaction)
        XCTAssertEqual(PresetReaction.fire.label, afterReaction.seatReactions[1])
    }

    func testActionAckRejectionAndSessionNoticesUpdateStateProperly() throws {
        let base = TableUiState(tableIdOrCode: "1", pendingActionMsgId: 99, heroUserId: 1)

        let afterReject = TableStateReducer.reduce(
            base,
            ServerEnvelope(
                serverSeq: 1,
                payload: .ack(
                    ActionAck(
                        clientMsgId: 99,
                        handId: 10,
                        turnToken: 3,
                        accepted: false,
                        reason: .staleTurn
                    )
                )
            )
        )
        XCTAssertNil(afterReject.pendingActionMsgId)
        XCTAssertEqual("Action rejected: Turn expired", afterReject.noticeBanner)

        let afterPaused = TableStateReducer.reduce(
            afterReject,
            ServerEnvelope(
                serverSeq: 2,
                payload: .notice(.tablePaused(reason: "Out of hosting credits", zeroBalance: true))
            )
        )
        XCTAssertTrue(afterPaused.isPaused)
        XCTAssertTrue(afterPaused.pausedZeroBalance)
        XCTAssertEqual("Out of hosting credits", afterPaused.pauseReason)
        // Paused state renders via the dedicated paused card/overlay instead of a jumping notice banner.
        XCTAssertNil(afterPaused.noticeBanner)

        let afterResync = TableStateReducer.reduce(
            afterPaused,
            ServerEnvelope(
                serverSeq: 3,
                payload: .notice(.needsSnapshotResync(expectedSeq: 1))
            )
        )
        XCTAssertNil(afterResync.noticeBanner)

        let msg = Array("Replaced by new login".utf8)
        var takeOverBody: [UInt8] = [0x0A, UInt8(msg.count)] + msg
        let noticeBody: [UInt8] = [0x12, UInt8(takeOverBody.count)] + takeOverBody
        let wireEnv = Data([0x08, 0x04, 0x42, UInt8(noticeBody.count)] + noticeBody)
        takeOverBody.removeAll()
        let decodedTakeOver = try ProtoCodec.decodeServerEnvelope(wireEnv)
        XCTAssertNotNil(decodedTakeOver.payload)

        let afterTakeOver = TableStateReducer.reduce(afterResync, decodedTakeOver)
        XCTAssertTrue(afterTakeOver.takenOverByOtherDevice)
        // Session takeover renders via the blocking overlay instead of a floating notice banner.
        XCTAssertNil(afterTakeOver.noticeBanner)
        XCTAssertNil(afterTakeOver.statusBanner)
    }

    func testProtoCodecBoundaryValuesPlo4UnknownFieldsAndActionAckRejections() throws {
        var seatBytes = Data()
        seatBytes.append(contentsOf: [0x98, 0x06, 0x7B]) // unknown varint field 99
        seatBytes.append(contentsOf: [0x10, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x7F]) // user_id = Int64.max
        seatBytes.append(contentsOf: [0x1A, 0x00]) // display_name = ""
        seatBytes.append(contentsOf: [0x3A, 0x04, 0x00, 0x0D, 0x1A, 0x33]) // 4 PLO4 cards
        seatBytes.append(contentsOf: [0x40, 0x04]) // hole_card_count = 4

        var snapBytes = Data()
        snapBytes.append(contentsOf: [0x89, 0x06, 1, 2, 3, 4, 5, 6, 7, 8]) // unknown 64-bit
        snapBytes.append(contentsOf: [0x8D, 0x06, 1, 2, 3, 4]) // unknown 32-bit
        snapBytes.append(contentsOf: [0x0A, 0x00]) // table_id = ""
        snapBytes.append(contentsOf: [0x18, 0x01]) // variant = PLO4
        snapBytes.append(contentsOf: [0x20, 0x09]) // max_seats = 9
        snapBytes.append(contentsOf: [0x40, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x01]) // hand_id = u64::MAX
        snapBytes.append(contentsOf: [0xA2, 0x01, UInt8(seatBytes.count)])
        snapBytes.append(seatBytes)

        var envBytes = Data()
        envBytes.append(contentsOf: [0x9A, 0x06, 0x03, 0x41, 0x42, 0x43]) // unknown len-delimited
        envBytes.append(contentsOf: [0x08, 0x2A]) // server_seq = 42
        envBytes.append(contentsOf: [0x1A, UInt8(snapBytes.count)])
        envBytes.append(snapBytes)

        let decoded = try ProtoCodec.decodeServerEnvelope(envBytes)
        XCTAssertEqual(42, decoded.serverSeq)
        guard case let .snapshot(snap) = decoded.payload else {
            return XCTFail("Expected snapshot payload")
        }
        XCTAssertEqual("", snap.tableId)
        XCTAssertEqual(.plo4, snap.variant)
        XCTAssertEqual(9, snap.maxSeats)
        XCTAssertEqual(UInt64.max, snap.handId)
        XCTAssertEqual(1, snap.seats.count)
        XCTAssertEqual(Int64.max, snap.seats[0].userId)
        XCTAssertEqual("", snap.seats[0].displayName)
        XCTAssertEqual(4, snap.seats[0].holeCardCount)
        XCTAssertEqual([PokerCard(0), PokerCard(13), PokerCard(26), PokerCard(51)], snap.seats[0].holeCards)

        let ackBody = Data([0x08, 0x07, 0x30, 0x05])
        var ackEnvBytes = Data([0x08, 0x2B, 0x2A, UInt8(ackBody.count)])
        ackEnvBytes.append(ackBody)
        let ackEnv = try ProtoCodec.decodeServerEnvelope(ackEnvBytes)
        guard case let .ack(ack) = ackEnv.payload else {
            return XCTFail("Expected ack payload")
        }
        XCTAssertEqual(7, ack.clientMsgId)
        XCTAssertFalse(ack.accepted)
        XCTAssertEqual(.tablePaused, ack.reason)
    }

    func testDecodeRabbitHuntRespectsProto3DefaultFalseAndWaiting() throws {
        let rhBody = Data([
            0x12, 0x01, 0x0A,
            0x20, 0x01,
        ])
        var deltaRh = Data([0x08, 0x0C, 0x32, UInt8(rhBody.count)])
        deltaRh.append(rhBody)
        var envBytes = Data([0x08, 0x02, 0x22, UInt8(deltaRh.count)])
        envBytes.append(deltaRh)

        let envRh = try ProtoCodec.decodeServerEnvelope(envBytes)
        guard case let .delta(delta) = envRh.payload,
              case let .rabbitHunt(rh) = delta.kind
        else {
            return XCTFail("Expected rabbit hunt delta")
        }
        XCTAssertEqual(.waiting, rh.fromStreet)
        XCTAssertFalse(rh.notDealt)
        XCTAssertEqual([PokerCard(10)], rh.cards)
    }

    func testTableStateReducerIgnoresStaleOutOfOrderDeltaAndMismatchedActionAck() {
        let current = TableUiState(
            tableIdOrCode: "1",
            handId: 20,
            street: .turn,
            actingSeat: 1,
            potTotalOverride: 500,
            seats: [
                SeatView(seat: 0, userId: 1, displayName: "Alice", stack: 750, status: .active),
                SeatView(seat: 1, userId: 2, displayName: "Bob", stack: 750, status: .active),
            ],
            pendingActionMsgId: 100,
            lastServerSeq: 10,
            heroUserId: 1
        )

        let afterMismatchedAck = TableStateReducer.reduce(
            current,
            ServerEnvelope(
                serverSeq: 10,
                payload: .ack(ActionAck(clientMsgId: 99, handId: 20, turnToken: 1, accepted: true))
            )
        )
        XCTAssertEqual(100, afterMismatchedAck.pendingActionMsgId)

        let afterStaleDelta = TableStateReducer.reduce(
            current,
            ServerEnvelope(
                serverSeq: 5,
                payload: .delta(
                    TableDelta(
                        handId: 19,
                        kind: .deal(DealEvent(street: .preflop, nextActorSeat: 0, potTotal: 30))
                    )
                )
            )
        )
        XCTAssertEqual(20, afterStaleDelta.handId)
        XCTAssertEqual(.turn, afterStaleDelta.street)
        XCTAssertEqual(500, afterStaleDelta.potTotal)
        XCTAssertEqual(1, afterStaleDelta.actingSeat)
    }

    func testLowCreditsAndZeroBalancePauseNoticesUpdateAndClearOnResumeSnapshot() {
        let initial = TableUiState(
            tableIdOrCode: "ROOM01",
            ownerId: 10,
            heroUserId: 10
        )

        let afterLowCredits = TableStateReducer.reduce(
            initial,
            ServerEnvelope(
                serverSeq: 1,
                payload: .notice(.lowCredits(remainingMinutes: 15, balanceCentiCredits: 25))
            )
        )
        XCTAssertEqual(
            LowCreditsAlert(remainingMinutes: 15, balanceCentiCredits: 25, dismissed: false),
            afterLowCredits.lowCreditsAlert
        )
        // Low-credits warning renders via LowCreditsAlertPillView instead of a jumping notice banner.
        XCTAssertNil(afterLowCredits.noticeBanner)
        XCTAssertTrue(afterLowCredits.showLowCreditsAlertPill)

        var dismissedState = afterLowCredits
        dismissedState.lowCreditsAlert?.dismissed = true
        XCTAssertFalse(dismissedState.showLowCreditsAlertPill)

        let afterFiveMinWarning = TableStateReducer.reduce(
            dismissedState,
            ServerEnvelope(
                serverSeq: 2,
                payload: .notice(.lowCredits(remainingMinutes: 5, balanceCentiCredits: 5))
            )
        )
        XCTAssertEqual(
            LowCreditsAlert(remainingMinutes: 5, balanceCentiCredits: 5, dismissed: false),
            afterFiveMinWarning.lowCreditsAlert
        )
        XCTAssertNil(afterFiveMinWarning.noticeBanner)

        let afterZeroPaused = TableStateReducer.reduce(
            afterFiveMinWarning,
            ServerEnvelope(
                serverSeq: 3,
                payload: .notice(.tablePaused(reason: "Hosting credits depleted", zeroBalance: true))
            )
        )
        XCTAssertTrue(afterZeroPaused.isPaused)
        XCTAssertTrue(afterZeroPaused.pausedZeroBalance)
        XCTAssertEqual("Hosting credits depleted", afterZeroPaused.pauseReason)

        let pausedSnap = TableStateReducer.reduce(
            afterZeroPaused,
            ServerEnvelope(
                serverSeq: 4,
                payload: .snapshot(TableSnapshot(tableId: "100", isPaused: true))
            )
        )
        XCTAssertTrue(pausedSnap.isPaused)
        XCTAssertTrue(pausedSnap.pausedZeroBalance)
        XCTAssertEqual("Hosting credits depleted", pausedSnap.pauseReason)

        let resumedSnap = TableStateReducer.reduce(
            pausedSnap,
            ServerEnvelope(
                serverSeq: 5,
                payload: .snapshot(TableSnapshot(tableId: "100", isPaused: false))
            )
        )
        XCTAssertFalse(resumedSnap.isPaused)
        XCTAssertFalse(resumedSnap.pausedZeroBalance)
        XCTAssertNil(resumedSnap.pauseReason)
        // Snapshot with isPaused = false must NOT clear lowCreditsAlert
        XCTAssertNotNil(resumedSnap.lowCreditsAlert)

        let floorPaused = TableStateReducer.reduce(
            resumedSnap,
            ServerEnvelope(
                serverSeq: 6,
                payload: .notice(.tablePaused(reason: "Paused by host", zeroBalance: false))
            )
        )
        XCTAssertTrue(floorPaused.isPaused)
        XCTAssertFalse(floorPaused.pausedZeroBalance)
        XCTAssertEqual("Paused by host", floorPaused.pauseReason)
    }

    func testOneHandedChatUnreadBadgePreviewAndPrefsPersistence() {
        let suiteName = "clubpoker.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = UserPreferencesStore(defaults: defaults)
        let initialPrefs = store.loadDisplayPrefs()
        XCTAssertFalse(initialPrefs.chatFabOnLeft)
        XCTAssertFalse(initialPrefs.chatMuted)

        store.setChatFabOnLeft(true)
        store.setChatMuted(true)
        let savedPrefs = store.loadDisplayPrefs()
        XCTAssertTrue(savedPrefs.chatFabOnLeft)
        XCTAssertTrue(savedPrefs.chatMuted)

        let base = TableUiState(tableIdOrCode: "1", heroUserId: 10)

        // 1. Incoming opponent text increments unread & populates preview when closed & unmuted
        let afterOpponentText = TableStateReducer.reduce(
            base,
            ServerEnvelope(
                serverSeq: 1,
                serverTimeMs: 1_700_000_000_000,
                payload: .delta(
                    TableDelta(
                        handId: 5,
                        kind: .chat(
                            ChatEvent(
                                senderSeat: 1,
                                senderUserId: 20,
                                senderName: "Alice",
                                content: .text("Run it twice?")
                            )
                        )
                    )
                )
            )
        )
        XCTAssertEqual(1, afterOpponentText.unreadChatCount)
        XCTAssertEqual(20, afterOpponentText.latestChatPreview?.senderUserId)
        XCTAssertEqual(1_700_000_000_000, afterOpponentText.latestChatPreview?.timestampMs)
        XCTAssertEqual("Run it twice?", afterOpponentText.latestChatPreview?.text)

        // 2. Incoming opponent preset reaction increments unread & shows seat reaction, keeps text preview intact
        let afterReaction = TableStateReducer.reduce(
            afterOpponentText,
            ServerEnvelope(
                serverSeq: 2,
                serverTimeMs: 1_700_000_002_000,
                payload: .delta(
                    TableDelta(
                        handId: 5,
                        kind: .chat(
                            ChatEvent(
                                senderSeat: 2,
                                senderUserId: 30,
                                senderName: "Bob",
                                content: .presetReaction(PresetReaction.fire.id)
                            )
                        )
                    )
                )
            )
        )
        XCTAssertEqual(2, afterReaction.unreadChatCount)
        XCTAssertEqual("Run it twice?", afterReaction.latestChatPreview?.text)
        XCTAssertEqual(PresetReaction.fire.label, afterReaction.seatReactions[2])

        // 3. Hero's own message does not increment unread or populate preview
        var clearedPreview = afterReaction
        clearedPreview.latestChatPreview = nil
        let afterHeroText = TableStateReducer.reduce(
            clearedPreview,
            ServerEnvelope(
                serverSeq: 3,
                serverTimeMs: 1_700_000_003_000,
                payload: .delta(
                    TableDelta(
                        handId: 5,
                        kind: .chat(
                            ChatEvent(
                                senderSeat: 0,
                                senderUserId: 10,
                                senderName: "Hero",
                                content: .text("Sure")
                            )
                        )
                    )
                )
            )
        )
        XCTAssertEqual(2, afterHeroText.unreadChatCount)
        XCTAssertNil(afterHeroText.latestChatPreview)

        // 4. Open or muted table suppresses unread and preview
        var openState = base
        openState.chatOpen = true
        let whileOpen = TableStateReducer.reduce(
            openState,
            ServerEnvelope(
                serverSeq: 4,
                payload: .delta(
                    TableDelta(
                        handId: 5,
                        kind: .chat(
                            ChatEvent(senderSeat: 1, senderUserId: 20, senderName: "Alice", content: .text("Hello"))
                        )
                    )
                )
            )
        )
        XCTAssertEqual(0, whileOpen.unreadChatCount)
        XCTAssertNil(whileOpen.latestChatPreview)

        var mutedState = base
        mutedState.chatMuted = true
        let whileMuted = TableStateReducer.reduce(
            mutedState,
            ServerEnvelope(
                serverSeq: 5,
                payload: .delta(
                    TableDelta(
                        handId: 5,
                        kind: .chat(
                            ChatEvent(senderSeat: 1, senderUserId: 20, senderName: "Alice", content: .text("Muted"))
                        )
                    )
                )
            )
        )
        XCTAssertEqual(0, whileMuted.unreadChatCount)
        XCTAssertNil(whileMuted.latestChatPreview)
    }

    func testCleanIdleSnapshotClearsStaleWinnerBannerRevealedHandsShowPromptAndHoleCards() {
        let stale = TableUiState(
            tableIdOrCode: "ROOM1",
            ownerId: 10,
            handId: 42,
            street: .showdown,
            actingSeat: nil,
            boardA: [PokerCard(0), PokerCard(1), PokerCard(2), PokerCard(3), PokerCard(4)],
            seats: [
                SeatView(seat: 0, userId: 10, displayName: "Hero", stack: 1500, status: .active, holeCards: [PokerCard(50), PokerCard(51)], holeCardCount: 2, timebankChips: 3),
                SeatView(seat: 1, userId: 20, displayName: "Villain", stack: 500, status: .active, holeCards: [PokerCard(12), PokerCard(25)], holeCardCount: 2),
            ],
            lastAwards: [BoardPotAward(boardIndex: 0, potIndex: 0, winnerSeats: [0], amountEach: 500)],
            showdownRevealedSeats: [0, 1],
            revealedHandsBySeat: [1: [PokerCard(12), PokerCard(25)]],
            showMuckChoice: .both,
            showMuckCustomMask: 3,
            showMuckDecidedHandId: 42,
            lastActionBanner: "Hero won 500",
            heroUserId: 10,
            seatActionBadges: [0: SeatActionBadge(label: "CALL 20", kind: .call, seq: 1)]
        )
        XCTAssertTrue(stale.canManageTable)

        // Case 1: handId == 0 clean idle snapshot
        let idleZeroSnap = TableSnapshot(
            tableId: "1",
            handId: 0,
            street: .waiting,
            actingSeat: nil,
            boardA: [],
            seats: [
                SeatView(seat: 0, userId: 10, displayName: "Hero", stack: 1500, status: .active, holeCards: [], holeCardCount: 0, timebankChips: 3),
                SeatView(seat: 1, userId: 20, displayName: "Villain", stack: 500, status: .active, holeCards: [], holeCardCount: 0),
            ]
        )
        let afterZero = TableStateReducer.reduce(stale, ServerEnvelope(serverSeq: 2, payload: .snapshot(idleZeroSnap)))
        XCTAssertNil(afterZero.lastActionBanner)
        XCTAssertTrue(afterZero.lastAwards.isEmpty)
        XCTAssertTrue(afterZero.revealedHandsBySeat.isEmpty)
        XCTAssertTrue(afterZero.showdownRevealedSeats.isEmpty)
        XCTAssertNil(afterZero.showMuckChoice)
        XCTAssertEqual(0, afterZero.showMuckCustomMask)
        XCTAssertNil(afterZero.showMuckDecidedHandId)
        XCTAssertTrue(afterZero.seatActionBadges.isEmpty)
        XCTAssertTrue(afterZero.heroSeat?.holeCards.isEmpty ?? false)

        // Case 2: same handId != 0, but boardA empty, actingSeat nil, all seats have empty holeCards & holeCardCount == 0
        let idleEmptySeatsSnap = TableSnapshot(
            tableId: "1",
            handId: 42,
            street: .waiting,
            actingSeat: nil,
            boardA: [],
            seats: [
                SeatView(seat: 0, userId: 10, displayName: "Hero", stack: 1500, status: .active, holeCards: [], holeCardCount: 0),
                SeatView(seat: 1, userId: 20, displayName: "Villain", stack: 500, status: .active, holeCards: [], holeCardCount: 0),
            ]
        )
        let afterEmptySeats = TableStateReducer.reduce(stale, ServerEnvelope(serverSeq: 3, payload: .snapshot(idleEmptySeatsSnap)))
        XCTAssertNil(afterEmptySeats.lastActionBanner)
        XCTAssertTrue(afterEmptySeats.lastAwards.isEmpty)
        XCTAssertTrue(afterEmptySeats.revealedHandsBySeat.isEmpty)
        XCTAssertTrue(afterEmptySeats.showdownRevealedSeats.isEmpty)
        XCTAssertNil(afterEmptySeats.showMuckChoice)
        XCTAssertTrue(afterEmptySeats.heroSeat?.holeCards.isEmpty ?? false)
    }

    func testPreActionSnapshotAndDeltaTransitionsClearAppropriately() {
        let seats = [
            SeatView(seat: 0, userId: 10, displayName: "Hero", stack: 980, streetBet: 20, status: .active, holeCards: [PokerCard(50), PokerCard(51)], holeCardCount: 2),
            SeatView(seat: 1, userId: 20, displayName: "Villain", stack: 940, streetBet: 60, status: .active, holeCardCount: 2),
            SeatView(seat: 2, userId: 30, displayName: "Third", stack: 1000, streetBet: 0, status: .active, holeCardCount: 2),
        ]

        // 1. Snapshot while waiting for another seat hydrates viewerPreAction
        let snapWaiting = TableSnapshot(
            tableId: "1",
            handId: 50,
            street: .preflop,
            actingSeat: 2,
            boardA: [],
            seats: seats,
            currentBet: 60,
            minRaiseTo: 100,
            viewerPreAction: .call,
            viewerPreActionAmount: 60
        )
        let hydrated = TableStateReducer.reduce(
            TableUiState(heroUserId: 10),
            ServerEnvelope(serverSeq: 1, payload: .snapshot(snapWaiting))
        )
        XCTAssertEqual(.call, hydrated.viewerPreAction)
        XCTAssertEqual(60, hydrated.viewerPreActionAmount)

        // 2. Snapshot on hero's own turn clears viewerPreAction
        var snapHeroTurn = snapWaiting
        snapHeroTurn.actingSeat = 0
        let onHeroTurn = TableStateReducer.reduce(
            hydrated,
            ServerEnvelope(serverSeq: 2, payload: .snapshot(snapHeroTurn))
        )
        XCTAssertEqual(.none, onHeroTurn.viewerPreAction)
        XCTAssertEqual(0, onHeroTurn.viewerPreActionAmount)

        // 3. ActionApplied: flat call <= viewerPreActionAmount preserves .call; raise > viewerPreActionAmount clears .call and .check, preserves .callAny
        let flatCall = ActionApplied(seat: 2, actionKind: .call, amount: 60, newStack: 940, potTotal: 140, nextActorSeat: 1)
        let afterFlatCall = TableStateReducer.reduce(
            hydrated,
            ServerEnvelope(serverSeq: 2, payload: .delta(TableDelta(handId: 50, kind: .action(flatCall))))
        )
        XCTAssertEqual(.call, afterFlatCall.viewerPreAction)
        XCTAssertEqual(60, afterFlatCall.viewerPreActionAmount)

        let raiseEscalation = ActionApplied(seat: 2, actionKind: .raiseTo, amount: 120, newStack: 880, potTotal: 200, nextActorSeat: 1)
        let afterRaiseClearsCall = TableStateReducer.reduce(
            afterFlatCall,
            ServerEnvelope(serverSeq: 3, payload: .delta(TableDelta(handId: 50, kind: .action(raiseEscalation))))
        )
        XCTAssertEqual(.none, afterRaiseClearsCall.viewerPreAction)
        XCTAssertEqual(0, afterRaiseClearsCall.viewerPreActionAmount)

        var checkState = hydrated
        checkState.viewerPreAction = .check
        checkState.viewerPreActionAmount = 0
        let afterRaiseClearsCheck = TableStateReducer.reduce(
            checkState,
            ServerEnvelope(serverSeq: 4, payload: .delta(TableDelta(handId: 50, kind: .action(raiseEscalation))))
        )
        XCTAssertEqual(.none, afterRaiseClearsCheck.viewerPreAction)

        var callAnyState = hydrated
        callAnyState.viewerPreAction = .callAny
        callAnyState.viewerPreActionAmount = 0
        let afterRaiseKeepsCallAny = TableStateReducer.reduce(
            callAnyState,
            ServerEnvelope(serverSeq: 5, payload: .delta(TableDelta(handId: 50, kind: .action(raiseEscalation))))
        )
        XCTAssertEqual(.callAny, afterRaiseKeepsCallAny.viewerPreAction)

        // 4. ActionApplied passing turn to Hero clears .callAny
        let passToHero = ActionApplied(seat: 1, actionKind: .call, amount: 60, newStack: 880, potTotal: 260, nextActorSeat: 0)
        let afterPassToHero = TableStateReducer.reduce(
            afterRaiseKeepsCallAny,
            ServerEnvelope(serverSeq: 6, payload: .delta(TableDelta(handId: 50, kind: .action(passToHero))))
        )
        XCTAssertEqual(.none, afterPassToHero.viewerPreAction)
        XCTAssertEqual(0, afterPassToHero.viewerPreActionAmount)

        // 5. DealEvent street transition clears pre-action
        let afterStreetDeal = TableStateReducer.reduce(
            callAnyState,
            ServerEnvelope(serverSeq: 7, payload: .delta(TableDelta(handId: 50, kind: .deal(DealEvent(street: .flop, nextActorSeat: 1)))))
        )
        XCTAssertEqual(.none, afterStreetDeal.viewerPreAction)

        // 6. Award clears pre-action
        let afterAward = TableStateReducer.reduce(
            callAnyState,
            ServerEnvelope(serverSeq: 8, payload: .delta(TableDelta(handId: 50, kind: .award(DoubleBoardAwardEvent(awards: [BoardPotAward(winnerSeats: [0], amountEach: 200)])))))
        )
        XCTAssertEqual(.none, afterAward.viewerPreAction)

        // 7. clearFinishedHandIfPausedOrTerminated clears pre-action
        var pausedShowdown = callAnyState
        pausedShowdown.isPaused = true
        pausedShowdown.street = .showdown
        let cleaned = TableStateReducer.clearFinishedHandIfPausedOrTerminated(pausedShowdown)
        XCTAssertEqual(.none, cleaned.viewerPreAction)
        XCTAssertEqual(0, cleaned.viewerPreActionAmount)
    }

    func testDecodeFairnessHashFieldsAndReducerPropagationAndClearing() throws {
        func appendVarint(_ value: UInt64, to data: inout Data) {
            var v = value
            while (v & ~0x7F) != 0 {
                data.append(UInt8((v & 0x7F) | 0x80))
                v >>= 7
            }
            data.append(UInt8(v & 0x7F))
        }
        func appendTagVarint(_ field: Int, _ value: UInt64, to data: inout Data) {
            appendVarint(UInt64(field << 3), to: &data)
            appendVarint(value, to: &data)
        }
        func appendTagString(_ field: Int, _ str: String, to data: inout Data) {
            let utf8 = Data(str.utf8)
            appendVarint(UInt64((field << 3) | 2), to: &data)
            appendVarint(UInt64(utf8.count), to: &data)
            data.append(utf8)
        }

        let hash1 = String(repeating: "a", count: 64)
        var snapData = Data()
        appendTagVarint(8, 25, to: &snapData) // handId
        appendTagVarint(9, UInt64(Street.flop.rawValue), to: &snapData)
        appendTagVarint(11, 0, to: &snapData) // actingSeat = 0 (active hand)
        appendTagString(39, hash1, to: &snapData)

        var snapEnvData = Data()
        appendTagVarint(1, 5, to: &snapEnvData)
        appendVarint(UInt64((3 << 3) | 2), to: &snapEnvData)
        appendVarint(UInt64(snapData.count), to: &snapEnvData)
        snapEnvData.append(snapData)

        let snapEnv = try ProtoCodec.decodeServerEnvelope(snapEnvData)
        guard case let .snapshot(decodedSnap)? = snapEnv.payload else {
            return XCTFail("Expected snapshot payload")
        }
        XCTAssertEqual(hash1, decodedSnap.fairnessHash)

        var state = TableStateReducer.reduce(TableUiState(tableIdOrCode: "1", heroUserId: 1), snapEnv)
        XCTAssertEqual(hash1, state.fairnessHash)

        // Later street DealEvent without field 12 preserves current hand hash
        var turnDealData = Data()
        appendTagVarint(1, UInt64(Street.turn.rawValue), to: &turnDealData)
        var turnDeltaData = Data()
        appendTagVarint(1, 25, to: &turnDeltaData)
        appendVarint(UInt64((3 << 3) | 2), to: &turnDeltaData)
        appendVarint(UInt64(turnDealData.count), to: &turnDeltaData)
        turnDeltaData.append(turnDealData)
        var turnEnvData = Data()
        appendTagVarint(1, 6, to: &turnEnvData)
        appendVarint(UInt64((4 << 3) | 2), to: &turnEnvData)
        appendVarint(UInt64(turnDeltaData.count), to: &turnEnvData)
        turnEnvData.append(turnDeltaData)

        state = TableStateReducer.reduce(state, try ProtoCodec.decodeServerEnvelope(turnEnvData))
        XCTAssertEqual(hash1, state.fairnessHash)

        // New hand DealEvent carrying field 12 replaces fairnessHash
        let hash2 = String(repeating: "b", count: 64)
        var newDealData = Data()
        appendTagVarint(1, UInt64(Street.preflop.rawValue), to: &newDealData)
        appendTagString(12, hash2, to: &newDealData)
        var newDeltaData = Data()
        appendTagVarint(1, 26, to: &newDeltaData)
        appendVarint(UInt64((3 << 3) | 2), to: &newDeltaData)
        appendVarint(UInt64(newDealData.count), to: &newDeltaData)
        newDeltaData.append(newDealData)
        var newEnvData = Data()
        appendTagVarint(1, 7, to: &newEnvData)
        appendVarint(UInt64((4 << 3) | 2), to: &newEnvData)
        appendVarint(UInt64(newDeltaData.count), to: &newEnvData)
        newEnvData.append(newDeltaData)

        let decodedNewEnv = try ProtoCodec.decodeServerEnvelope(newEnvData)
        if case let .delta(delta)? = decodedNewEnv.payload, case let .deal(ev)? = delta.kind {
            XCTAssertEqual(hash2, ev.fairnessHash)
        } else {
            XCTFail("Expected deal delta payload")
        }
        state = TableStateReducer.reduce(state, decodedNewEnv)
        XCTAssertEqual(hash2, state.fairnessHash)

        // Finished & paused clears fairnessHash
        state.isPaused = true
        state.street = .showdown
        let cleared = TableStateReducer.clearFinishedHandIfPausedOrTerminated(state)
        XCTAssertEqual("", cleared.fairnessHash)
    }

    func testVerifyHandFairnessValidStandardRitDoubleBoardRabbitHuntAndTampering() {
        func sha256Hex(_ str: String) -> String {
            let digest = SHA256.hash(data: Data(str.utf8))
            return digest.map { String(format: "%02x", $0) }.joined()
        }
        func makeReplay(
            runoutCards: [Int],
            boardA: [Int],
            boardB: [Int]? = nil,
            rabbitHunt: [Int] = []
        ) -> HandReplayView {
            let salt = String(repeating: "0123456789abcdef", count: 4)
            let runoutCodes = runoutCards.map { PokerCard($0).canonicalCode }
            let preimage = "v1:runout=\(runoutCodes.joined(separator: ",")):salt=\(salt)"
            return HandReplayView(
                handId: 99,
                tableId: 1,
                variant: "Nlh",
                smallBlind: 10,
                bigBlind: 20,
                totalPot: 400,
                boardA: boardA,
                boardB: boardB,
                rabbitHuntCards: rabbitHunt,
                participants: [],
                anonymized: false,
                textSummary: "",
                fairness: HandFairnessProof(
                    hash: sha256Hex(preimage),
                    runout: runoutCodes,
                    runoutCards: runoutCards,
                    salt: salt,
                    preimage: preimage
                )
            )
        }

        // Canonical Ten card check: 34 = 2*13 + 8 -> 10 of Hearts = "Th"
        XCTAssertEqual("Th", PokerCard(34).canonicalCode)

        let runout = [51, 34, 0, 14, 29, 5, 19, 31, 40, 12]
        let standardWithRabbit = makeReplay(
            runoutCards: runout,
            boardA: [51, 34, 0, 14],
            rabbitHunt: [29]
        )
        XCTAssertEqual(.verified, verifyHandFairness(standardWithRabbit).status)

        let flopRit = makeReplay(
            runoutCards: runout,
            boardA: [51, 34, 0, 14, 29],
            boardB: [51, 34, 0, 5, 19]
        )
        XCTAssertEqual(.verified, verifyHandFairness(flopRit).status)

        let doubleBoard = makeReplay(
            runoutCards: runout,
            boardA: [runout[0], runout[1], runout[2], runout[6], runout[8]],
            boardB: [runout[3], runout[4], runout[5], runout[7], runout[9]]
        )
        XCTAssertEqual(.verified, verifyHandFairness(doubleBoard).status)

        var tamperedBoard = standardWithRabbit
        tamperedBoard.boardA = [51, 34, 0, 15]
        XCTAssertEqual(.mismatch, verifyHandFairness(tamperedBoard).status)

        var tamperedHash = standardWithRabbit
        tamperedHash.fairness?.hash = String(repeating: "f", count: 64)
        XCTAssertEqual(.mismatch, verifyHandFairness(tamperedHash).status)

        var legacy = standardWithRabbit
        legacy.fairness = nil
        XCTAssertEqual(.unavailable, verifyHandFairness(legacy).status)
    }

    func testSeedCeremonyProtoResponderAndLocalVerification() throws {
        func hex(_ data: Data) -> String {
            data.map { String(format: "%02x", $0) }.joined()
        }

        // 1. ServerEnvelope SeedCeremony round-trip
        let serverCommit = Data((1...32).map { UInt8($0) })
        let c0Commit = Data(repeating: 0x11, count: 32)
        let c1Commit = Data(repeating: 0x22, count: 32)
        let ev = SeedCeremonyEvent(
            handId: 77,
            phase: .reveal,
            serverCommit: serverCommit,
            clientCommits: [
                SeatSeedCommit(seat: 0, clientCommit: c0Commit),
                SeatSeedCommit(seat: 2, clientCommit: c1Commit),
            ]
        )
        let encodedEv = ProtoCodec.encodeServerEnvelopeForTest(
            ServerEnvelope(serverSeq: 99, serverTimeMs: 1234, payload: .seedCeremony(ev))
        )
        let decodedEv = try ProtoCodec.decodeServerEnvelope(encodedEv)
        XCTAssertEqual(.seedCeremony(ev), decodedEv.payload)

        // 2. ClientEnvelope SeedCommitCmd & SeedRevealCmd round-trip
        let commitEnv = ClientEnvelope(
            clientMsgId: 10,
            payload: .seedCommit(SeedCommitCmd(handId: 77, clientCommit: c0Commit))
        )
        let decodedCommit = try ProtoCodec.decodeClientEnvelope(ProtoCodec.encodeClientEnvelope(commitEnv))
        XCTAssertEqual(commitEnv, decodedCommit)

        let secretRaw = Data(repeating: 0x55, count: 32)
        let revealEnv = ClientEnvelope(
            clientMsgId: 11,
            payload: .seedReveal(SeedRevealCmd(handId: 77, clientSecret: secretRaw))
        )
        let decodedReveal = try ProtoCodec.decodeClientEnvelope(ProtoCodec.encodeClientEnvelope(revealEnv))
        XCTAssertEqual(revealEnv, decodedReveal)

        // 3. SeedCeremonyResponder generates SecRandomCopyBytes secret on Commit & reveals on Reveal
        let responder = SeedCeremonyResponder()
        guard case let .commit(handId: 88, clientCommit: respCommit) = responder.onEvent(
            SeedCeremonyEvent(handId: 88, phase: .commit, serverCommit: serverCommit)
        ) else {
            return XCTFail("Expected commit response")
        }
        guard case let .reveal(handId: 88, clientSecret: respSecret) = responder.onEvent(
            SeedCeremonyEvent(handId: 88, phase: .reveal, serverCommit: serverCommit)
        ) else {
            return XCTFail("Expected reveal response")
        }
        XCTAssertEqual(respSecret.count, 32)
        XCTAssertEqual(Data(SHA256.hash(data: respSecret)), respCommit)
        XCTAssertNil(responder.onEvent(SeedCeremonyEvent(handId: 88, phase: .reveal)))

        // 4. Local CP_SEED_V1 verification passes valid proof & rejects tampering
        let serverSeed = Data(repeating: 0x99, count: 32)
        var preimage = Data("CP_SEED_V1".utf8)
        preimage.append(serverSeed)
        preimage.append(respSecret)
        let finalSeed = Data(SHA256.hash(data: preimage))
        let proof = SeedCeremonyProof(
            serverSeed: hex(serverSeed),
            serverCommit: hex(Data(SHA256.hash(data: serverSeed))),
            finalSeed: hex(finalSeed),
            contributions: [
                SeedCeremonyContribution(
                    seat: 0,
                    playerId: 1,
                    clientCommit: hex(respCommit),
                    clientSecret: hex(respSecret),
                    verified: true
                ),
                SeedCeremonyContribution(
                    seat: 1,
                    playerId: 2,
                    clientCommit: String(repeating: "33", count: 32),
                    clientSecret: nil,
                    verified: false
                ),
            ],
            serverVerified: true
        )
        let replay = HandReplayView(
            handId: 88,
            tableId: 1,
            variant: "Nlh",
            smallBlind: 10,
            bigBlind: 20,
            totalPot: 40,
            boardA: [],
            boardB: nil,
            rabbitHuntCards: [],
            participants: [],
            anonymized: false,
            textSummary: "",
            seedCeremony: proof
        )
        let res = verifySeedCeremony(replay)
        XCTAssertEqual(.verified, res.status)
        XCTAssertTrue(res.serverCommitValid)
        XCTAssertTrue(res.finalSeedValid)
        XCTAssertEqual(1, res.verifiedContributors)
        XCTAssertEqual(2, res.totalContributors)

        var tampered = replay
        tampered.seedCeremony?.finalSeed = String(repeating: "00", count: 32)
        XCTAssertEqual(.mismatch, verifySeedCeremony(tampered).status)
    }

    func testOpponentPlo4CardsAndEquityPillsStayInsideArenaBounds() {
        let arenaW: CGFloat = 393
        let arenaH: CGFloat = 380
        for totalSeats in [6, 9] {
            let geom = computeSeatRingGeometry(
                widthDp: Float(arenaW),
                heightDp: Float(arenaH),
                totalSeats: totalSeats,
                edgeMarginDp: 14,
                bottomMarginDp: 18
            )
            for pos in geom.seats where pos.visualSlot != 0 {
                let layout = computeOpponentCardOverlayLayout(
                    seatCenterX: CGFloat(pos.centerX),
                    seatTopY: CGFloat(pos.top),
                    arenaWidth: arenaW,
                    cardCount: 4,
                    isRevealed: true,
                    hasOpponentCards: true,
                    compact: geom.compact,
                    hasFloatingPill: true,
                    hasStatusTag: true
                )
                let rowWidth = 4 * layout.cardWidth + 3 * layout.cardSpacing
                let leftEdge = CGFloat(pos.centerX) + layout.cardsOffsetX - rowWidth / 2
                let rightEdge = CGFloat(pos.centerX) + layout.cardsOffsetX + rowWidth / 2
                XCTAssertGreaterThanOrEqual(leftEdge, 6 - 0.01, "seat \(pos.visualSlot) clipped left in \(totalSeats)-max")
                XCTAssertLessThanOrEqual(rightEdge, arenaW - 6 + 0.01, "seat \(pos.visualSlot) clipped right in \(totalSeats)-max")

                let effectiveTopY = CGFloat(pos.top) - 10
                XCTAssertGreaterThanOrEqual(effectiveTopY + layout.pillOffsetY, 2 - 0.01, "seat \(pos.visualSlot) equity pill overlapped top bar in \(totalSeats)-max")
            }
        }
    }

    func testSpotlightShortestAngleAndSeatOpacity() {
        // Crossing -pi / +pi boundary rotates via shortest arc (~0.4 rad, not 5.88 rad)
        let current = Double.pi - 0.2
        let target = -Double.pi + 0.2
        let unwrapped = unwrapShortestAngle(from: current, to: target)
        XCTAssertEqual(unwrapped, current + 0.4, accuracy: 1e-6)

        // Reverse wrap
        let rev = unwrapShortestAngle(from: -Double.pi + 0.15, to: Double.pi - 0.15)
        XCTAssertEqual(rev, (-Double.pi + 0.15) - 0.3, accuracy: 1e-6)

        // Seat dimming rules
        XCTAssertEqual(actingSeatOpacity(isActing: true, isHero: false, isFolded: false, hasActiveActor: true, wonAmount: 0), 1.0)
        XCTAssertEqual(actingSeatOpacity(isActing: false, isHero: true, isFolded: false, hasActiveActor: true, wonAmount: 0), 1.0)
        XCTAssertEqual(actingSeatOpacity(isActing: false, isHero: false, isFolded: true, hasActiveActor: true, wonAmount: 0), 1.0)
        XCTAssertEqual(actingSeatOpacity(isActing: false, isHero: false, isFolded: false, hasActiveActor: true, wonAmount: 100), 1.0)
        XCTAssertEqual(actingSeatOpacity(isActing: false, isHero: false, isFolded: false, hasActiveActor: false, wonAmount: 0), 1.0)
        XCTAssertEqual(actingSeatOpacity(isActing: false, isHero: false, isFolded: false, hasActiveActor: true, wonAmount: 0), 0.80, accuracy: 1e-6)
    }

    func testHeroSeatBottomClearanceFitsTimebankAndTimerPills() {
        let viewports: [(Float, Float)] = [(375, 355), (393, 430)]
        for (w, h) in viewports {
            let compactArena = h < 365 || w < 380
            for totalSeats in [2, 6, 9] {
                let bottomMargin: Float = totalSeats >= 7 ? 28 : (compactArena ? 22 : 26)
                let geom = computeSeatRingGeometry(
                    widthDp: w,
                    heightDp: h,
                    totalSeats: totalSeats,
                    edgeMarginDp: 18,
                    bottomMarginDp: bottomMargin
                )
                let hero = geom.seats.first { $0.visualSlot == 0 }!
                let minRoomBelowCenter: Float = geom.compact ? 54 : 60
                XCTAssertGreaterThanOrEqual(
                    h - hero.centerY,
                    minRoomBelowCenter - 0.01,
                    "hero bottom pill clipped in \(totalSeats)-max (\(w)x\(h)): room=\(h - hero.centerY)"
                )
            }
        }
    }

    func testContextualChatPhrasesOrderByTableMoment() {
        let waiting = ChatQuickReplies.contextualPhrases(street: .waiting, isAllInRunout: false, ritOffered: false, hasAwards: false)
        XCTAssertEqual(waiting.first, "Hi all!")

        let inHand = ChatQuickReplies.contextualPhrases(street: .flop, isAllInRunout: false, ritOffered: false, hasAwards: false)
        XCTAssertEqual(inHand.first, "Tough spot")

        let river = ChatQuickReplies.contextualPhrases(street: .river, isAllInRunout: false, ritOffered: false, hasAwards: false)
        XCTAssertEqual(river.first, "Good bet")
        XCTAssertTrue(river.prefix(5).contains("What a river!"))

        let allIn = ChatQuickReplies.contextualPhrases(street: .turn, isAllInRunout: true, ritOffered: false, hasAwards: false)
        XCTAssertEqual(allIn.first, "Run it twice?")

        let rit = ChatQuickReplies.contextualPhrases(street: .flop, isAllInRunout: false, ritOffered: true, hasAwards: false)
        XCTAssertEqual(rit.first, "Run it twice?")

        let showdown = ChatQuickReplies.contextualPhrases(street: .showdown, isAllInRunout: false, ritOffered: false, hasAwards: true)
        XCTAssertEqual(showdown.first, "Nice hand!")
        XCTAssertEqual(Set(showdown).count, showdown.count, "contextual phrases must be deduplicated")
    }

    func testRecordSeedCeremonyTracksCommitRevealAndResetsOnNewHand() {
        let base = TableUiState(handId: 0)
        let serverCommit = Data([0x01, 0x0a, 0xff])
        let clientCommit = Data([0xde, 0xad, 0xbe, 0xef])
        let clientSecret = Data([0x11, 0x22, 0x33])

        let commitEvent = SeedCeremonyEvent(
            handId: 42,
            phase: .commit,
            serverCommit: serverCommit,
            clientCommits: []
        )
        let afterCommit = TableStateReducer.recordSeedCeremony(
            base,
            event: commitEvent,
            response: .commit(handId: 42, clientCommit: clientCommit)
        )
        XCTAssertEqual(afterCommit.seedCeremonyHandId, 42)
        XCTAssertTrue(afterCommit.heroParticipatedInShuffle)
        XCTAssertEqual(afterCommit.seedCeremonyContributorCount, 1)
        XCTAssertEqual(afterCommit.serverSeedCommitHex, "010aff")
        XCTAssertEqual(afterCommit.heroClientCommitHex, "deadbeef")

        let revealEvent = SeedCeremonyEvent(
            handId: 42,
            phase: .reveal,
            serverCommit: serverCommit,
            clientCommits: [
                SeatSeedCommit(seat: 0, clientCommit: clientCommit),
                SeatSeedCommit(seat: 1, clientCommit: Data([0x02])),
                SeatSeedCommit(seat: 2, clientCommit: Data([0x03])),
            ]
        )
        let afterReveal = TableStateReducer.recordSeedCeremony(
            afterCommit,
            event: revealEvent,
            response: .reveal(handId: 42, clientSecret: clientSecret)
        )
        XCTAssertEqual(afterReveal.seedCeremonyHandId, 42)
        XCTAssertTrue(afterReveal.heroParticipatedInShuffle)
        XCTAssertEqual(afterReveal.seedCeremonyContributorCount, 3)
        XCTAssertEqual(afterReveal.heroClientCommitHex, "deadbeef")

        let snap43 = ServerEnvelope(
            serverSeq: 10,
            serverTimeMs: 1000,
            payload: .snapshot(TableSnapshot(
                tableId: "1",
                variant: .nlh,
                maxSeats: 6,
                smallBlind: 10,
                bigBlind: 20,
                handId: 43,
                street: .preflop
            ))
        )
        let afterNextHand = TableStateReducer.reduce(afterReveal, snap43)
        XCTAssertEqual(afterNextHand.seedCeremonyHandId, 0)
        XCTAssertFalse(afterNextHand.heroParticipatedInShuffle)
        XCTAssertEqual(afterNextHand.seedCeremonyContributorCount, 0)
        XCTAssertEqual(afterNextHand.serverSeedCommitHex, "")
        XCTAssertEqual(afterNextHand.heroClientCommitHex, "")
    }

    func testPlo5DealReductionBombPotInvariantShowdownExplainerAndFiveCardOverlayBounds() {
        let initial = TableUiState(
            variant: .plo5,
            maxSeats: 6,
            smallBlind: 25,
            bigBlind: 50,
            seats: [
                SeatView(seat: 0, userId: 1, displayName: "Hero", stack: 2000, status: .active),
                SeatView(seat: 1, userId: 2, displayName: "Villain", stack: 2000, status: .active),
            ],
            heroUserId: 1
        )
        let heroFive = [51, 50, 49, 48, 47].map(PokerCard.init)
        let afterPlo5Deal = TableStateReducer.reduce(
            initial,
            ServerEnvelope(
                serverSeq: 1,
                payload: .delta(
                    TableDelta(
                        handId: 200,
                        kind: .deal(
                            DealEvent(
                                street: .preflop,
                                viewerHoleCards: heroFive,
                                dealerSeat: 0,
                                nextActorSeat: 1,
                                turnRemainingMs: 20_000,
                                turnToken: 1,
                                isBombPot: false,
                                potTotal: 75
                            )
                        )
                    )
                )
            )
        )
        XCTAssertEqual(5, afterPlo5Deal.heroSeat?.holeCards.count)
        XCTAssertEqual(5, afterPlo5Deal.heroSeat?.holeCardCount)
        XCTAssertEqual(5, afterPlo5Deal.seats[1].holeCardCount)
        XCTAssertEqual(["As", "Ks", "Qs", "Js", "Ts"], encodeLiveActivityCardCodes(afterPlo5Deal.heroSeat?.holeCards ?? []))

        // Double-board Bomb Pot on a PLO5 table still deals 4 cards per engine invariant
        let afterBombDeal = TableStateReducer.reduce(
            afterPlo5Deal,
            ServerEnvelope(
                serverSeq: 2,
                payload: .delta(
                    TableDelta(
                        handId: 201,
                        kind: .deal(
                            DealEvent(
                                street: .flop,
                                boardACards: [0, 1, 2].map(PokerCard.init),
                                boardBCards: [3, 4, 5].map(PokerCard.init),
                                viewerHoleCards: [51, 50, 49, 48].map(PokerCard.init),
                                dealerSeat: 1,
                                nextActorSeat: 0,
                                turnRemainingMs: 20_000,
                                turnToken: 2,
                                isBombPot: true,
                                isDoubleBoard: true,
                                potTotal: 200
                            )
                        )
                    )
                )
            )
        )
        XCTAssertEqual(4, afterBombDeal.seats[1].holeCardCount)

        // Show/muck pending checks all 5 bits (0b11111 = 31)
        var showdownState = afterPlo5Deal
        showdownState.street = .showdown
        showdownState.showMuckDecidedHandId = 200
        showdownState.showMuckChoice = .custom
        showdownState.showMuckCustomMask = 0b01111
        XCTAssertTrue(computeShowMuckPending(state: showdownState, hero: showdownState.heroSeat))
        showdownState.showMuckCustomMask = 0b11111
        XCTAssertFalse(computeShowMuckPending(state: showdownState, hero: showdownState.heroSeat))

        // Showdown explainer copy for PLO5 single and double board
        let singleAward = [BoardPotAward(boardIndex: 0, potIndex: 0, winnerSeats: [0], amountEach: 500)]
        XCTAssertEqual(
            "PLO5 rule: every player must use exactly 2 hole cards + 3 board cards (highlighted in gold).",
            explainShowdownWin(awards: singleAward, variant: .plo5, isDoubleBoard: false)
        )
        let dualAward = [
            BoardPotAward(boardIndex: 0, potIndex: 0, winnerSeats: [0], amountEach: 250),
            BoardPotAward(boardIndex: 1, potIndex: 0, winnerSeats: [1], amountEach: 250),
        ]
        XCTAssertEqual(
            "Double-board PLO5: each board awards half the pot using exactly 2 hole + 3 board cards.",
            explainShowdownWin(awards: dualAward, variant: .plo5, isDoubleBoard: true)
        )
        XCTAssertEqual(
            "Double-board PLO4: each board awards half the pot using exactly 2 hole + 3 board cards.",
            explainShowdownWin(awards: dualAward, variant: .plo5, isDoubleBoard: true, isBombPot: true)
        )

        // 5-card opponent card overlay bounds stay inside 6-max and 9-max arenas
        let arenaW: CGFloat = 375
        let arenaH: CGFloat = 355
        for totalSeats in [6, 9] {
            let geom = computeSeatRingGeometry(
                widthDp: Float(arenaW),
                heightDp: Float(arenaH),
                totalSeats: totalSeats,
                edgeMarginDp: 14,
                bottomMarginDp: 18
            )
            for pos in geom.seats where pos.visualSlot != 0 {
                let layout = computeOpponentCardOverlayLayout(
                    seatCenterX: CGFloat(pos.centerX),
                    seatTopY: CGFloat(pos.top),
                    arenaWidth: arenaW,
                    cardCount: 5,
                    isRevealed: true,
                    hasOpponentCards: true,
                    compact: geom.compact,
                    hasFloatingPill: true,
                    hasStatusTag: true
                )
                let rowWidth = 5 * layout.cardWidth + 4 * layout.cardSpacing
                let leftEdge = CGFloat(pos.centerX) + layout.cardsOffsetX - rowWidth / 2
                let rightEdge = CGFloat(pos.centerX) + layout.cardsOffsetX + rowWidth / 2
                XCTAssertGreaterThanOrEqual(leftEdge, 6 - 0.01, "seat \(pos.visualSlot) clipped left in \(totalSeats)-max PLO5")
                XCTAssertLessThanOrEqual(rightEdge, arenaW - 6 + 0.01, "seat \(pos.visualSlot) clipped right in \(totalSeats)-max PLO5")
            }
        }
    }
}
