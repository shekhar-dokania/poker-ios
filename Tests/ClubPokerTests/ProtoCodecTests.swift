import XCTest
@testable import ClubPokerCore

final class ProtoCodecTests: XCTestCase {
    func testPokerCardDecodingMatchesBackendCardRs() {
        // rank = raw % 13 (0=2 .. 12=A), suit = raw / 13 (0=♣, 1=♦, 2=♥, 3=♠)
        let twoClubs = PokerCard(0)
        XCTAssertEqual("2", twoClubs.rankText)
        XCTAssertEqual("♣", twoClubs.suitSymbol)
        XCTAssertFalse(twoClubs.isRed)

        let aceDiamonds = PokerCard(13 + 12)
        XCTAssertEqual("A", aceDiamonds.rankText)
        XCTAssertEqual("♦", aceDiamonds.suitSymbol)
        XCTAssertTrue(aceDiamonds.isRed)

        let aceSpades = PokerCard(51)
        XCTAssertEqual("A", aceSpades.rankText)
        XCTAssertEqual("♠", aceSpades.suitSymbol)
        XCTAssertFalse(aceSpades.isRed)

        // Invalid bytes (<0 or >=52) are filtered out on fromBytes
        let decoded = PokerCard.fromBytes(Data([0, 25, 51, 52, 255]))
        XCTAssertEqual([PokerCard(0), PokerCard(25), PokerCard(51)], decoded)
    }

    func testPlayerActionFrameStaysCompactUnder50Bytes() throws {
        let bytes = ProtoCodec.encodePlayerAction(
            clientMsgId: 42,
            handId: 1001,
            turnToken: 7,
            actionKind: .raiseTo,
            amount: 250
        )
        XCTAssertLessThan(bytes.count, 50, "Expected < 50 bytes, got \(bytes.count)")

        // Verify FloorCommand round-trip including ZigZag sint64 delta & ApproveBuyIn requestId
        let adjBytes = ProtoCodec.encodeFloorAdjustStack(
            clientMsgId: 13,
            seat: 2,
            delta: -1500,
            reason: "Misdeal chip correction"
        )
        let adjDecoded = try ProtoCodec.decodeClientEnvelope(adjBytes)
        XCTAssertEqual(13, adjDecoded.clientMsgId)
        XCTAssertEqual(
            .floorCmd(.adjustStack(AdjustStackCmd(seat: 2, delta: -1500, reason: "Misdeal chip correction"))),
            adjDecoded.payload
        )

        let approveBytes = ProtoCodec.encodeFloorApproveBuyIn(
            clientMsgId: 14,
            requestId: "req_1",
            userId: 77,
            amount: 10_000,
            approved: true
        )
        let approveDecoded = try ProtoCodec.decodeClientEnvelope(approveBytes)
        XCTAssertEqual(
            .floorCmd(.approveBuyIn(ApproveBuyIn(requestId: "req_1", userId: 77, amount: 10_000, approved: true))),
            approveDecoded.payload
        )

        // Verify ChatCommand oneof always=true for empty text and 0 reactionId + optional targetSeat = 0
        let emptyChatBytes = ProtoCodec.encodeChatText(clientMsgId: 15, text: "", targetSeat: 0)
        let emptyChatDecoded = try ProtoCodec.decodeClientEnvelope(emptyChatBytes)
        XCTAssertEqual(.chat(ChatCommand(content: .text(""), targetSeat: 0)), emptyChatDecoded.payload)

        let zeroReactBytes = ProtoCodec.encodeChatReaction(clientMsgId: 16, reactionId: 0)
        let zeroReactDecoded = try ProtoCodec.decodeClientEnvelope(zeroReactBytes)
        XCTAssertEqual(.chat(ChatCommand(content: .presetReaction(0), targetSeat: nil)), zeroReactDecoded.payload)
    }

    func testEncodeShowCardsSupportsAllShowMaskVariants() {
        let masks: [(ShowMask, UInt32)] = [
            (.muck, 0),
            (.first, 1),
            (.second, 2),
            (.both, 3),
            (.custom, 4),
        ]
        for (mask, expectedWire) in masks {
            let encoded = ProtoCodec.encodeShowCards(
                clientMsgId: 10,
                handId: 55,
                mask: mask,
                customMask: mask == .custom ? 5 : 0
            )
            XCTAssertFalse(encoded.isEmpty)
            XCTAssertEqual(expectedWire, mask.rawValue)
            guard let showFieldOffset = encoded.firstIndex(of: 0x2A) else {
                XCTFail("Expected ShowCardsCmd field tag 0x2A for \(mask)")
                continue
            }
            let bodyLen = Int(encoded[showFieldOffset + 1])
            let body = encoded[(showFieldOffset + 2)..<(showFieldOffset + 2 + bodyLen)]
            if mask == .muck {
                // Proto3 omits default enum value 0
                XCTAssertFalse(body.contains(0x10))
            } else {
                guard let maskTagIdx = body.firstIndex(of: 0x10) else {
                    XCTFail("Expected mask field tag 0x10 for \(mask)")
                    continue
                }
                XCTAssertEqual(UInt8(expectedWire), body[maskTagIdx + 1])
            }
        }
    }

