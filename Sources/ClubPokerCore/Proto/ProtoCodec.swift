import Foundation

public enum ProtoError: Error, Equatable, Sendable {
    case unexpectedEof
    case invalidVarint
    case invalidWireType(UInt8)
    case invalidFieldNumber(UInt32)
    case lengthOverflow
    case invalidUtf8
    case recursionLimitExceeded
}

/// Zero-dependency Protobuf v3 binary encoder/decoder matching `poker.proto` & `ProtoCodec.kt` bit-for-bit.
public enum ProtoCodec {
    private static let wireVarint: UInt8 = 0
    private static let wire64: UInt8 = 1
    private static let wireLen: UInt8 = 2
    private static let wireStartGroup: UInt8 = 3
    private static let wireEndGroup: UInt8 = 4
    private static let wire32: UInt8 = 5
    private static let maxRecursionDepth = 64

    // MARK: - Low-level Writer

    private static func writeVarint(_ out: inout Data, _ value: UInt64) {
        var v = value
        while v >= 0x80 {
            out.append(UInt8((v & 0x7F) | 0x80))
            v >>= 7
        }
        out.append(UInt8(v & 0x7F))
    }

    private static func writeTag(_ out: inout Data, field: UInt32, wireType: UInt8) {
        writeVarint(&out, (UInt64(field) << 3) | UInt64(wireType))
    }

    private static func writeString(_ out: inout Data, field: UInt32, value: String, always: Bool = false) {
        if !always && value.isEmpty { return }
        let bytes = Data(value.utf8)
        writeTag(&out, field: field, wireType: wireLen)
        writeVarint(&out, UInt64(bytes.count))
        out.append(bytes)
    }

    private static func writeBytes(_ out: inout Data, field: UInt32, value: Data, always: Bool = false) {
        if !always && value.isEmpty { return }
        writeTag(&out, field: field, wireType: wireLen)
        writeVarint(&out, UInt64(value.count))
        out.append(value)
    }

    private static func writeUInt64(_ out: inout Data, field: UInt32, value: UInt64, always: Bool = false) {
        if !always && value == 0 { return }
        writeTag(&out, field: field, wireType: wireVarint)
        writeVarint(&out, value)
    }

    private static func writeInt64AsUInt64(_ out: inout Data, field: UInt32, value: Int64, always: Bool = false) {
        writeUInt64(&out, field: field, value: UInt64(bitPattern: value), always: always)
    }

    private static func writeSInt64(_ out: inout Data, field: UInt32, value: Int64, always: Bool = false) {
        if !always && value == 0 { return }
        let zigzag = UInt64(bitPattern: (value << 1) ^ (value >> 63))
        writeTag(&out, field: field, wireType: wireVarint)
        writeVarint(&out, zigzag)
    }

    private static func writeUInt32(_ out: inout Data, field: UInt32, value: UInt32, always: Bool = false) {
        if !always && value == 0 { return }
        writeTag(&out, field: field, wireType: wireVarint)
        writeVarint(&out, UInt64(value))
    }

    private static func writeBool(_ out: inout Data, field: UInt32, value: Bool, always: Bool = false) {
        if !always && !value { return }
        writeTag(&out, field: field, wireType: wireVarint)
        out.append(value ? 1 : 0)
    }

    private static func writeMessage(_ out: inout Data, field: UInt32, payload: Data) {
        writeTag(&out, field: field, wireType: wireLen)
        writeVarint(&out, UInt64(payload.count))
        out.append(payload)
    }

    private static func wrapClientEnvelope(clientMsgId: UInt64, payloadField: UInt32, payloadBytes: Data) -> Data {
        var out = Data()
        writeUInt64(&out, field: 1, value: clientMsgId)
        writeMessage(&out, field: payloadField, payload: payloadBytes)
        return out
    }

    // MARK: - ClientEnvelope Encoders

    public static func encodeClientEnvelope(_ env: ClientEnvelope) -> Data {
        var out = Data()
        writeUInt64(&out, field: 1, value: env.clientMsgId)
        guard let payload = env.payload else { return out }
        switch payload {
        case let .join(j):
            return encodeJoinOrResume(
                clientMsgId: env.clientMsgId,
                tableId: j.tableId,
                authJwt: j.authJwt,
                lastSeenServerSeq: j.lastSeenServerSeq,
                takeOver: j.takeOver,
                protocolVersion: j.clientProtocolVersion
            )
        case let .action(a):
            return encodePlayerAction(
                clientMsgId: env.clientMsgId,
                handId: a.handId,
                turnToken: a.turnToken,
                actionKind: a.actionKind,
                amount: a.amount
            )
        case let .rit(r):
            return encodeRitResponse(clientMsgId: env.clientMsgId, handId: r.handId, accept: r.accept)
        case let .showCards(s):
            return encodeShowCards(clientMsgId: env.clientMsgId, handId: s.handId, mask: s.mask, customMask: s.customMask)
        case let .rabbitHunt(rh):
            return encodeRabbitHunt(clientMsgId: env.clientMsgId, handId: rh.handId)
        case let .ack(ack):
            return encodeAckSeq(clientMsgId: env.clientMsgId, lastReceivedServerSeq: ack.lastReceivedServerSeq)
        case let .ping(p):
            return encodePing(clientMsgId: env.clientMsgId, clientTsMs: p.clientTsMs)
        case let .floorCmd(cmd):
            return encodeFloorCommand(clientMsgId: env.clientMsgId, command: cmd)
        case let .chat(chat):
            return encodeChatCommand(clientMsgId: env.clientMsgId, command: chat)
        case let .activateTimebank(tb):
            return encodeActivateTimebank(clientMsgId: env.clientMsgId, handId: tb.handId, turnToken: tb.turnToken)
        case let .setPreAction(cmd):
            return encodeSetPreAction(
                clientMsgId: env.clientMsgId,
                handId: cmd.handId,
                kind: cmd.kind,
                expectedBet: cmd.expectedBet
            )
        case let .seedCommit(cmd):
            return encodeSeedCommit(
                clientMsgId: env.clientMsgId,
                handId: cmd.handId,
                clientCommit: cmd.clientCommit
            )
        case let .seedReveal(cmd):
            return encodeSeedReveal(
                clientMsgId: env.clientMsgId,
                handId: cmd.handId,
                clientSecret: cmd.clientSecret
            )
        }
    }

    public static func encodeJoinOrResume(
        clientMsgId: UInt64,
        tableId: String,
        authJwt: String,
        lastSeenServerSeq: UInt64 = 0,
        takeOver: Bool = true,
        protocolVersion: UInt32 = 1
    ) -> Data {
        var join = Data()
        writeString(&join, field: 1, value: tableId)
        writeString(&join, field: 2, value: authJwt)
        writeUInt64(&join, field: 3, value: lastSeenServerSeq)
        writeBool(&join, field: 4, value: takeOver)
        writeUInt32(&join, field: 5, value: protocolVersion)
        return wrapClientEnvelope(clientMsgId: clientMsgId, payloadField: 2, payloadBytes: join)
    }

