import Foundation

public enum MiniJsonError: Error, Equatable, Sendable {
    case invalidUtf8
    case unexpectedEnd
    case unexpectedCharacter(Character, Int)
    case trailingContent(Int)
    case expectedObject
    case expectedArray
    case invalidEscape(String)
    case invalidNumber(String)
    case missingField(String)
}

public enum MiniJsonValue: Sendable, Equatable, Hashable {
    case null
    case bool(Bool)
    case int(Int64)
    case double(Double)
    case string(String)
    case array([MiniJsonValue])
    case object([String: MiniJsonValue])

    public var stringValue: String? {
        if case let .string(s) = self { return s }
        return nil
    }

    public var nonEmptyString: String? {
        guard case let .string(s) = self, !s.isEmpty else { return nil }
        return s
    }

    public var int64Value: Int64? {
        switch self {
        case let .int(i): return i
        case let .double(d): return Int64(exactly: d)
        default: return nil
        }
    }

    public var intValue: Int? {
        guard let v = int64Value else { return nil }
        return Int(exactly: v)
    }

    public var doubleValue: Double? {
        switch self {
        case let .double(d): return d
        case let .int(i): return Double(i)
        default: return nil
        }
    }

    public var boolValue: Bool? {
        if case let .bool(b) = self { return b }
        return nil
    }

    public var arrayValue: [MiniJsonValue]? {
        if case let .array(a) = self { return a }
        return nil
    }

    public var objectValue: [String: MiniJsonValue]? {
        if case let .object(o) = self { return o }
        return nil
    }

    public subscript(key: String) -> MiniJsonValue? {
        if case let .object(o) = self { return o[key] }
        return nil
    }
}

/// Pure-Swift RFC-8259 JSON parser & serializer preserving 64-bit `Int64` precision,
/// exact unicode/control-character escapes, and deterministic `null` handling.
public enum MiniJson {
    public static func parseValue(_ text: String) throws -> MiniJsonValue {
        var parser = Parser(text)
        return try parser.parseRoot()
    }

    public static func parseObject(_ text: String) throws -> [String: MiniJsonValue] {
        let root = try parseValue(text)
        guard case let .object(obj) = root else {
            throw MiniJsonError.expectedObject
        }
        return obj
    }

    public static func parseArray(_ text: String) throws -> [MiniJsonValue] {
        let root = try parseValue(text)
        guard case let .array(arr) = root else {
            throw MiniJsonError.expectedArray
        }
        return arr
    }

    public static func stringify(_ value: MiniJsonValue) -> String {
        var out = ""
        writeValue(value, into: &out)
        return out
    }

    public static func stringifyObject(_ pairs: [(String, MiniJsonValue)]) -> String {
        var out = "{"
        for (idx, (k, v)) in pairs.enumerated() {
            if idx > 0 { out.append(",") }
            writeString(k, into: &out)
            out.append(":")
            writeValue(v, into: &out)
        }
        out.append("}")
        return out
    }

    private static func writeValue(_ value: MiniJsonValue, into out: inout String) {
        switch value {
        case .null:
            out.append("null")
        case let .bool(b):
            out.append(b ? "true" : "false")
        case let .int(i):
            out.append(String(i))
        case let .double(d):
            out.append(String(d))
        case let .string(s):
            writeString(s, into: &out)
        case let .array(arr):
            out.append("[")
            for (idx, item) in arr.enumerated() {
                if idx > 0 { out.append(",") }
                writeValue(item, into: &out)
            }
            out.append("]")
        case let .object(obj):
            out.append("{")
            var first = true
            for k in obj.keys.sorted() {
                guard let v = obj[k] else { continue }
                if !first { out.append(",") }
                first = false
                writeString(k, into: &out)
                out.append(":")
                writeValue(v, into: &out)
            }
            out.append("}")
        }
    }

    private static func writeString(_ s: String, into out: inout String) {
        out.append("\"")
        for scalar in s.unicodeScalars {
            switch scalar.value {
            case 0x22: out.append("\\\"")
            case 0x5C: out.append("\\\\")
            case 0x08: out.append("\\b")
            case 0x0C: out.append("\\f")
            case 0x0A: out.append("\\n")
            case 0x0D: out.append("\\r")
            case 0x09: out.append("\\t")
            case 0x00..<0x20:
                let hex = String(scalar.value, radix: 16, uppercase: false)
                let padded = String(repeating: "0", count: max(0, 4 - hex.count)) + hex
                out.append("\\u\(padded)")
            default:
                out.unicodeScalars.append(scalar)
            }
        }
        out.append("\"")
    }

    private struct Parser {
        private let scalars: [UnicodeScalar]
        private var pos: Int = 0

        init(_ text: String) {
            self.scalars = Array(text.unicodeScalars)
        }

        mutating func parseRoot() throws -> MiniJsonValue {
            skipWhitespace()
            let v = try readValue()
            skipWhitespace()
            if pos != scalars.count {
                throw MiniJsonError.trailingContent(pos)
            }
            return v
        }