    func testDecodeServerEnvelopePongAndActionAck() throws {
        // Hand-craft ServerEnvelope(seq=9, time=1000, Pong(client=500, server=1000))
        let pongBody = Data([
            0x08, 0xF4, 0x03, // field 1 = 500
            0x10, 0xE8, 0x07, // field 2 = 1000
        ])
        var envBytes = Data([0x08, 0x09]) // field 1: server_seq = 9
        envBytes.append(contentsOf: [0x10, 0xE8, 0x07]) // field 2: server_time_ms = 1000
        envBytes.append(0x32) // field 6 (Pong), wire type 2
        envBytes.append(UInt8(pongBody.count))
        envBytes.append(pongBody)

        let decoded = try ProtoCodec.decodeServerEnvelope(envBytes)
        XCTAssertEqual(9, decoded.serverSeq)
        XCTAssertEqual(1000, decoded.serverTimeMs)
        guard case let .pong(pong) = decoded.payload else {
            return XCTFail("Expected pong payload")
        }
        XCTAssertEqual(500, pong.clientTsMs)
        XCTAssertEqual(1000, pong.serverTsMs)

        // ActionAck decode
        let ackBody = Data([0x08, 0x07, 0x20, 0x01, 0x28, 0x01, 0x30, 0x00])
        var ackEnvBytes = Data([0x08, 0x0A, 0x2A, UInt8(ackBody.count)])
        ackEnvBytes.append(ackBody)
        let decodedAck = try ProtoCodec.decodeServerEnvelope(ackEnvBytes)
        guard case let .ack(ack) = decodedAck.payload else {
            return XCTFail("Expected ack payload")
        }
        XCTAssertEqual(7, ack.clientMsgId)
        XCTAssertTrue(ack.accepted)
        XCTAssertTrue(ack.duplicate)
        XCTAssertEqual(.none, ack.reason)
    }

    func testDecodeRitOfferRabbitHuntAndDoubleBoardAwardWireFrames() throws {
        // RitOfferEvent: timeout_ms=10000 (field 1), eligible_seats=[0,2] packed (field 2)
        let ritBody = Data([
            0x08, 0x90, 0x4E, // timeout_ms = 10000
            0x12, 0x02, 0x00, 0x02, // packed eligible_seats = [0, 2]
        ])
        var deltaRit = Data([0x08, 0x0C, 0x22, UInt8(ritBody.count)])
        deltaRit.append(ritBody)
        var envRitBytes = Data([0x08, 0x01, 0x22, UInt8(deltaRit.count)])
        envRitBytes.append(deltaRit)

        let envRit = try ProtoCodec.decodeServerEnvelope(envRitBytes)
        guard case let .delta(d1) = envRit.payload, case let .ritOffer(rit) = d1.kind else {
            return XCTFail("Expected RitOffer")
        }
        XCTAssertEqual(10_000, rit.timeoutMs)
        XCTAssertEqual([0, 2], rit.eligibleSeats)
        XCTAssertFalse(rit.isResolved)

        // RabbitHuntEvent: from_street=FLOP(2), cards=[10, 11], not_dealt=false, requested_by_seat=1
        let rhBody = Data([
            0x08, 0x02, // from_street = FLOP
            0x12, 0x02, 0x0A, 0x0B, // cards = [10, 11]
            0x20, 0x01, // requested_by_seat = 1
        ])
        var deltaRh = Data([0x08, 0x0C, 0x32, UInt8(rhBody.count)])
        deltaRh.append(rhBody)
        var envRhBytes = Data([0x08, 0x02, 0x22, UInt8(deltaRh.count)])
        envRhBytes.append(deltaRh)

        let envRh = try ProtoCodec.decodeServerEnvelope(envRhBytes)
        guard case let .delta(d2) = envRh.payload, case let .rabbitHunt(rh) = d2.kind else {
            return XCTFail("Expected RabbitHunt")
        }
        XCTAssertEqual(.flop, rh.fromStreet)
        XCTAssertEqual([PokerCard(10), PokerCard(11)], rh.cards)
        XCTAssertEqual(1, rh.requestedBySeat)

        // DoubleBoardAwardEvent with unpacked winner_seats, odd_chip_seat = 0, winning_cards, revealed_hands
        let descBytes = Data("Full House".utf8)
        var awardBody = Data([
            0x08, 0x01, // board_index = 1
            0x10, 0x00, // pot_index = 0
            0x18, 0x00, // unpacked winner_seats = 0
            0x18, 0x02, // unpacked winner_seats = 2
            0x20, 0xB8, 0x17, // amount_each = 3000
            0x28, 0x00, // odd_chip_seat = 0
            0x32, UInt8(descBytes.count),
        ])
        awardBody.append(descBytes)
        awardBody.append(contentsOf: [0x3A, 0x02, 0x0C, 0x19]) // winning_cards = [12, 25]

        let revealedBody = Data([0x08, 0x02, 0x12, 0x02, 0x01, 0x33]) // seat=2, cards=[1, 51]
        var dbaBody = Data([0x0A, UInt8(awardBody.count)])
        dbaBody.append(awardBody)
        dbaBody.append(contentsOf: [0x12, UInt8(revealedBody.count)])
        dbaBody.append(revealedBody)

        var deltaDba = Data([0x08, 0x0D, 0x2A, UInt8(dbaBody.count)])
        deltaDba.append(dbaBody)
        var envDbaBytes = Data([0x08, 0x03, 0x22, UInt8(deltaDba.count)])
        envDbaBytes.append(deltaDba)

        let envDba = try ProtoCodec.decodeServerEnvelope(envDbaBytes)
        guard case let .delta(d3) = envDba.payload, case let .award(dba) = d3.kind else {
            return XCTFail("Expected DoubleBoardAward")
        }
        XCTAssertEqual(1, dba.awards.count)
        XCTAssertEqual(1, dba.awards[0].boardIndex)
        XCTAssertEqual([0, 2], dba.awards[0].winnerSeats)
        XCTAssertEqual(3000, dba.awards[0].amountEach)
        XCTAssertEqual(0, dba.awards[0].oddChipSeat)
        XCTAssertEqual("Full House", dba.awards[0].handDescription)
        XCTAssertEqual([PokerCard(12), PokerCard(25)], dba.awards[0].winningCards)
        XCTAssertEqual([RevealedHand(seat: 2, cards: [PokerCard(1), PokerCard(51)])], dba.revealedHands)
    }