    public static func encodePlayerAction(
        clientMsgId: UInt64,
        handId: UInt64,
        turnToken: UInt64,
        actionKind: ActionKind,
        amount: Int64 = 0
    ) -> Data {
        var body = Data()
        writeUInt64(&body, field: 1, value: handId)
        writeUInt64(&body, field: 2, value: turnToken)
        writeUInt32(&body, field: 3, value: actionKind.rawValue)
        writeInt64AsUInt64(&body, field: 4, value: amount)
        return wrapClientEnvelope(clientMsgId: clientMsgId, payloadField: 3, payloadBytes: body)
    }

    public static func encodeRitResponse(clientMsgId: UInt64, handId: UInt64, accept: Bool) -> Data {
        var body = Data()
        writeUInt64(&body, field: 1, value: handId)
        writeBool(&body, field: 2, value: accept)
        return wrapClientEnvelope(clientMsgId: clientMsgId, payloadField: 4, payloadBytes: body)
    }

    public static func encodeShowCards(
        clientMsgId: UInt64,
        handId: UInt64,
        mask: ShowMask,
        customMask: UInt32 = 0
    ) -> Data {
        var body = Data()
        writeUInt64(&body, field: 1, value: handId)
        writeUInt32(&body, field: 2, value: mask.rawValue)
        writeUInt32(&body, field: 3, value: customMask)
        return wrapClientEnvelope(clientMsgId: clientMsgId, payloadField: 5, payloadBytes: body)
    }

    public static func encodeRabbitHunt(clientMsgId: UInt64, handId: UInt64) -> Data {
        var body = Data()
        writeUInt64(&body, field: 1, value: handId)
        return wrapClientEnvelope(clientMsgId: clientMsgId, payloadField: 6, payloadBytes: body)
    }

    public static func encodeAckSeq(clientMsgId: UInt64, lastReceivedServerSeq: UInt64) -> Data {
        var body = Data()
        writeUInt64(&body, field: 1, value: lastReceivedServerSeq)
        return wrapClientEnvelope(clientMsgId: clientMsgId, payloadField: 7, payloadBytes: body)
    }

    public static func encodePing(clientMsgId: UInt64, clientTsMs: UInt64) -> Data {
        var body = Data()
        writeUInt64(&body, field: 1, value: clientTsMs)
        return wrapClientEnvelope(clientMsgId: clientMsgId, payloadField: 8, payloadBytes: body)
    }

    public static func encodeFloorCommand(clientMsgId: UInt64, command: FloorCommand) -> Data {
        var floor = Data()
        switch command {
        case let .approveBuyIn(cmd):
            var body = Data()
            writeString(&body, field: 1, value: cmd.requestId)
            writeInt64AsUInt64(&body, field: 2, value: cmd.userId)
            writeInt64AsUInt64(&body, field: 3, value: cmd.amount)
            writeBool(&body, field: 4, value: cmd.approved)
            writeMessage(&floor, field: 1, payload: body)
        case let .pause(cmd):
            var body = Data()
            writeBool(&body, field: 1, value: cmd.paused)
            writeString(&body, field: 2, value: cmd.reason)
            writeMessage(&floor, field: 2, payload: body)
        case let .bombPot(cmd):
            var body = Data()
            writeInt64AsUInt64(&body, field: 1, value: cmd.ante)
            writeBool(&body, field: 2, value: cmd.doubleBoard)
            writeMessage(&floor, field: 3, payload: body)
        case let .kick(cmd):
            var body = Data()
            writeInt64AsUInt64(&body, field: 1, value: cmd.userId)
            writeUInt32(&body, field: 2, value: UInt32(max(0, cmd.seat)))
            writeBool(&body, field: 3, value: cmd.banFromClub)
            writeString(&body, field: 4, value: cmd.reason)
            writeMessage(&floor, field: 4, payload: body)
        case let .forceSitOut(cmd):
            var body = Data()
            writeInt64AsUInt64(&body, field: 1, value: cmd.userId)
            writeUInt32(&body, field: 2, value: UInt32(max(0, cmd.seat)))
            writeMessage(&floor, field: 5, payload: body)
        case let .adjustStack(cmd):
            var body = Data()
            writeUInt32(&body, field: 1, value: UInt32(max(0, cmd.seat)))
            writeSInt64(&body, field: 2, value: cmd.delta)
            writeString(&body, field: 3, value: cmd.reason)
            writeMessage(&floor, field: 6, payload: body)
        }
        return wrapClientEnvelope(clientMsgId: clientMsgId, payloadField: 9, payloadBytes: floor)
    }

    public static func encodeFloorPause(clientMsgId: UInt64, paused: Bool, reason: String) -> Data {
        encodeFloorCommand(clientMsgId: clientMsgId, command: .pause(PauseTable(paused: paused, reason: reason)))
    }

    public static func encodeFloorBombPot(clientMsgId: UInt64, ante: Int64, doubleBoard: Bool) -> Data {
        encodeFloorCommand(clientMsgId: clientMsgId, command: .bombPot(QueueBombPot(ante: ante, doubleBoard: doubleBoard)))
    }

    public static func encodeFloorApproveBuyIn(
        clientMsgId: UInt64,
        requestId: String,
        userId: Int64,
        amount: Int64,
        approved: Bool
    ) -> Data {
        encodeFloorCommand(
            clientMsgId: clientMsgId,
            command: .approveBuyIn(ApproveBuyIn(requestId: requestId, userId: userId, amount: amount, approved: approved))
        )
    }

    public static func encodeFloorKick(
        clientMsgId: UInt64,
        userId: Int64,
        seat: Int,
        banFromClub: Bool,
        reason: String
    ) -> Data {
        encodeFloorCommand(
            clientMsgId: clientMsgId,
            command: .kick(KickPlayer(userId: userId, seat: seat, banFromClub: banFromClub, reason: reason))
        )
    }

    public static func encodeFloorForceSitOut(clientMsgId: UInt64, userId: Int64, seat: Int) -> Data {
        encodeFloorCommand(clientMsgId: clientMsgId, command: .forceSitOut(ForceSitOut(userId: userId, seat: seat)))
    }

    public static func encodeFloorAdjustStack(
        clientMsgId: UInt64,
        seat: Int,
        delta: Int64,
        reason: String
    ) -> Data {
        encodeFloorCommand(
            clientMsgId: clientMsgId,
            command: .adjustStack(AdjustStackCmd(seat: seat, delta: delta, reason: reason))
        )
    }

