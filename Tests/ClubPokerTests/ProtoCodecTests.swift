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
}