    func testSubmessageWireTypeMismatchThrowsProtoError() {
        // ClientEnvelope -> field 2 (JoinOrResume, wire 2) -> field 1 (table_id) encoded with wire 0 (0x08) instead of wire 2
        let badJoinInner = Data([0x08, 0x01])
        let badJoinEnv = Data([0x12, UInt8(badJoinInner.count)]) + badJoinInner
        XCTAssertThrowsError(try ProtoCodec.decodeClientEnvelope(badJoinEnv)) { error in
            XCTAssertEqual(error as? ProtoError, .invalidWireType(0))
        }

        // ServerEnvelope -> field 4 (TableDelta, wire 2) -> field 2 (ActionApplied, wire 2) -> field 3 (amount) encoded with wire 2 (0x1A) instead of wire 0
        let badActionInner = Data([0x1A, 0x01, 0x64])
        let badDelta = Data([0x12, UInt8(badActionInner.count)]) + badActionInner
        let badActionEnv = Data([0x22, UInt8(badDelta.count)]) + badDelta
        XCTAssertThrowsError(try ProtoCodec.decodeServerEnvelope(badActionEnv)) { error in
            XCTAssertEqual(error as? ProtoError, .invalidWireType(2))
        }

        // ServerEnvelope -> field 8 (SessionNotice, wire 2) -> field 2 (TakenOverByNewDevice, wire 2) -> field 1 (message) with wire 0
        let badNoticeSub = Data([0x08, 0x05])
        let badNotice = Data([0x12, UInt8(badNoticeSub.count)]) + badNoticeSub
        let badNoticeEnv = Data([0x42, UInt8(badNotice.count)]) + badNotice
        XCTAssertThrowsError(try ProtoCodec.decodeServerEnvelope(badNoticeEnv)) { error in
            XCTAssertEqual(error as? ProtoError, .invalidWireType(0))
        }
    }

    func testDecodeAllInRunoutFlagAndEquityBpsFieldsAndReduceCleanly() throws {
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

        func seatBytes(seatIdx: Int, userId: Int64, equityBps: Int?) -> Data {
            var d = Data()
            appendVarint(1 << 3, to: &d); appendVarint(UInt64(seatIdx), to: &d)
            appendVarint(2 << 3, to: &d); appendVarint(UInt64(userId), to: &d)
            appendVarint(6 << 3, to: &d); appendVarint(UInt64(SeatStatus.allIn.rawValue), to: &d)
            if let equityBps {
                appendVarint(13 << 3, to: &d); appendVarint(UInt64(equityBps), to: &d)
            }
            return d
        }

        var snapData = Data()
        for s in [seatBytes(seatIdx: 0, userId: 1, equityBps: 6850),
                  seatBytes(seatIdx: 1, userId: 2, equityBps: 0),
                  seatBytes(seatIdx: 2, userId: 3, equityBps: nil)] {
            appendVarint((20 << 3) | 2, to: &snapData)
            appendVarint(UInt64(s.count), to: &snapData)
            snapData.append(s)
        }
        appendVarint(8 << 3, to: &snapData); appendVarint(42, to: &snapData)
        appendVarint(9 << 3, to: &snapData); appendVarint(UInt64(Street.flop.rawValue), to: &snapData)
        appendVarint(30 << 3, to: &snapData); appendVarint(1, to: &snapData)

        var envData = Data()
        appendVarint(1 << 3, to: &envData); appendVarint(10, to: &envData)
        appendVarint((3 << 3) | 2, to: &envData)
        appendVarint(UInt64(snapData.count), to: &envData)
        envData.append(snapData)

        let decoded = try ProtoCodec.decodeServerEnvelope(envData)
        guard case let .snapshot(snap) = decoded.payload else {
            return XCTFail("Expected Snapshot")
        }
        XCTAssertTrue(snap.isAllInRunout)
        XCTAssertEqual(6850, snap.seats[0].equityBps)
        XCTAssertEqual(0, snap.seats[1].equityBps)
        XCTAssertNil(snap.seats[2].equityBps)

        let reduced = TableStateReducer.reduce(TableUiState(heroUserId: 1), decoded)
        XCTAssertTrue(reduced.isAllInRunout)
        XCTAssertEqual(6850, reduced.seats[0].equityBps)

        let afterAward = TableStateReducer.reduce(
            reduced,
            ServerEnvelope(
                serverSeq: 11,
                payload: .delta(
                    TableDelta(
                        handId: 42,
                        kind: .award(
                            DoubleBoardAwardEvent(awards: [BoardPotAward(winnerSeats: [0], amountEach: 2000)])
                        )
                    )
                )
            )
        )
        XCTAssertFalse(afterAward.isAllInRunout)
    }