    public static func encodeChatCommand(clientMsgId: UInt64, command: ChatCommand) -> Data {
        var chat = Data()
        if let content = command.content {
            switch content {
            case let .text(text):
                writeString(&chat, field: 1, value: text, always: true)
            case let .presetReaction(reactionId):
                writeUInt32(&chat, field: 2, value: UInt32(max(0, reactionId)), always: true)
            }
        }
        if let targetSeat = command.targetSeat {
            writeUInt32(&chat, field: 3, value: UInt32(max(0, targetSeat)), always: true)
        }
        return wrapClientEnvelope(clientMsgId: clientMsgId, payloadField: 10, payloadBytes: chat)
    }

    public static func encodeChatText(clientMsgId: UInt64, text: String, targetSeat: Int? = nil) -> Data {
        encodeChatCommand(clientMsgId: clientMsgId, command: ChatCommand(content: .text(text), targetSeat: targetSeat))
    }

    public static func encodeChatReaction(clientMsgId: UInt64, reactionId: Int, targetSeat: Int? = nil) -> Data {
        encodeChatCommand(
            clientMsgId: clientMsgId,
            command: ChatCommand(content: .presetReaction(reactionId), targetSeat: targetSeat)
        )
    }

    public static func encodeActivateTimebank(clientMsgId: UInt64, handId: UInt64, turnToken: UInt64) -> Data {
        var body = Data()
        writeUInt64(&body, field: 1, value: handId)
        writeUInt64(&body, field: 2, value: turnToken)
        return wrapClientEnvelope(clientMsgId: clientMsgId, payloadField: 11, payloadBytes: body)
    }

    public static func encodeSetPreAction(
        clientMsgId: UInt64,
        handId: UInt64,
        kind: PreActionKind,
        expectedBet: Int64 = 0
    ) -> Data {
        var body = Data()
        writeUInt64(&body, field: 1, value: handId)
        writeUInt32(&body, field: 2, value: kind.rawValue)
        writeInt64AsUInt64(&body, field: 3, value: expectedBet)
        return wrapClientEnvelope(clientMsgId: clientMsgId, payloadField: 12, payloadBytes: body)
    }

    public static func encodeSeedCommit(
        clientMsgId: UInt64,
        handId: UInt64,
        clientCommit: Data
    ) -> Data {
        var body = Data()
        writeUInt64(&body, field: 1, value: handId)
        writeBytes(&body, field: 2, value: clientCommit)
        return wrapClientEnvelope(clientMsgId: clientMsgId, payloadField: 13, payloadBytes: body)
    }

    public static func encodeSeedReveal(
        clientMsgId: UInt64,
        handId: UInt64,
        clientSecret: Data
    ) -> Data {
        var body = Data()
        writeUInt64(&body, field: 1, value: handId)
        writeBytes(&body, field: 2, value: clientSecret)
        return wrapClientEnvelope(clientMsgId: clientMsgId, payloadField: 14, payloadBytes: body)
    }

    // MARK: - Low-level Reader

    private final class Reader {
        private let bytes: [UInt8]
        private var pos: Int
        private let limit: Int
        private var depth: Int

        init(_ data: Data, start: Int = 0, limit: Int? = nil, depth: Int = 0) {
            self.bytes = [UInt8](data)
            self.pos = start
            self.limit = limit ?? data.count
            self.depth = depth
        }

        private init(bytes: [UInt8], start: Int, limit: Int, depth: Int) {
            self.bytes = bytes
            self.pos = start
            self.limit = limit
            self.depth = depth
        }

        var hasRemaining: Bool { pos < limit }

        func readByte() throws -> UInt8 {
            guard pos < limit else { throw ProtoError.unexpectedEof }
            let b = bytes[pos]
            pos += 1
            return b
        }

        func readVarint() throws -> UInt64 {
            var result: UInt64 = 0
            var shift: UInt64 = 0
            for idx in 0..<10 {
                let b = try readByte()
                if idx == 9 && (b & 0xFE) != 0 {
                    throw ProtoError.invalidVarint
                }
                result |= UInt64(b & 0x7F) << shift
                if (b & 0x80) == 0 {
                    return result
                }
                shift += 7
            }
            throw ProtoError.invalidVarint
        }

        func readSInt64() throws -> Int64 {
            let u = try readVarint()
            return Int64(bitPattern: (u >> 1) ^ (0 &- (u & 1)))
        }

        func readU32() throws -> UInt32 {
            let v = try readVarint()
            return UInt32(truncatingIfNeeded: v)
        }

        func readInt() throws -> Int {
            Int(try readU32())
        }

        func readInt64() throws -> Int64 {
            Int64(bitPattern: try readVarint())
        }

        func readBytes() throws -> Data {
            let rawLen = try readVarint()
            guard rawLen <= UInt64(limit - pos) else {
                throw ProtoError.lengthOverflow
            }
            let len = Int(rawLen)
            let slice = Data(bytes[pos..<(pos + len)])
            pos += len
            return slice
        }

        func readString() throws -> String {
            let data = try readBytes()
            guard let s = String(data: data, encoding: .utf8) else {
                throw ProtoError.invalidUtf8
            }
            return s
        }

        func readSubReader() throws -> Reader {
            guard depth < maxRecursionDepth else {
                throw ProtoError.recursionLimitExceeded
            }
            let rawLen = try readVarint()
            guard rawLen <= UInt64(limit - pos) else {
                throw ProtoError.lengthOverflow
            }
            let len = Int(rawLen)
            let sub = Reader(bytes: bytes, start: pos, limit: pos + len, depth: depth + 1)
            pos += len
            return sub
        }

        func readVarintField(wire: UInt8) throws -> UInt64 {
            guard wire == wireVarint else { throw ProtoError.invalidWireType(wire) }
            return try readVarint()
        }

        func readSInt64Field(wire: UInt8) throws -> Int64 {
            guard wire == wireVarint else { throw ProtoError.invalidWireType(wire) }
            return try readSInt64()
        }

        func readU32Field(wire: UInt8) throws -> UInt32 {
            guard wire == wireVarint else { throw ProtoError.invalidWireType(wire) }
            return try readU32()
        }

        func readIntField(wire: UInt8) throws -> Int {
            guard wire == wireVarint else { throw ProtoError.invalidWireType(wire) }
            return try readInt()
        }

        func readInt64Field(wire: UInt8) throws -> Int64 {
            guard wire == wireVarint else { throw ProtoError.invalidWireType(wire) }
            return try readInt64()
        }

        func readBoolField(wire: UInt8) throws -> Bool {
            guard wire == wireVarint else { throw ProtoError.invalidWireType(wire) }
            return try readVarint() != 0
        }

        func readBytesField(wire: UInt8) throws -> Data {
            guard wire == wireLen else { throw ProtoError.invalidWireType(wire) }
            return try readBytes()
        }

        func readStringField(wire: UInt8) throws -> String {
            guard wire == wireLen else { throw ProtoError.invalidWireType(wire) }
            return try readString()
        }

        func readSubReaderField(wire: UInt8) throws -> Reader {
            guard wire == wireLen else { throw ProtoError.invalidWireType(wire) }
            return try readSubReader()
        }