        private mutating func readValue() throws -> MiniJsonValue {
            skipWhitespace()
            guard pos < scalars.count else { throw MiniJsonError.unexpectedEnd }
            let ch = scalars[pos]
            switch ch {
            case "{": return .object(try readObject())
            case "[": return .array(try readArray())
            case "\"": return .string(try readString())
            case "t", "f": return .bool(try readBool())
            case "n": return try readNull()
            case "-", "0"..."9": return try readNumber()
            default:
                throw MiniJsonError.unexpectedCharacter(Character(ch), pos)
            }
        }

        private mutating func readObject() throws -> [String: MiniJsonValue] {
            pos += 1 // '{'
            var dict: [String: MiniJsonValue] = [:]
            skipWhitespace()
            if pos < scalars.count && scalars[pos] == "}" {
                pos += 1
                return dict
            }
            while true {
                skipWhitespace()
                guard pos < scalars.count, scalars[pos] == "\"" else {
                    if pos >= scalars.count { throw MiniJsonError.unexpectedEnd }
                    throw MiniJsonError.unexpectedCharacter(Character(scalars[pos]), pos)
                }
                let key = try readString()
                skipWhitespace()
                guard pos < scalars.count, scalars[pos] == ":" else {
                    if pos >= scalars.count { throw MiniJsonError.unexpectedEnd }
                    throw MiniJsonError.unexpectedCharacter(Character(scalars[pos]), pos)
                }
                pos += 1
                dict[key] = try readValue()
                skipWhitespace()
                guard pos < scalars.count else { throw MiniJsonError.unexpectedEnd }
                switch scalars[pos] {
                case ",":
                    pos += 1
                case "}":
                    pos += 1
                    return dict
                default:
                    throw MiniJsonError.unexpectedCharacter(Character(scalars[pos]), pos)
                }
            }
        }

        private mutating func readArray() throws -> [MiniJsonValue] {
            pos += 1 // '['
            var arr: [MiniJsonValue] = []
            skipWhitespace()
            if pos < scalars.count && scalars[pos] == "]" {
                pos += 1
                return arr
            }
            while true {
                arr.append(try readValue())
                skipWhitespace()
                guard pos < scalars.count else { throw MiniJsonError.unexpectedEnd }
                switch scalars[pos] {
                case ",":
                    pos += 1
                case "]":
                    pos += 1
                    return arr
                default:
                    throw MiniJsonError.unexpectedCharacter(Character(scalars[pos]), pos)
                }
            }
        }

        private mutating func readString() throws -> String {
            pos += 1 // '"'
            var result = String.UnicodeScalarView()
            while pos < scalars.count {
                let ch = scalars[pos]
                pos += 1
                if ch == "\"" {
                    return String(result)
                } else if ch == "\\" {
                    guard pos < scalars.count else { throw MiniJsonError.unexpectedEnd }
                    let esc = scalars[pos]
                    pos += 1
                    switch esc {
                    case "\"": result.append("\"")
                    case "\\": result.append("\\")
                    case "/": result.append("/")
                    case "b": result.append(UnicodeScalar(0x08))
                    case "f": result.append(UnicodeScalar(0x0C))
                    case "n": result.append("\n")
                    case "r": result.append("\r")
                    case "t": result.append("\t")
                    case "u":
                        let codeUnit = try readHex4()
                        if (0xD800...0xDBFF).contains(codeUnit) {
                            guard pos + 2 <= scalars.count,
                                  scalars[pos] == "\\",
                                  scalars[pos + 1] == "u"
                            else {
                                throw MiniJsonError.invalidEscape("lone high surrogate")
                            }
                            pos += 2
                            let low = try readHex4()
                            guard (0xDC00...0xDFFF).contains(low) else {
                                throw MiniJsonError.invalidEscape("invalid low surrogate")
                            }
                            let combined = 0x10000 + ((UInt32(codeUnit) - 0xD800) << 10) + (UInt32(low) - 0xDC00)
                            guard let scalar = UnicodeScalar(combined) else {
                                throw MiniJsonError.invalidEscape("surrogate")
                            }
                            result.append(scalar)
                        } else if let scalar = UnicodeScalar(codeUnit) {
                            result.append(scalar)
                        } else {
                            throw MiniJsonError.invalidEscape(String(codeUnit, radix: 16))
                        }
                    default:
                        throw MiniJsonError.invalidEscape(String(esc))
                    }
                } else {
                    result.append(ch)
                }
            }
            throw MiniJsonError.unexpectedEnd
        }

        private mutating func readHex4() throws -> UInt16 {
            guard pos + 4 <= scalars.count else { throw MiniJsonError.unexpectedEnd }
            var hex = ""
            for i in 0..<4 {
                hex.unicodeScalars.append(scalars[pos + i])
            }
            pos += 4
            guard let val = UInt16(hex, radix: 16) else {
                throw MiniJsonError.invalidEscape(hex)
            }
            return val
        }