    func testDecodeRoeBuyinApprovalAndTimebankChipSnapshotFields() throws {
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

        // SeatView: seat=0, user_id=7, timebank_chips=3 (field 14)
        var seatData = Data()
        appendVarint(1 << 3, to: &seatData); appendVarint(0, to: &seatData)
        appendVarint(2 << 3, to: &seatData); appendVarint(7, to: &seatData)
        appendVarint(6 << 3, to: &seatData); appendVarint(UInt64(SeatStatus.active.rawValue), to: &seatData)
        appendVarint(10 << 3, to: &seatData); appendVarint(90_000, to: &seatData)
        appendVarint(14 << 3, to: &seatData); appendVarint(3, to: &seatData)

        // TableSnapshot:
        // variant=1 (PLO4, field 3)
        // is_roe=true (field 33)
        // require_buyin_approval=true (field 34)
        // pending_buyin_request_count=2 (field 35)
        // timebank_chip_ms=30000 (field 36)
        var snapData = Data()
        appendVarint(3 << 3, to: &snapData); appendVarint(UInt64(GameVariant.plo4.rawValue), to: &snapData)
        appendVarint(8 << 3, to: &snapData); appendVarint(55, to: &snapData)
        appendVarint((20 << 3) | 2, to: &snapData)
        appendVarint(UInt64(seatData.count), to: &snapData)
        snapData.append(seatData)
        appendVarint(33 << 3, to: &snapData); appendVarint(1, to: &snapData)
        appendVarint(34 << 3, to: &snapData); appendVarint(1, to: &snapData)
        appendVarint(35 << 3, to: &snapData); appendVarint(2, to: &snapData)
        appendVarint(36 << 3, to: &snapData); appendVarint(30_000, to: &snapData)

        var envData = Data()
        appendVarint(1 << 3, to: &envData); appendVarint(12, to: &envData)
        appendVarint((3 << 3) | 2, to: &envData)
        appendVarint(UInt64(snapData.count), to: &envData)
        envData.append(snapData)

        let decoded = try ProtoCodec.decodeServerEnvelope(envData)
        guard case let .snapshot(snap) = decoded.payload else {
            return XCTFail("Expected Snapshot")
        }
        XCTAssertEqual(.plo4, snap.variant)
        XCTAssertTrue(snap.isRoe)
        XCTAssertTrue(snap.requireBuyinApproval)
        XCTAssertEqual(2, snap.pendingBuyinRequestCount)
        XCTAssertEqual(30_000, snap.timebankChipMs)
        XCTAssertEqual(1, snap.seats.count)
        XCTAssertEqual(3, snap.seats[0].timebankChips)

        let reduced = TableStateReducer.reduce(TableUiState(heroUserId: 7), decoded)
        XCTAssertTrue(reduced.isRoe)
        XCTAssertEqual(.plo4, reduced.variant)
        XCTAssertTrue(reduced.requireBuyinApproval)
        XCTAssertEqual(2, reduced.pendingBuyinRequestCount)
        XCTAssertEqual(30_000, reduced.timebankChipMs)
        XCTAssertEqual(3, reduced.heroSeat?.timebankChips)
    }

    func testPreActionKindWireMappingAndClientEnvelopeRoundTrip() throws {
        let expectedWires: [(PreActionKind, UInt32)] = [
            (.none, 0),
            (.checkOrFold, 1),
            (.check, 2),
            (.call, 3),
            (.callAny, 4),
            (.fold, 5),
        ]
        XCTAssertEqual(expectedWires.count, PreActionKind.allCases.count)
        for (kind, wire) in expectedWires {
            XCTAssertEqual(wire, kind.rawValue)
            XCTAssertEqual(kind, PreActionKind.fromWire(wire))
        }
        XCTAssertEqual(.none, PreActionKind.fromWire(99))

        // Zero-value submessage still emits ClientEnvelope field 12 (0x62 0x00)
        let noneBytes = ProtoCodec.encodeSetPreAction(clientMsgId: 1, handId: 0, kind: .none, expectedBet: 0)
        XCTAssertEqual(Data([0x08, 0x01, 0x62, 0x00]), noneBytes)
        let decodedNone = try ProtoCodec.decodeClientEnvelope(noneBytes)
        XCTAssertEqual(1, decodedNone.clientMsgId)
        XCTAssertEqual(.setPreAction(SetPreActionCmd(handId: 0, kind: .none, expectedBet: 0)), decodedNone.payload)

        // PRE_ACTION_CALL preserves expectedBet == currentBet
        for (idx, (kind, _)) in expectedWires.enumerated() {
            let expectedBet: Int64 = (kind == .call) ? 60 : 0
            let cmd = SetPreActionCmd(handId: 4242, kind: kind, expectedBet: expectedBet)
            let directBytes = ProtoCodec.encodeSetPreAction(
                clientMsgId: UInt64(100 + idx),
                handId: cmd.handId,
                kind: cmd.kind,
                expectedBet: cmd.expectedBet
            )
            let envBytes = ProtoCodec.encodeClientEnvelope(
                ClientEnvelope(clientMsgId: UInt64(100 + idx), payload: .setPreAction(cmd))
            )
            XCTAssertEqual(directBytes, envBytes)

            let decoded = try ProtoCodec.decodeClientEnvelope(directBytes)
            XCTAssertEqual(UInt64(100 + idx), decoded.clientMsgId)
            XCTAssertEqual(.setPreAction(cmd), decoded.payload)
        }

        // Wire type mismatch on ClientEnvelope field 12 throws ProtoError
        let badWire = Data([0x60, 0x01]) // field 12 with wire type 0 instead of 2
        XCTAssertThrowsError(try ProtoCodec.decodeClientEnvelope(badWire)) { error in
            XCTAssertEqual(error as? ProtoError, .invalidWireType(0))
        }
    }