        func readRepeatedU32(wire: UInt8, into dest: inout [Int]) throws {
            if wire == wireLen {
                let sub = try readSubReader()
                while sub.hasRemaining {
                    dest.append(try sub.readInt())
                }
            } else if wire == wireVarint {
                dest.append(try readInt())
            } else {
                throw ProtoError.invalidWireType(wire)
            }
        }

        func readRepeatedInt64(wire: UInt8, into dest: inout [Int64]) throws {
            if wire == wireLen {
                let sub = try readSubReader()
                while sub.hasRemaining {
                    dest.append(try sub.readInt64())
                }
            } else if wire == wireVarint {
                dest.append(try readInt64())
            } else {
                throw ProtoError.invalidWireType(wire)
            }
        }

        func skip(wire: UInt8) throws {
            switch wire {
            case wireVarint:
                _ = try readVarint()
            case wire64:
                guard limit - pos >= 8 else { throw ProtoError.unexpectedEof }
                pos += 8
            case wireLen:
                let rawLen = try readVarint()
                guard rawLen <= UInt64(limit - pos) else { throw ProtoError.lengthOverflow }
                pos += Int(rawLen)
            case wire32:
                guard limit - pos >= 4 else { throw ProtoError.unexpectedEof }
                pos += 4
            case wireStartGroup:
                guard depth < maxRecursionDepth else { throw ProtoError.recursionLimitExceeded }
                depth += 1
                defer { depth -= 1 }
                while hasRemaining {
                    let tag = try readVarint()
                    let innerWire = UInt8(tag & 0x7)
                    if innerWire == wireEndGroup {
                        return
                    }
                    try skip(wire: innerWire)
                }
                throw ProtoError.unexpectedEof
            case wireEndGroup:
                throw ProtoError.invalidWireType(wire)
            default:
                throw ProtoError.invalidWireType(wire)
            }
        }

        func forEachField(_ body: (UInt32, UInt8) throws -> Bool) throws {
            while hasRemaining {
                let tag = try readVarint()
                let fieldRaw = tag >> 3
                if fieldRaw == 0 || fieldRaw > 536_870_911 {
                    throw ProtoError.invalidFieldNumber(UInt32(truncatingIfNeeded: fieldRaw))
                }
                let field = UInt32(fieldRaw)
                let wire = UInt8(tag & 0x7)
                if wire > 5 {
                    throw ProtoError.invalidWireType(wire)
                }
                let handled = try body(field, wire)
                if !handled {
                    try skip(wire: wire)
                }
            }
        }
    }

    // MARK: - ServerEnvelope Decoder

    public static func decodeServerEnvelope(_ data: Data) throws -> ServerEnvelope {
        let r = Reader(data)
        var seq: UInt64 = 0
        var timeMs: UInt64 = 0
        var payload: ServerPayload?

        try r.forEachField { field, wire in
            switch field {
            case 1:
                guard wire == wireVarint else { throw ProtoError.invalidWireType(wire) }
                seq = try r.readVarint()
                return true
            case 2:
                guard wire == wireVarint else { throw ProtoError.invalidWireType(wire) }
                timeMs = try r.readVarint()
                return true
            case 3:
                guard wire == wireLen else { throw ProtoError.invalidWireType(wire) }
                payload = .snapshot(try decodeTableSnapshot(r.readSubReader()))
                return true
            case 4:
                guard wire == wireLen else { throw ProtoError.invalidWireType(wire) }
                payload = .delta(try decodeTableDelta(r.readSubReader()))
                return true
            case 5:
                guard wire == wireLen else { throw ProtoError.invalidWireType(wire) }
                payload = .ack(try decodeActionAck(r.readSubReader()))
                return true
            case 6:
                guard wire == wireLen else { throw ProtoError.invalidWireType(wire) }
                payload = .pong(try decodePong(r.readSubReader()))
                return true
            case 7:
                guard wire == wireLen else { throw ProtoError.invalidWireType(wire) }
                payload = .signalUpdate(try decodeSignalMap(r.readSubReader()))
                return true
            case 8:
                guard wire == wireLen else { throw ProtoError.invalidWireType(wire) }
                payload = .notice(try decodeSessionNotice(r.readSubReader()))
                return true
            case 9:
                guard wire == wireLen else { throw ProtoError.invalidWireType(wire) }
                payload = .seedCeremony(try decodeSeedCeremonyEvent(r.readSubReader()))
                return true
            default:
                return false
            }
        }
        return ServerEnvelope(serverSeq: seq, serverTimeMs: timeMs, payload: payload)
    }

    public static func encodeServerEnvelopeForTest(_ env: ServerEnvelope) -> Data {
        var out = Data()
        writeUInt64(&out, field: 1, value: env.serverSeq)
        writeUInt64(&out, field: 2, value: env.serverTimeMs)
        if case let .seedCeremony(ev) = env.payload {
            var evData = Data()
            writeUInt64(&evData, field: 1, value: ev.handId)
            writeUInt32(&evData, field: 2, value: ev.phase.rawValue)
            writeBytes(&evData, field: 3, value: ev.serverCommit)
            for item in ev.clientCommits {
                var cData = Data()
                writeUInt32(&cData, field: 1, value: UInt32(max(0, item.seat)))
                writeBytes(&cData, field: 2, value: item.clientCommit)
                writeMessage(&evData, field: 4, payload: cData)
            }
            writeMessage(&out, field: 9, payload: evData)
        }
        return out
    }

    // MARK: - ClientEnvelope Decoder (for round-trip & contract testing)

