import Foundation

/// A JSON value that keeps object key order, so files MacWin writes match the
/// Python release byte for byte (`json.dumps(indent=2)`).
public indirect enum JSONValue: Equatable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([JSONValue])
    case object([(String, JSONValue)])

    public static func == (lhs: JSONValue, rhs: JSONValue) -> Bool {
        switch (lhs, rhs) {
        case (.null, .null): return true
        case let (.bool(a), .bool(b)): return a == b
        case let (.int(a), .int(b)): return a == b
        case let (.double(a), .double(b)): return a == b
        case let (.string(a), .string(b)): return a == b
        case let (.array(a), .array(b)): return a == b
        case let (.object(a), .object(b)):
            return a.count == b.count && zip(a, b).allSatisfy { $0.0 == $1.0 && $0.1 == $1.1 }
        default: return false
        }
    }

    /// Parse JSON keeping object key order, like Python's `json.loads`.
    public static func parse(_ data: Data) throws -> JSONValue {
        var parser = JSONParser(bytes: Array(data))
        let value = try parser.value()
        parser.skipSpace()
        guard parser.index == parser.bytes.count else { throw parser.error("trailing data") }
        return value
    }

    public subscript(key: String) -> JSONValue? {
        guard case let .object(pairs) = self else { return nil }
        return pairs.first { $0.0 == key }?.1
    }

    public var string: String? { if case let .string(s) = self { return s } else { return nil } }
    public var int: Int? { if case let .int(i) = self { return i } else { return nil } }
    public var array: [JSONValue]? { if case let .array(a) = self { return a } else { return nil } }
    public var objectPairs: [(String, JSONValue)]? { if case let .object(o) = self { return o } else { return nil } }

    /// Python truthiness for `bool(value)`.
    public var truthy: Bool {
        switch self {
        case .null: return false
        case let .bool(b): return b
        case let .int(i): return i != 0
        case let .double(d): return d != 0
        case let .string(s): return !s.isEmpty
        case let .array(a): return !a.isEmpty
        case let .object(o): return !o.isEmpty
        }
    }

    /// Same text as Python's `json.dumps(value, indent=2, sort_keys=sortKeys)`.
    public func dumps(sortKeys: Bool = true, indent: String = "") -> String {
        let inner = indent + "  "
        switch self {
        case .null: return "null"
        case let .bool(b): return b ? "true" : "false"
        case let .int(i): return String(i)
        case let .double(d): return d == d.rounded() && abs(d) < 1e16 ? String(format: "%.1f", d) : String(d)
        case let .string(s): return JSONValue.quote(s)
        case let .array(items):
            if items.isEmpty { return "[]" }
            return "[\n" + items.map { inner + $0.dumps(sortKeys: sortKeys, indent: inner) }.joined(separator: ",\n")
                + "\n" + indent + "]"
        case let .object(pairs):
            if pairs.isEmpty { return "{}" }
            let ordered = sortKeys ? pairs.sorted { $0.0 < $1.0 } : pairs
            return "{\n" + ordered.map { inner + JSONValue.quote($0.0) + ": " + $0.1.dumps(sortKeys: sortKeys, indent: inner) }
                .joined(separator: ",\n") + "\n" + indent + "}"
        }
    }

    /// Python's `ensure_ascii=True` string escaping.
    static func quote(_ s: String) -> String {
        var out = "\""
        for unit in s.utf16 {
            switch unit {
            case 0x22: out += "\\\""
            case 0x5C: out += "\\\\"
            case 0x0A: out += "\\n"
            case 0x0D: out += "\\r"
            case 0x09: out += "\\t"
            case 0x08: out += "\\b"
            case 0x0C: out += "\\f"
            case 0x20...0x7F: out.unicodeScalars.append(Unicode.Scalar(unit)!)
            default: out += String(format: "\\u%04x", unit)
            }
        }
        return out + "\""
    }
}

public struct MacWinError: Error, CustomStringConvertible, Equatable {
    public let description: String
    public init(_ description: String) { self.description = description }
}

/// Python's `shlex.quote`.
public func shellQuote(_ s: String) -> String {
    if s.isEmpty { return "''" }
    let safe = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_@%+=:,./-")
    if s.unicodeScalars.allSatisfy({ safe.contains($0) }) { return s }
    return "'" + s.replacingOccurrences(of: "'", with: "'\"'\"'") + "'"
}

/// Ordered environment variables, so previews list them in a stable order.
public struct Env: Equatable {
    public private(set) var pairs: [(String, String)] = []
    public init(_ pairs: [(String, String)] = []) { for (k, v) in pairs { self[k] = v } }

    public subscript(key: String) -> String? {
        get { pairs.first { $0.0 == key }?.1 }
        set {
            if let index = pairs.firstIndex(where: { $0.0 == key }) {
                if let newValue { pairs[index].1 = newValue } else { pairs.remove(at: index) }
            } else if let newValue {
                pairs.append((key, newValue))
            }
        }
    }

    public mutating func update(_ other: Env) { for (k, v) in other.pairs { self[k] = v } }
    public var dictionary: [String: String] { Dictionary(pairs, uniquingKeysWith: { $1 }) }

    public static func == (lhs: Env, rhs: Env) -> Bool {
        lhs.pairs.count == rhs.pairs.count && zip(lhs.pairs, rhs.pairs).allSatisfy { $0 == $1 }
    }
}