    func testDecodeTableSnapshotViewerPreActionFields37And38() throws {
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
        appendVarint(8 << 3, to: &snapData); appendVarint(77, to: &snapData) // hand_id = 77
        appendVarint(9 << 3, to: &snapData); appendVarint(UInt64(Street.flop.rawValue), to: &snapData)
        appendVarint(37 << 3, to: &snapData); appendVarint(UInt64(PreActionKind.call.rawValue), to: &snapData)
        appendVarint(38 << 3, to: &snapData); appendVarint(60, to: &snapData)

        var envData = Data()
        appendVarint(1 << 3, to: &envData); appendVarint(15, to: &envData)
        appendVarint((3 << 3) | 2, to: &envData)
        appendVarint(UInt64(snapData.count), to: &envData)
        envData.append(snapData)

        let decoded = try ProtoCodec.decodeServerEnvelope(envData)
        guard case let .snapshot(snap) = decoded.payload else {
            return XCTFail("Expected Snapshot")
        }
        XCTAssertEqual(.call, snap.viewerPreAction)
        XCTAssertEqual(60, snap.viewerPreActionAmount)

        // Missing fields 37/38 default to .none / 0 (field 8 = hand_id = 5)
        let emptySnapEnv = try ProtoCodec.decodeServerEnvelope(Data([0x08, 0x01, 0x1A, 0x02, 0x40, 0x05]))
        guard case let .snapshot(emptySnap) = emptySnapEnv.payload else {
            return XCTFail("Expected Snapshot")
        }
        XCTAssertEqual(.none, emptySnap.viewerPreAction)
        XCTAssertEqual(0, emptySnap.viewerPreActionAmount)

        // Wrong wire type on field 37 throws invalidWireType
        var badSnap = Data()
        appendVarint((37 << 3) | 2, to: &badSnap)
        appendVarint(1, to: &badSnap)
        badSnap.append(0x03)
        var badEnv = Data()
        appendVarint((3 << 3) | 2, to: &badEnv)
        appendVarint(UInt64(badSnap.count), to: &badEnv)
        badEnv.append(badSnap)
        XCTAssertThrowsError(try ProtoCodec.decodeServerEnvelope(badEnv)) { error in
            XCTAssertEqual(error as? ProtoError, .invalidWireType(2))
        }
    }

    // MARK: - Layer 2 Cross-Repo Protobuf Wire Goldens

    private static func contractsProtoDir() throws -> URL {
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // ClubPokerTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // poker-ios
        let localDir = repoRoot.appendingPathComponent("contracts/v1/proto", isDirectory: true)
        if FileManager.default.fileExists(atPath: localDir.path) {
            return localDir
        }
        let siblingDir = repoRoot
            .deletingLastPathComponent() // workspace
            .appendingPathComponent("poker-backend/contracts/v1/proto", isDirectory: true)
        if FileManager.default.fileExists(atPath: siblingDir.path) {
            return siblingDir
        }
        XCTFail("Contracts proto directory not found at \(localDir.path) or \(siblingDir.path)")
        throw CocoaError(.fileNoSuchFile)
    }

    private func loadProtoGolden(_ name: String) throws -> Data {
        let url = try Self.contractsProtoDir().appendingPathComponent(name)
        return try Data(contentsOf: url)
    }

    func testClientProtoGoldensMatchRustByteForByte() throws {
        let joinGolden = try loadProtoGolden("client_join_or_resume.bin")
        let joinEncoded = ProtoCodec.encodeClientEnvelope(
            ClientEnvelope(
                clientMsgId: 1,
                payload: .join(
                    JoinOrResume(
                        tableId: "tbl-7001",
                        authJwt: "contract.golden.jwt",
                        lastSeenServerSeq: 42,
                        takeOver: false,
                        clientProtocolVersion: 1
                    )
                )
            )
        )
        XCTAssertEqual(joinGolden, joinEncoded, "client_join_or_resume.bin byte mismatch")

        let actionGolden = try loadProtoGolden("client_player_action.bin")
        let actionEncoded = ProtoCodec.encodeClientEnvelope(
            ClientEnvelope(
                clientMsgId: 2,
                payload: .action(
                    PlayerAction(
                        handId: 1001,
                        turnToken: 17,
                        actionKind: .raiseTo,
                        amount: 600
                    )
                )
            )
        )
        XCTAssertEqual(actionGolden, actionEncoded, "client_player_action.bin byte mismatch")

        let chatGolden = try loadProtoGolden("client_chat_command.bin")
        let chatEncoded = ProtoCodec.encodeClientEnvelope(
            ClientEnvelope(
                clientMsgId: 3,
                payload: .chat(
                    ChatCommand(
                        content: .presetReaction(4),
                        targetSeat: 3
                    )
                )
            )
        )
        XCTAssertEqual(chatGolden, chatEncoded, "client_chat_command.bin byte mismatch")
    }