    public static func decodeClientEnvelope(_ data: Data) throws -> ClientEnvelope {
        let r = Reader(data)
        var msgId: UInt64 = 0
        var payload: ClientPayload?

        try r.forEachField { field, wire in
            switch field {
            case 1:
                guard wire == wireVarint else { throw ProtoError.invalidWireType(wire) }
                msgId = try r.readVarint()
                return true
            case 2:
                guard wire == wireLen else { throw ProtoError.invalidWireType(wire) }
                payload = .join(try decodeJoinOrResume(r.readSubReader()))
                return true
            case 3:
                guard wire == wireLen else { throw ProtoError.invalidWireType(wire) }
                payload = .action(try decodePlayerAction(r.readSubReader()))
                return true
            case 4:
                guard wire == wireLen else { throw ProtoError.invalidWireType(wire) }
                payload = .rit(try decodeRitResponse(r.readSubReader()))
                return true
            case 5:
                guard wire == wireLen else { throw ProtoError.invalidWireType(wire) }
                payload = .showCards(try decodeShowCardsCmd(r.readSubReader()))
                return true
            case 6:
                guard wire == wireLen else { throw ProtoError.invalidWireType(wire) }
                payload = .rabbitHunt(try decodeRabbitHuntCmd(r.readSubReader()))
                return true
            case 7:
                guard wire == wireLen else { throw ProtoError.invalidWireType(wire) }
                payload = .ack(try decodeAckSeq(r.readSubReader()))
                return true
            case 8:
                guard wire == wireLen else { throw ProtoError.invalidWireType(wire) }
                payload = .ping(try decodePing(r.readSubReader()))
                return true
            case 9:
                guard wire == wireLen else { throw ProtoError.invalidWireType(wire) }
                if let cmd = try decodeFloorCommand(r.readSubReader()) {
                    payload = .floorCmd(cmd)
                }
                return true
            case 10:
                guard wire == wireLen else { throw ProtoError.invalidWireType(wire) }
                payload = .chat(try decodeChatCommand(r.readSubReader()))
                return true
            case 11:
                guard wire == wireLen else { throw ProtoError.invalidWireType(wire) }
                payload = .activateTimebank(try decodeActivateTimebankCmd(r.readSubReader()))
                return true
            case 12:
                guard wire == wireLen else { throw ProtoError.invalidWireType(wire) }
                payload = .setPreAction(try decodeSetPreActionCmd(r.readSubReader()))
                return true
            case 13:
                guard wire == wireLen else { throw ProtoError.invalidWireType(wire) }
                payload = .seedCommit(try decodeSeedCommitCmd(r.readSubReader()))
                return true
            case 14:
                guard wire == wireLen else { throw ProtoError.invalidWireType(wire) }
                payload = .seedReveal(try decodeSeedRevealCmd(r.readSubReader()))
                return true
            default:
                return false
            }
        }
        return ClientEnvelope(clientMsgId: msgId, payload: payload)
    }

    private static func decodeJoinOrResume(_ r: Reader) throws -> JoinOrResume {
        var out = JoinOrResume(tableId: "", authJwt: "", lastSeenServerSeq: 0, takeOver: false, clientProtocolVersion: 0)
        try r.forEachField { field, wire in
            switch field {
            case 1: out.tableId = try r.readStringField(wire: wire); return true
            case 2: out.authJwt = try r.readStringField(wire: wire); return true
            case 3: out.lastSeenServerSeq = try r.readVarintField(wire: wire); return true
            case 4: out.takeOver = try r.readBoolField(wire: wire); return true
            case 5: out.clientProtocolVersion = try r.readU32Field(wire: wire); return true
            default: return false
            }
        }
        return out
    }

    private static func decodePlayerAction(_ r: Reader) throws -> PlayerAction {
        var out = PlayerAction()
        try r.forEachField { field, wire in
            switch field {
            case 1: out.handId = try r.readVarintField(wire: wire); return true
            case 2: out.turnToken = try r.readVarintField(wire: wire); return true
            case 3: out.actionKind = ActionKind.fromWire(try r.readU32Field(wire: wire)); return true
            case 4: out.amount = try r.readInt64Field(wire: wire); return true
            default: return false
            }
        }
        return out
    }

    private static func decodeRitResponse(_ r: Reader) throws -> RitResponse {
        var out = RitResponse()
        try r.forEachField { field, wire in
            switch field {
            case 1: out.handId = try r.readVarintField(wire: wire); return true
            case 2: out.accept = try r.readBoolField(wire: wire); return true
            default: return false
            }
        }
        return out
    }

    private static func decodeShowCardsCmd(_ r: Reader) throws -> ShowCardsCmd {
        var out = ShowCardsCmd()
        try r.forEachField { field, wire in
            switch field {
            case 1: out.handId = try r.readVarintField(wire: wire); return true
            case 2: out.mask = ShowMask.fromWire(try r.readU32Field(wire: wire)); return true
            case 3: out.customMask = try r.readU32Field(wire: wire); return true
            default: return false
            }
        }
        return out
    }

    private static func decodeRabbitHuntCmd(_ r: Reader) throws -> RabbitHuntCmd {
        var out = RabbitHuntCmd()
        try r.forEachField { field, wire in
            if field == 1 { out.handId = try r.readVarintField(wire: wire); return true }
            return false
        }
        return out
    }

    private static func decodeAckSeq(_ r: Reader) throws -> AckSeq {
        var out = AckSeq()
        try r.forEachField { field, wire in
            if field == 1 { out.lastReceivedServerSeq = try r.readVarintField(wire: wire); return true }
            return false
        }
        return out
    }

    private static func decodePing(_ r: Reader) throws -> Ping {
        var out = Ping()
        try r.forEachField { field, wire in
            if field == 1 { out.clientTsMs = try r.readVarintField(wire: wire); return true }
            return false
        }
        return out
    }

    private static func decodeFloorCommand(_ r: Reader) throws -> FloorCommand? {
        var cmd: FloorCommand?
        try r.forEachField { field, wire in
            switch field {
            case 1:
                let sub = try r.readSubReaderField(wire: wire)
                var m = ApproveBuyIn()
                try sub.forEachField { f, fw in
                    switch f {
                    case 1: m.requestId = try sub.readStringField(wire: fw); return true
                    case 2: m.userId = try sub.readInt64Field(wire: fw); return true
                    case 3: m.amount = try sub.readInt64Field(wire: fw); return true
                    case 4: m.approved = try sub.readBoolField(wire: fw); return true
                    default: return false
                    }
                }
                cmd = .approveBuyIn(m)
                return true
            case 2:
                let sub = try r.readSubReaderField(wire: wire)
                var m = PauseTable()
                try sub.forEachField { f, fw in
                    switch f {
                    case 1: m.paused = try sub.readBoolField(wire: fw); return true
                    case 2: m.reason = try sub.readStringField(wire: fw); return true
                    default: return false
                    }
                }
                cmd = .pause(m)
                return true
            case 3:
                let sub = try r.readSubReaderField(wire: wire)
                var m = QueueBombPot()
                try sub.forEachField { f, fw in
                    switch f {
                    case 1: m.ante = try sub.readInt64Field(wire: fw); return true
                    case 2: m.doubleBoard = try sub.readBoolField(wire: fw); return true
                    default: return false
                    }
                }
                cmd = .bombPot(m)
                return true
            case 4:
                let sub = try r.readSubReaderField(wire: wire)
                var m = KickPlayer()
                try sub.forEachField { f, fw in
                    switch f {
                    case 1: m.userId = try sub.readInt64Field(wire: fw); return true
                    case 2: m.seat = try sub.readIntField(wire: fw); return true
                    case 3: m.banFromClub = try sub.readBoolField(wire: fw); return true
                    case 4: m.reason = try sub.readStringField(wire: fw); return true
                    default: return false
                    }
                }
                cmd = .kick(m)
                return true
            case 5:
                let sub = try r.readSubReaderField(wire: wire)
                var m = ForceSitOut()
                try sub.forEachField { f, fw in
                    switch f {
                    case 1: m.userId = try sub.readInt64Field(wire: fw); return true
                    case 2: m.seat = try sub.readIntField(wire: fw); return true
                    default: return false
                    }
                }
                cmd = .forceSitOut(m)
                return true
            case 6:
                let sub = try r.readSubReaderField(wire: wire)
                var m = AdjustStackCmd()
                try sub.forEachField { f, fw in
                    switch f {
                    case 1: m.seat = try sub.readIntField(wire: fw); return true
                    case 2: m.delta = try sub.readSInt64Field(wire: fw); return true
                    case 3: m.reason = try sub.readStringField(wire: fw); return true
                    default: return false
                    }
                }
                cmd = .adjustStack(m)
                return true
            default:
                return false
            }
        }
        return cmd
    }