        private mutating func readBool() throws -> Bool {
            if matches("true") {
                pos += 4
                return true
            }
            if matches("false") {
                pos += 5
                return false
            }
            throw MiniJsonError.unexpectedCharacter(Character(scalars[pos]), pos)
        }

        private mutating func readNull() throws -> MiniJsonValue {
            if matches("null") {
                pos += 4
                return .null
            }
            throw MiniJsonError.unexpectedCharacter(Character(scalars[pos]), pos)
        }

        private mutating func readNumber() throws -> MiniJsonValue {
            let start = pos
            if scalars[pos] == "-" { pos += 1 }
            let intDigitsStart = pos
            while pos < scalars.count, ("0"..."9").contains(scalars[pos]) {
                pos += 1
            }
            guard pos > intDigitsStart else {
                let token = String(String.UnicodeScalarView(scalars[start..<pos]))
                throw MiniJsonError.invalidNumber(token)
            }
            var isFloat = false
            if pos < scalars.count, scalars[pos] == "." {
                isFloat = true
                pos += 1
                let fracStart = pos
                while pos < scalars.count, ("0"..."9").contains(scalars[pos]) {
                    pos += 1
                }
                guard pos > fracStart else {
                    let token = String(String.UnicodeScalarView(scalars[start..<pos]))
                    throw MiniJsonError.invalidNumber(token)
                }
            }
            if pos < scalars.count, (scalars[pos] == "e" || scalars[pos] == "E") {
                isFloat = true
                pos += 1
                if pos < scalars.count, (scalars[pos] == "+" || scalars[pos] == "-") {
                    pos += 1
                }
                let expStart = pos
                while pos < scalars.count, ("0"..."9").contains(scalars[pos]) {
                    pos += 1
                }
                guard pos > expStart else {
                    let token = String(String.UnicodeScalarView(scalars[start..<pos]))
                    throw MiniJsonError.invalidNumber(token)
                }
            }
            let token = String(String.UnicodeScalarView(scalars[start..<pos]))
            if isFloat {
                guard let d = Double(token) else { throw MiniJsonError.invalidNumber(token) }
                return .double(d)
            } else {
                if let i = Int64(token) {
                    return .int(i)
                }
                if let d = Double(token) {
                    return .double(d)
                }
                throw MiniJsonError.invalidNumber(token)
            }
        }

        private func matches(_ literal: String) -> Bool {
            let target = Array(literal.unicodeScalars)
            guard pos + target.count <= scalars.count else { return false }
            for i in 0..<target.count {
                if scalars[pos + i] != target[i] { return false }
            }
            return true
        }

        private mutating func skipWhitespace() {
            while pos < scalars.count {
                switch scalars[pos] {
                case " ", "\t", "\n", "\r":
                    pos += 1
                default:
                    return
                }
            }
        }
    }
}

public extension Dictionary where Key == String, Value == MiniJsonValue {
    func optString(_ key: String) -> String? {
        guard let v = self[key] else { return nil }
        switch v {
        case .null: return nil
        case let .string(s): return s.isEmpty ? nil : s
        case let .int(i): return String(i)
        case let .double(d): return String(d)
        case let .bool(b): return String(b)
        default: return nil
        }
    }

    func reqString(_ key: String) throws -> String {
        guard case let .string(s) = self[key] else {
            throw MiniJsonError.missingField(key)
        }
        return s
    }

    func optInt64(_ key: String) -> Int64? {
        self[key]?.int64Value
    }

    func reqInt64(_ key: String) throws -> Int64 {
        guard let v = self[key]?.int64Value else {
            throw MiniJsonError.missingField(key)
        }
        return v
    }

    func optInt(_ key: String) -> Int? {
        self[key]?.intValue
    }

    func optBool(_ key: String, default defaultValue: Bool = false) -> Bool {
        self[key]?.boolValue ?? defaultValue
    }

    func optObjList(_ key: String) -> [[String: MiniJsonValue]] {
        guard case let .array(arr) = self[key] else { return [] }
        return arr.compactMap { $0.objectValue }
    }

    func optIntList(_ key: String) -> [Int] {
        guard case let .array(arr) = self[key] else { return [] }
        return arr.compactMap { $0.intValue }
    }

    func optNullableIntList(_ key: String) -> [Int?] {
        guard case let .array(arr) = self[key] else { return [] }
        return arr.map { $0.intValue }
    }

    func optNullableIntListOrNull(_ key: String) -> [Int]? {
        guard case let .array(arr) = self[key] else { return nil }
        return arr.compactMap { $0.intValue }
    }

    func optStringList(_ key: String) -> [String] {
        guard case let .array(arr) = self[key] else { return [] }
        return arr.compactMap { item in
            switch item {
            case let .string(s): return s
            case let .int(i): return String(i)
            case let .double(d): return String(d)
            case let .bool(b): return String(b)
            default: return nil
            }
        }
    }
}