    func testServerProtoGoldensDecodeAllKeyFields() throws {
        let expectedFairnessHash = "a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90"
        let fixedNowMs: Int64 = 1_766_500_000_000

        // 1. server_table_snapshot_plo4_rit.bin
        let snapEnv = try ProtoCodec.decodeServerEnvelope(try loadProtoGolden("server_table_snapshot_plo4_rit.bin"))
        XCTAssertEqual(55, snapEnv.serverSeq)
        XCTAssertEqual(UInt64(fixedNowMs), snapEnv.serverTimeMs)
        guard case let .snapshot(snap) = snapEnv.payload else {
            return XCTFail("Expected Snapshot payload in server_table_snapshot_plo4_rit.bin")
        }
        XCTAssertEqual("tbl-7001", snap.tableId)
        XCTAssertEqual("PLO4 High Society", snap.tableName)
        XCTAssertEqual(.plo4, snap.variant)
        XCTAssertEqual(6, snap.maxSeats)
        XCTAssertEqual(25, snap.smallBlind)
        XCTAssertEqual(50, snap.bigBlind)
        XCTAssertEqual(10, snap.ante)
        XCTAssertEqual(1001, snap.handId)
        XCTAssertEqual(.ritConsent, snap.street)
        XCTAssertEqual(0, snap.dealerSeat)
        XCTAssertEqual(2, snap.actingSeat)
        XCTAssertEqual(18, snap.turnToken)
        XCTAssertEqual(7_500, snap.turnRemainingMs)
        XCTAssertFalse(snap.isDisconnectGrace)
        XCTAssertFalse(snap.isPaused)
        XCTAssertFalse(snap.isDoubleBoard)
        XCTAssertEqual([PokerCard(12), PokerCard(24), PokerCard(36)], snap.boardA)
        XCTAssertTrue(snap.boardB.isEmpty)
        XCTAssertEqual(
            [
                PotView(amount: 2_400, eligibleSeats: [0, 2, 4]),
                PotView(amount: 800, eligibleSeats: [0, 2]),
            ],
            snap.pots
        )
        XCTAssertEqual(2, snap.seats.count)
        let alice = snap.seats[0]
        XCTAssertEqual(0, alice.seat)
        XCTAssertEqual(101, alice.userId)
        XCTAssertEqual("Alice", alice.displayName)
        XCTAssertEqual(0, alice.stack)
        XCTAssertEqual(1_200, alice.streetBet)
        XCTAssertEqual(.allIn, alice.status)
        XCTAssertEqual([51, 50, 49, 48].map(PokerCard.init), alice.holeCards)
        XCTAssertEqual(4, alice.holeCardCount)
        XCTAssertEqual(.good, alice.signal)
        XCTAssertEqual(30_000, alice.timebankRemainingMs)
        XCTAssertFalse(alice.isStraddling)
        XCTAssertEqual("avatar_ace", alice.avatarId)
        XCTAssertEqual(6_150, alice.equityBps)
        XCTAssertEqual(3, alice.timebankChips)

        let bob = snap.seats[1]
        XCTAssertEqual(2, bob.seat)
        XCTAssertEqual(102, bob.userId)
        XCTAssertEqual("Bob", bob.displayName)
        XCTAssertEqual(1_850, bob.stack)
        XCTAssertEqual(1_200, bob.streetBet)
        XCTAssertEqual(.allIn, bob.status)
        XCTAssertTrue(bob.holeCards.isEmpty, "Opponent hole cards must stay redacted")
        XCTAssertEqual(4, bob.holeCardCount)
        XCTAssertEqual(.fair, bob.signal)
        XCTAssertEqual(15_000, bob.timebankRemainingMs)
        XCTAssertTrue(bob.isStraddling)
        XCTAssertEqual("avatar_king", bob.avatarId)
        XCTAssertEqual(3_850, bob.equityBps)
        XCTAssertEqual(2, bob.timebankChips)

        XCTAssertEqual(1_200, snap.currentBet)
        XCTAssertEqual(2_400, snap.minRaiseTo)
        XCTAssertEqual([201, 202], snap.waitlistUserIds)
        XCTAssertTrue(snap.ritOffered)
        XCTAssertEqual(6_200, snap.ritRemainingMs)
        XCTAssertFalse(snap.rabbitHuntAvailable)
        XCTAssertTrue(snap.allowUtgStraddle)
        XCTAssertTrue(snap.allowMississippiStraddle)
        XCTAssertFalse(snap.viewerStraddleOptIn)
        XCTAssertFalse(snap.isAllInRunout)
        XCTAssertEqual(0, snap.postHandRemainingMs)
        XCTAssertFalse(snap.isTimebankActive)
        XCTAssertFalse(snap.isRoe)
        XCTAssertTrue(snap.requireBuyinApproval)
        XCTAssertEqual(1, snap.pendingBuyinRequestCount)
        XCTAssertEqual(15_000, snap.timebankChipMs)
        XCTAssertEqual(.call, snap.viewerPreAction)
        XCTAssertEqual(1_200, snap.viewerPreActionAmount)
        XCTAssertEqual(expectedFairnessHash, snap.fairnessHash)
        XCTAssertEqual(1_500, snap.viewerRatholeMinBuyin)
        XCTAssertEqual(fixedNowMs + 1_800_000, snap.viewerRatholeExpiresAtMs)
        XCTAssertEqual(fixedNowMs - 3_600_000, snap.tableCreatedAtMs)
        XCTAssertEqual(
            [
                RitSeatChoice(seat: 0, choice: .twice),
                RitSeatChoice(seat: 2, choice: .pending),
            ],
            snap.ritChoices
        )
        XCTAssertEqual(.none, snap.ritDecision)

        // 2. server_delta_deal_event.bin
        let dealEnv = try ProtoCodec.decodeServerEnvelope(try loadProtoGolden("server_delta_deal_event.bin"))
        XCTAssertEqual(56, dealEnv.serverSeq)
        XCTAssertEqual(UInt64(fixedNowMs + 1_000), dealEnv.serverTimeMs)
        guard case let .delta(dealDelta) = dealEnv.payload, case let .deal(deal) = dealDelta.kind else {
            return XCTFail("Expected DealEvent in server_delta_deal_event.bin")
        }
        XCTAssertEqual(1002, dealDelta.handId)
        XCTAssertEqual(.preflop, deal.street)
        XCTAssertTrue(deal.boardACards.isEmpty)
        XCTAssertTrue(deal.boardBCards.isEmpty)
        XCTAssertEqual([51, 38, 25, 12].map(PokerCard.init), deal.viewerHoleCards)
        XCTAssertEqual(1, deal.dealerSeat)
        XCTAssertEqual(3, deal.nextActorSeat)
        XCTAssertEqual(20_000, deal.turnRemainingMs)
        XCTAssertEqual(22, deal.turnToken)
        XCTAssertFalse(deal.isBombPot)
        XCTAssertFalse(deal.isDoubleBoard)
        XCTAssertEqual(135, deal.potTotal)
        XCTAssertEqual(expectedFairnessHash, deal.fairnessHash)

        // 3. server_delta_action_applied.bin
        let actionEnv = try ProtoCodec.decodeServerEnvelope(try loadProtoGolden("server_delta_action_applied.bin"))
        XCTAssertEqual(57, actionEnv.serverSeq)
        XCTAssertEqual(UInt64(fixedNowMs + 2_500), actionEnv.serverTimeMs)
        guard case let .delta(actionDelta) = actionEnv.payload, case let .action(action) = actionDelta.kind else {
            return XCTFail("Expected ActionApplied in server_delta_action_applied.bin")
        }
        XCTAssertEqual(1002, actionDelta.handId)
        XCTAssertEqual(3, action.seat)
        XCTAssertEqual(.raiseTo, action.actionKind)
        XCTAssertEqual(175, action.amount)
        XCTAssertEqual(4_825, action.newStack)
        XCTAssertEqual(310, action.potTotal)
        XCTAssertEqual(4, action.nextActorSeat)
        XCTAssertEqual(20_000, action.turnRemainingMs)
        XCTAssertFalse(action.isAutoAction)

        // 4. server_delta_rit_offer.bin
        let ritEnv = try ProtoCodec.decodeServerEnvelope(try loadProtoGolden("server_delta_rit_offer.bin"))
        XCTAssertEqual(58, ritEnv.serverSeq)
        XCTAssertEqual(UInt64(fixedNowMs + 3_000), ritEnv.serverTimeMs)
        guard case let .delta(ritDelta) = ritEnv.payload, case let .ritOffer(rit) = ritDelta.kind else {
            return XCTFail("Expected RitOfferEvent in server_delta_rit_offer.bin")
        }
        XCTAssertEqual(1002, ritDelta.handId)
        XCTAssertEqual(8_000, rit.timeoutMs)
        XCTAssertEqual([0, 2], rit.eligibleSeats)
        XCTAssertTrue(rit.isResolved)
        XCTAssertTrue(rit.accepted)
        XCTAssertEqual(
            [
                RitSeatChoice(seat: 0, choice: .twice),
                RitSeatChoice(seat: 2, choice: .twice),
            ],
            rit.choices
        )

        // 5. server_delta_double_board_award.bin
        let awardEnv = try ProtoCodec.decodeServerEnvelope(try loadProtoGolden("server_delta_double_board_award.bin"))
        XCTAssertEqual(59, awardEnv.serverSeq)
        XCTAssertEqual(UInt64(fixedNowMs + 4_500), awardEnv.serverTimeMs)
        guard case let .delta(awardDelta) = awardEnv.payload, case let .award(award) = awardDelta.kind else {
            return XCTFail("Expected DoubleBoardAwardEvent in server_delta_double_board_award.bin")
        }
        XCTAssertEqual(1002, awardDelta.handId)
        XCTAssertEqual(4_000, award.postHandTimeoutMs)
        XCTAssertEqual(2, award.awards.count)
        XCTAssertEqual(
            BoardPotAward(
                boardIndex: 0,
                potIndex: 0,
                winnerSeats: [0],
                amountEach: 1_201,
                oddChipSeat: 0,
                handDescription: "Full House, Aces full of Kings",
                winningCards: [51, 38, 25, 12, 37].map(PokerCard.init)
            ),
            award.awards[0]
        )
        XCTAssertEqual(
            BoardPotAward(
                boardIndex: 1,
                potIndex: 0,
                winnerSeats: [2],
                amountEach: 1_200,
                oddChipSeat: nil,
                handDescription: "Nut Flush, Ace-high",
                winningCards: [49, 45, 42, 40, 39].map(PokerCard.init)
            ),
            award.awards[1]
        )
        XCTAssertEqual(
            [
                RevealedHand(seat: 0, cards: [51, 50, 49, 48].map(PokerCard.init)),
                RevealedHand(seat: 2, cards: [47, 46, 45, 44].map(PokerCard.init)),
            ],
            award.revealedHands
        )

        // 6. server_action_ack.bin
        let ackEnv = try ProtoCodec.decodeServerEnvelope(try loadProtoGolden("server_action_ack.bin"))
        XCTAssertEqual(60, ackEnv.serverSeq)
        XCTAssertEqual(UInt64(fixedNowMs + 5_000), ackEnv.serverTimeMs)
        guard case let .ack(ack) = ackEnv.payload else {
            return XCTFail("Expected ActionAck in server_action_ack.bin")
        }
        XCTAssertEqual(2, ack.clientMsgId)
        XCTAssertEqual(1001, ack.handId)
        XCTAssertEqual(17, ack.turnToken)
        XCTAssertTrue(ack.accepted)
        XCTAssertFalse(ack.duplicate)
        XCTAssertEqual(.none, ack.reason)

        // 7. server_seed_ceremony.bin
        let seedEnv = try ProtoCodec.decodeServerEnvelope(try loadProtoGolden("server_seed_ceremony.bin"))
        XCTAssertEqual(61, seedEnv.serverSeq)
        XCTAssertEqual(UInt64(fixedNowMs + 6_000), seedEnv.serverTimeMs)
        guard case let .seedCeremony(seed) = seedEnv.payload else {
            return XCTFail("Expected SeedCeremonyEvent in server_seed_ceremony.bin")
        }
        XCTAssertEqual(1003, seed.handId)
        XCTAssertEqual(.reveal, seed.phase)
        XCTAssertEqual(Data(repeating: 0xAB, count: 32), seed.serverCommit)
        XCTAssertEqual(
            [
                SeatSeedCommit(seat: 0, clientCommit: Data(repeating: 0x11, count: 32)),
                SeatSeedCommit(seat: 2, clientCommit: Data(repeating: 0x22, count: 32)),
            ],
            seed.clientCommits
        )

        // 8. server_table_snapshot_plo5.bin
        let plo5Env = try ProtoCodec.decodeServerEnvelope(try loadProtoGolden("server_table_snapshot_plo5.bin"))
        XCTAssertEqual(62, plo5Env.serverSeq)
        XCTAssertEqual(UInt64(fixedNowMs + 7_000), plo5Env.serverTimeMs)
        guard case let .snapshot(plo5Snap) = plo5Env.payload else {
            return XCTFail("Expected Snapshot payload in server_table_snapshot_plo5.bin")
        }
        XCTAssertEqual("tbl-7005", plo5Snap.tableId)
        XCTAssertEqual("PLO5 High Society", plo5Snap.tableName)
        XCTAssertEqual(.plo5, plo5Snap.variant)
        XCTAssertEqual("PLO5", plo5Snap.variant.label)
        XCTAssertTrue(plo5Snap.variant.isOmaha)
        XCTAssertEqual(6, plo5Snap.maxSeats)
        XCTAssertEqual(25, plo5Snap.smallBlind)
        XCTAssertEqual(50, plo5Snap.bigBlind)
        XCTAssertEqual(0, plo5Snap.ante)
        XCTAssertEqual(1004, plo5Snap.handId)
        XCTAssertEqual(.flop, plo5Snap.street)
        XCTAssertEqual(0, plo5Snap.dealerSeat)
        XCTAssertEqual(2, plo5Snap.actingSeat)
        XCTAssertEqual(25, plo5Snap.turnToken)
        XCTAssertEqual(15_000, plo5Snap.turnRemainingMs)
        XCTAssertEqual([PokerCard(12), PokerCard(24), PokerCard(36)], plo5Snap.boardA)
        XCTAssertTrue(plo5Snap.boardB.isEmpty)
        XCTAssertEqual(2, plo5Snap.seats.count)
        XCTAssertEqual([51, 50, 49, 48, 47].map(PokerCard.init), plo5Snap.seats[0].holeCards)
        XCTAssertEqual(5, plo5Snap.seats[0].holeCardCount)
        XCTAssertTrue(plo5Snap.seats[1].holeCards.isEmpty, "Opponent PLO5 hole cards must stay redacted")
        XCTAssertEqual(5, plo5Snap.seats[1].holeCardCount)
        XCTAssertEqual(300, plo5Snap.currentBet)
        XCTAssertEqual(600, plo5Snap.minRaiseTo)
        XCTAssertTrue(plo5Snap.allowUtgStraddle)
        XCTAssertFalse(plo5Snap.isRoe)
        XCTAssertEqual(expectedFairnessHash, plo5Snap.fairnessHash)
    }

    func testGameVariantPlo5WireMappingAndIsOmaha() {
        XCTAssertEqual(.nlh, GameVariant.fromWire(0))
        XCTAssertEqual(.plo4, GameVariant.fromWire(1))
        XCTAssertEqual(.plo5, GameVariant.fromWire(2))
        XCTAssertEqual(.nlh, GameVariant.fromWire(99))
        XCTAssertFalse(GameVariant.nlh.isOmaha)
        XCTAssertTrue(GameVariant.plo4.isOmaha)
        XCTAssertTrue(GameVariant.plo5.isOmaha)
        XCTAssertEqual("PLO5", GameVariant.plo5.label)
    }
}