    private static func decodeChatCommand(_ r: Reader) throws -> ChatCommand {
        var out = ChatCommand()
        try r.forEachField { field, wire in
            switch field {
            case 1: out.content = .text(try r.readStringField(wire: wire)); return true
            case 2: out.content = .presetReaction(try r.readIntField(wire: wire)); return true
            case 3: out.targetSeat = try r.readIntField(wire: wire); return true
            default: return false
            }
        }
        return out
    }

    private static func decodeActivateTimebankCmd(_ r: Reader) throws -> ActivateTimebankCmd {
        var out = ActivateTimebankCmd()
        try r.forEachField { field, wire in
            switch field {
            case 1: out.handId = try r.readVarintField(wire: wire); return true
            case 2: out.turnToken = try r.readVarintField(wire: wire); return true
            default: return false
            }
        }
        return out
    }

    private static func decodeSetPreActionCmd(_ r: Reader) throws -> SetPreActionCmd {
        var out = SetPreActionCmd()
        try r.forEachField { field, wire in
            switch field {
            case 1: out.handId = try r.readVarintField(wire: wire); return true
            case 2: out.kind = PreActionKind.fromWire(try r.readU32Field(wire: wire)); return true
            case 3: out.expectedBet = try r.readInt64Field(wire: wire); return true
            default: return false
            }
        }
        return out
    }

    // MARK: - Server Submessage Decoders

    private static func decodeTableSnapshot(_ r: Reader) throws -> TableSnapshot {
        var snap = TableSnapshot()
        try r.forEachField { field, wire in
            switch field {
            case 1: snap.tableId = try r.readStringField(wire: wire); return true
            case 2: snap.tableName = try r.readStringField(wire: wire); return true
            case 3: snap.variant = GameVariant.fromWire(try r.readU32Field(wire: wire)); return true
            case 4: snap.maxSeats = try r.readIntField(wire: wire); return true
            case 5: snap.smallBlind = try r.readInt64Field(wire: wire); return true
            case 6: snap.bigBlind = try r.readInt64Field(wire: wire); return true
            case 7: snap.ante = try r.readInt64Field(wire: wire); return true
            case 8: snap.handId = try r.readVarintField(wire: wire); return true
            case 9: snap.street = Street.fromWire(try r.readU32Field(wire: wire)); return true
            case 10: snap.dealerSeat = try r.readIntField(wire: wire); return true
            case 11: snap.actingSeat = try r.readIntField(wire: wire); return true
            case 12: snap.turnToken = try r.readVarintField(wire: wire); return true
            case 13: snap.turnRemainingMs = try r.readIntField(wire: wire); return true
            case 14: snap.isDisconnectGrace = try r.readBoolField(wire: wire); return true
            case 15: snap.isPaused = try r.readBoolField(wire: wire); return true
            case 16: snap.isDoubleBoard = try r.readBoolField(wire: wire); return true
            case 17: snap.boardA = PokerCard.fromBytes(try r.readBytesField(wire: wire)); return true
            case 18: snap.boardB = PokerCard.fromBytes(try r.readBytesField(wire: wire)); return true
            case 19: snap.pots.append(try decodePotView(r.readSubReaderField(wire: wire))); return true
            case 20: snap.seats.append(try decodeSeatView(r.readSubReaderField(wire: wire))); return true
            case 21: snap.currentBet = try r.readInt64Field(wire: wire); return true
            case 22: snap.minRaiseTo = try r.readInt64Field(wire: wire); return true
            case 23: try r.readRepeatedInt64(wire: wire, into: &snap.waitlistUserIds); return true
            case 24: snap.ritOffered = try r.readBoolField(wire: wire); return true
            case 25: snap.ritRemainingMs = try r.readIntField(wire: wire); return true
            case 26: snap.rabbitHuntAvailable = try r.readBoolField(wire: wire); return true
            case 27: snap.allowUtgStraddle = try r.readBoolField(wire: wire); return true
            case 28: snap.allowMississippiStraddle = try r.readBoolField(wire: wire); return true
            case 29: snap.viewerStraddleOptIn = try r.readBoolField(wire: wire); return true
            case 30: snap.isAllInRunout = try r.readBoolField(wire: wire); return true
            case 31: snap.postHandRemainingMs = try r.readIntField(wire: wire); return true
            case 32: snap.isTimebankActive = try r.readBoolField(wire: wire); return true
            case 33: snap.isRoe = try r.readBoolField(wire: wire); return true
            case 34: snap.requireBuyinApproval = try r.readBoolField(wire: wire); return true
            case 35: snap.pendingBuyinRequestCount = try r.readIntField(wire: wire); return true
            case 36: snap.timebankChipMs = try r.readIntField(wire: wire); return true
            case 37: snap.viewerPreAction = PreActionKind.fromWire(try r.readU32Field(wire: wire)); return true
            case 38: snap.viewerPreActionAmount = try r.readInt64Field(wire: wire); return true
            case 39: snap.fairnessHash = try r.readStringField(wire: wire); return true
            case 40: snap.viewerRatholeMinBuyin = try r.readInt64Field(wire: wire); return true
            case 41: snap.viewerRatholeExpiresAtMs = try r.readInt64Field(wire: wire); return true
            case 42: snap.tableCreatedAtMs = try r.readInt64Field(wire: wire); return true
            case 43: snap.ritChoices.append(try decodeRitSeatChoice(r.readSubReaderField(wire: wire))); return true
            case 44: snap.ritDecision = RitDecisionKind.fromWire(try r.readU32Field(wire: wire)); return true
            default: return false
            }
        }
        return snap
    }

    private static func decodePotView(_ r: Reader) throws -> PotView {
        var pot = PotView()
        try r.forEachField { field, wire in
            switch field {
            case 1: pot.amount = try r.readInt64Field(wire: wire); return true
            case 2: try r.readRepeatedU32(wire: wire, into: &pot.eligibleSeats); return true
            default: return false
            }
        }
        return pot
    }