struct JSONParser {
    let bytes: [UInt8]
    var index = 0

    func error(_ what: String) -> JSONSyntaxError { JSONSyntaxError(bytes: bytes, index: min(index, bytes.count), what: what) }

    mutating func skipSpace() {
        while index < bytes.count, [0x20, 0x09, 0x0A, 0x0D].contains(bytes[index]) { index += 1 }
    }

    mutating func expect(_ literal: String) throws {
        let utf8 = Array(literal.utf8)
        guard index + utf8.count <= bytes.count, Array(bytes[index..<index + utf8.count]) == utf8 else { throw error("expected \(literal)") }
        index += utf8.count
    }

    mutating func value() throws -> JSONValue {
        skipSpace()
        guard index < bytes.count else { throw error("unexpected end") }
        switch bytes[index] {
        case UInt8(ascii: "{"):
            index += 1
            var pairs: [(String, JSONValue)] = []
            skipSpace()
            if index < bytes.count, bytes[index] == UInt8(ascii: "}") { index += 1; return .object(pairs) }
            while true {
                skipSpace()
                let key = try string()
                skipSpace()
                try expect(":")
                let item = try value()
                if let existing = pairs.firstIndex(where: { $0.0 == key }) { pairs[existing].1 = item } else { pairs.append((key, item)) }
                skipSpace()
                if index < bytes.count, bytes[index] == UInt8(ascii: ",") { index += 1; continue }
                try expect("}")
                return .object(pairs)
            }
        case UInt8(ascii: "["):
            index += 1
            var items: [JSONValue] = []
            skipSpace()
            if index < bytes.count, bytes[index] == UInt8(ascii: "]") { index += 1; return .array(items) }
            while true {
                items.append(try value())
                skipSpace()
                if index < bytes.count, bytes[index] == UInt8(ascii: ",") { index += 1; continue }
                try expect("]")
                return .array(items)
            }
        case UInt8(ascii: "\""): return .string(try string())
        case UInt8(ascii: "t"): try expect("true"); return .bool(true)
        case UInt8(ascii: "f"): try expect("false"); return .bool(false)
        case UInt8(ascii: "n"): try expect("null"); return .null
        default: return try number()
        }
    }

    mutating func number() throws -> JSONValue {
        let start = index
        while index < bytes.count, "+-0123456789.eE".utf8.contains(bytes[index]) { index += 1 }
        let text = String(decoding: bytes[start..<index], as: UTF8.self)
        if let int = Int(text) { return .int(int) }
        if let double = Double(text) { return .double(double) }
        throw error("bad number")
    }

    mutating func string() throws -> String {
        try expect("\"")
        var units: [UInt16] = []
        var raw: [UInt8] = []
        func flush() { units += String(decoding: raw, as: UTF8.self).utf16; raw.removeAll() }
        while index < bytes.count {
            let byte = bytes[index]
            index += 1
            if byte == UInt8(ascii: "\"") { flush(); return String(decoding: units, as: UTF16.self) }
            if byte != UInt8(ascii: "\\") { raw.append(byte); continue }
            guard index < bytes.count else { break }
            let escape = bytes[index]
            index += 1
            flush()
            switch escape {
            case UInt8(ascii: "n"): units.append(0x0A)
            case UInt8(ascii: "t"): units.append(0x09)
            case UInt8(ascii: "r"): units.append(0x0D)
            case UInt8(ascii: "b"): units.append(0x08)
            case UInt8(ascii: "f"): units.append(0x0C)
            case UInt8(ascii: "u"):
                guard index + 4 <= bytes.count, let unit = UInt16(String(decoding: bytes[index..<index + 4], as: UTF8.self), radix: 16)
                else { throw error("bad \\u escape") }
                units.append(unit)
                index += 4
            default: units.append(UInt16(escape))
            }
        }
        throw error("unterminated string")
    }
}

/// Where JSON parsing failed, with a plain-English hint for people writing JSON by hand.
public struct JSONSyntaxError: Error, CustomStringConvertible {
    let bytes: [UInt8]
    let index: Int
    let what: String

    func line(of i: Int) -> Int { bytes[..<i].filter { $0 == 0x0A }.count + 1 }

    public var description: String {
        // The last meaningful character before the error, and the one at it.
        var p = index - 1
        while p >= 0, [0x20, 0x09, 0x0A, 0x0D].contains(bytes[p]) { p -= 1 }
        let previous = p >= 0 ? bytes[p] : 0
        let current = index < bytes.count ? bytes[index] : 0
        let prevLine = p >= 0 ? line(of: p) : 1
        if index >= bytes.count {
            return "the file ends too early. Check that every { and [ has a matching } or ] and the last } is there."
        }
        if previous == UInt8(ascii: ","), current == UInt8(ascii: "}") || current == UInt8(ascii: "]") {
            return "remove the comma at the end of line \(prevLine). The last item in a { } or [ ] block has no comma after it."
        }
        let endsValue: Set<UInt8> = Set("\"}]0123456789el".utf8)
        let startsValue: Set<UInt8> = Set("\"{[".utf8)
        if endsValue.contains(previous), startsValue.contains(current) {
            return "add a comma at the end of line \(prevLine). Every item except the last needs a comma after it."
        }
        return "something is off on line \(line(of: index)) (\(what)). Check for a missing comma, quote or bracket on that line or the one before."
    }
}