    private static func decodeSeatView(_ r: Reader) throws -> SeatView {
        var seat = SeatView()
        try r.forEachField { field, wire in
            switch field {
            case 1: seat.seat = try r.readIntField(wire: wire); return true
            case 2: seat.userId = try r.readInt64Field(wire: wire); return true
            case 3:
                let rawName = try r.readStringField(wire: wire)
                seat.displayName = rawName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : formatPlayerDisplayName(rawName)
                return true
            case 4: seat.stack = try r.readInt64Field(wire: wire); return true
            case 5: seat.streetBet = try r.readInt64Field(wire: wire); return true
            case 6: seat.status = SeatStatus.fromWire(try r.readU32Field(wire: wire)); return true
            case 7: seat.holeCards = PokerCard.fromBytes(try r.readBytesField(wire: wire)); return true
            case 8: seat.holeCardCount = try r.readIntField(wire: wire); return true
            case 9: seat.signal = SignalQuality.fromWire(try r.readU32Field(wire: wire)); return true
            case 10: seat.timebankRemainingMs = try r.readIntField(wire: wire); return true
            case 11: seat.isStraddling = try r.readBoolField(wire: wire); return true
            case 12: seat.avatarId = try r.readStringField(wire: wire); return true
            case 13: seat.equityBps = try r.readIntField(wire: wire); return true
            case 14: seat.timebankChips = try r.readIntField(wire: wire); return true
            default: return false
            }
        }
        return seat
    }

    private static func decodeTableDelta(_ r: Reader) throws -> TableDelta {
        var delta = TableDelta()
        try r.forEachField { field, wire in
            switch field {
            case 1: delta.handId = try r.readVarintField(wire: wire); return true
            case 2: delta.kind = .action(try decodeActionApplied(r.readSubReaderField(wire: wire))); return true
            case 3: delta.kind = .deal(try decodeDealEvent(r.readSubReaderField(wire: wire))); return true
            case 4: delta.kind = .ritOffer(try decodeRitOffer(r.readSubReaderField(wire: wire))); return true
            case 5: delta.kind = .award(try decodeDoubleBoardAward(r.readSubReaderField(wire: wire))); return true
            case 6: delta.kind = .rabbitHunt(try decodeRabbitHunt(r.readSubReaderField(wire: wire))); return true
            case 7: delta.kind = .chat(try decodeChatEvent(r.readSubReaderField(wire: wire))); return true
            default: return false
            }
        }
        return delta
    }

    private static func decodeActionApplied(_ r: Reader) throws -> ActionApplied {
        var ev = ActionApplied()
        try r.forEachField { field, wire in
            switch field {
            case 1: ev.seat = try r.readIntField(wire: wire); return true
            case 2: ev.actionKind = ActionKind.fromWire(try r.readU32Field(wire: wire)); return true
            case 3: ev.amount = try r.readInt64Field(wire: wire); return true
            case 4: ev.newStack = try r.readInt64Field(wire: wire); return true
            case 5: ev.potTotal = try r.readInt64Field(wire: wire); return true
            case 6: ev.nextActorSeat = try r.readIntField(wire: wire); return true
            case 7: ev.turnRemainingMs = try r.readIntField(wire: wire); return true
            case 8: ev.isAutoAction = try r.readBoolField(wire: wire); return true
            default: return false
            }
        }
        return ev
    }

    private static func decodeDealEvent(_ r: Reader) throws -> DealEvent {
        var ev = DealEvent(street: .waiting)
        try r.forEachField { field, wire in
            switch field {
            case 1: ev.street = Street.fromWire(try r.readU32Field(wire: wire)); return true
            case 2: ev.boardACards = PokerCard.fromBytes(try r.readBytesField(wire: wire)); return true
            case 3: ev.boardBCards = PokerCard.fromBytes(try r.readBytesField(wire: wire)); return true
            case 4: ev.viewerHoleCards = PokerCard.fromBytes(try r.readBytesField(wire: wire)); return true
            case 5: ev.dealerSeat = try r.readIntField(wire: wire); return true
            case 6: ev.nextActorSeat = try r.readIntField(wire: wire); return true
            case 7: ev.turnRemainingMs = try r.readIntField(wire: wire); return true
            case 8: ev.turnToken = try r.readVarintField(wire: wire); return true
            case 9: ev.isBombPot = try r.readBoolField(wire: wire); return true
            case 10: ev.isDoubleBoard = try r.readBoolField(wire: wire); return true
            case 11: ev.potTotal = try r.readInt64Field(wire: wire); return true
            case 12: ev.fairnessHash = try r.readStringField(wire: wire); return true
            default: return false
            }
        }
        return ev
    }

    private static func decodeRitSeatChoice(_ r: Reader) throws -> RitSeatChoice {
        var entry = RitSeatChoice()
        try r.forEachField { field, wire in
            switch field {
            case 1: entry.seat = try r.readIntField(wire: wire); return true
            case 2: entry.choice = RitChoiceKind.fromWire(try r.readU32Field(wire: wire)); return true
            default: return false
            }
        }
        return entry
    }

    private static func decodeRitOffer(_ r: Reader) throws -> RitOfferEvent {
        var ev = RitOfferEvent()
        try r.forEachField { field, wire in
            switch field {
            case 1: ev.timeoutMs = try r.readIntField(wire: wire); return true
            case 2: try r.readRepeatedU32(wire: wire, into: &ev.eligibleSeats); return true
            case 3: ev.isResolved = try r.readBoolField(wire: wire); return true
            case 4: ev.accepted = try r.readBoolField(wire: wire); return true
            case 5: ev.choices.append(try decodeRitSeatChoice(r.readSubReaderField(wire: wire))); return true
            default: return false
            }
        }
        return ev
    }

    private static func decodeDoubleBoardAward(_ r: Reader) throws -> DoubleBoardAwardEvent {
        var ev = DoubleBoardAwardEvent()
        try r.forEachField { field, wire in
            switch field {
            case 1: ev.awards.append(try decodeBoardPotAward(r.readSubReaderField(wire: wire))); return true
            case 2: ev.revealedHands.append(try decodeRevealedHand(r.readSubReaderField(wire: wire))); return true
            case 3: ev.postHandTimeoutMs = try r.readIntField(wire: wire); return true
            default: return false
            }
        }
        return ev
    }

    private static func decodeBoardPotAward(_ r: Reader) throws -> BoardPotAward {
        var award = BoardPotAward()
        try r.forEachField { field, wire in
            switch field {
            case 1: award.boardIndex = try r.readIntField(wire: wire); return true
            case 2: award.potIndex = try r.readIntField(wire: wire); return true
            case 3: try r.readRepeatedU32(wire: wire, into: &award.winnerSeats); return true
            case 4: award.amountEach = try r.readInt64Field(wire: wire); return true
            case 5: award.oddChipSeat = try r.readIntField(wire: wire); return true
            case 6: award.handDescription = try r.readStringField(wire: wire); return true
            case 7: award.winningCards = PokerCard.fromBytes(try r.readBytesField(wire: wire)); return true
            default: return false
            }
        }
        return award
    }

    private static func decodeRevealedHand(_ r: Reader) throws -> RevealedHand {
        var hand = RevealedHand()
        try r.forEachField { field, wire in
            switch field {
            case 1: hand.seat = try r.readIntField(wire: wire); return true
            case 2: hand.cards = PokerCard.fromBytes(try r.readBytesField(wire: wire)); return true
            default: return false
            }
        }
        return hand
    }

    private static func decodeRabbitHunt(_ r: Reader) throws -> RabbitHuntEvent {
        var ev = RabbitHuntEvent()
        try r.forEachField { field, wire in
            switch field {
            case 1: ev.fromStreet = Street.fromWire(try r.readU32Field(wire: wire)); return true
            case 2: ev.cards = PokerCard.fromBytes(try r.readBytesField(wire: wire)); return true
            case 3: ev.notDealt = try r.readBoolField(wire: wire); return true
            case 4: ev.requestedBySeat = try r.readIntField(wire: wire); return true
            default: return false
            }
        }
        return ev
    }

    private static func decodeChatEvent(_ r: Reader) throws -> ChatEvent {
        var ev = ChatEvent()
        try r.forEachField { field, wire in
            switch field {
            case 1: ev.senderSeat = try r.readIntField(wire: wire); return true
            case 2: ev.senderUserId = try r.readInt64Field(wire: wire); return true
            case 3: ev.senderName = try r.readStringField(wire: wire); return true
            case 4: ev.content = .text(try r.readStringField(wire: wire)); return true
            case 5: ev.content = .presetReaction(try r.readIntField(wire: wire)); return true
            default: return false
            }
        }
        return ev
    }

    private static func decodeActionAck(_ r: Reader) throws -> ActionAck {
        var ack = ActionAck()
        try r.forEachField { field, wire in
            switch field {
            case 1: ack.clientMsgId = try r.readVarintField(wire: wire); return true
            case 2: ack.handId = try r.readVarintField(wire: wire); return true
            case 3: ack.turnToken = try r.readVarintField(wire: wire); return true
            case 4: ack.accepted = try r.readBoolField(wire: wire); return true
            case 5: ack.duplicate = try r.readBoolField(wire: wire); return true
            case 6: ack.reason = ActionRejectReason.fromWire(try r.readU32Field(wire: wire)); return true
            default: return false
            }
        }
        return ack
    }

    private static func decodePong(_ r: Reader) throws -> Pong {
        var pong = Pong()
        try r.forEachField { field, wire in
            switch field {
            case 1: pong.clientTsMs = try r.readVarintField(wire: wire); return true
            case 2: pong.serverTsMs = try r.readVarintField(wire: wire); return true
            default: return false
            }
        }
        return pong
    }

    private static func decodeSignalMap(_ r: Reader) throws -> SignalMapUpdate {
        var entries: [SeatSignal] = []
        try r.forEachField { field, wire in
            if field == 1 {
                let sub = try r.readSubReaderField(wire: wire)
                var s = SeatSignal()
                try sub.forEachField { f, fw in
                    switch f {
                    case 1: s.seat = try sub.readIntField(wire: fw); return true
                    case 2: s.quality = SignalQuality.fromWire(try sub.readU32Field(wire: fw)); return true
                    case 3: s.rttMs = try sub.readIntField(wire: fw); return true
                    default: return false
                    }
                }
                entries.append(s)
                return true
            }
            return false
        }
        return SignalMapUpdate(entries: entries)
    }

    private static func decodeSessionNotice(_ r: Reader) throws -> SessionNotice {
        var notice: SessionNotice = .moderation(message: "")
        try r.forEachField { field, wire in
            switch field {
            case 1:
                let sub = try r.readSubReaderField(wire: wire)
                var mins = 0
                var bal: Int64 = 0
                try sub.forEachField { f, fw in
                    switch f {
                    case 1: mins = try sub.readIntField(wire: fw); return true
                    case 2: bal = try sub.readInt64Field(wire: fw); return true
                    default: return false
                    }
                }
                notice = .lowCredits(remainingMinutes: mins, balanceCentiCredits: bal)
                return true
            case 2:
                let sub = try r.readSubReaderField(wire: wire)
                var msg = ""
                try sub.forEachField { f, fw in
                    if f == 1 { msg = try sub.readStringField(wire: fw); return true }
                    return false
                }
                notice = .takenOverByNewDevice(message: msg)
                return true
            case 3:
                let sub = try r.readSubReaderField(wire: wire)
                var seq: UInt64 = 0
                try sub.forEachField { f, fw in
                    if f == 1 { seq = try sub.readVarintField(wire: fw); return true }
                    return false
                }
                notice = .needsSnapshotResync(expectedSeq: seq)
                return true
            case 4:
                let sub = try r.readSubReaderField(wire: wire)
                var reason = ""
                var zero = false
                try sub.forEachField { f, fw in
                    switch f {
                    case 1: reason = try sub.readStringField(wire: fw); return true
                    case 2: zero = try sub.readBoolField(wire: fw); return true
                    default: return false
                    }
                }
                notice = .tablePaused(reason: reason, zeroBalance: zero)
                return true
            case 5:
                let sub = try r.readSubReaderField(wire: wire)
                var msg = ""
                try sub.forEachField { f, fw in
                    if f == 1 { msg = try sub.readStringField(wire: fw); return true }
                    return false
                }
                notice = .moderation(message: msg)
                return true
            default:
                return false
            }
        }
        return notice
    }

    private static func decodeSeedCeremonyEvent(_ r: Reader) throws -> SeedCeremonyEvent {
        var out = SeedCeremonyEvent()
        try r.forEachField { field, wire in
            switch field {
            case 1:
                out.handId = try r.readVarintField(wire: wire)
                return true
            case 2:
                out.phase = SeedCeremonyPhase.fromWire(try r.readU32Field(wire: wire))
                return true
            case 3:
                out.serverCommit = try r.readBytesField(wire: wire)
                return true
            case 4:
                let sub = try r.readSubReaderField(wire: wire)
                var seat = 0
                var commit = Data()
                try sub.forEachField { f, fw in
                    switch f {
                    case 1: seat = try sub.readIntField(wire: fw); return true
                    case 2: commit = try sub.readBytesField(wire: fw); return true
                    default: return false
                    }
                }
                out.clientCommits.append(SeatSeedCommit(seat: seat, clientCommit: commit))
                return true
            default:
                return false
            }
        }
        return out
    }

    private static func decodeSeedCommitCmd(_ r: Reader) throws -> SeedCommitCmd {
        var out = SeedCommitCmd()
        try r.forEachField { field, wire in
            switch field {
            case 1: out.handId = try r.readVarintField(wire: wire); return true
            case 2: out.clientCommit = try r.readBytesField(wire: wire); return true
            default: return false
            }
        }
        return out
    }

    private static func decodeSeedRevealCmd(_ r: Reader) throws -> SeedRevealCmd {
        var out = SeedRevealCmd()
        try r.forEachField { field, wire in
            switch field {
            case 1: out.handId = try r.readVarintField(wire: wire); return true
            case 2: out.clientSecret = try r.readBytesField(wire: wire); return true
            default: return false
            }
        }
        return out
    }
}
