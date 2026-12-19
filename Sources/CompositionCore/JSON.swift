import Foundation

/// Stable stage/code/pointer. Byte offsets are UTF-8 byte offsets when available.
public struct CompositionError: Error, Equatable, Sendable, CustomStringConvertible {
    /// Where admission failed.
    public enum Stage: String, Sendable {
        /// Reading JSON bytes (syntax, duplicates, budgets).
        case decoding
        /// Checking the schema.
        case schema
        /// Cross-field checks and asset bindings.
        case semantic
        /// Loading the registry itself.
        case registry
        /// Writing JSON.
        case encoding
    }
    /// The stage that failed.
    public let stage: Stage
    /// A stable code, such as `required` or `type.number`.
    public let code: String
    /// The JSON pointer of the offending value; empty for the root.
    public let pointer: String
    /// The UTF-8 byte offset in the input, when known.
    public let byteOffset: Int?
    /// An error at `stage` with `code`.
    public init(_ stage: Stage, _ code: String, pointer: String = "", byteOffset: Int? = nil) {
        self.stage = stage; self.code = code; self.pointer = pointer; self.byteOffset = byteOffset
    }
    /// `stage:code at /pointer`, with the byte offset when known.
    public var description: String { "\(stage.rawValue):\(code) at \(pointer.isEmpty ? "/" : pointer)" + (byteOffset.map { " byte \($0)" } ?? "") }
}

/// R0 finite JSON number. Retains the exact input lexeme and compares its decimal value
/// without converting to binary64. Native geometry conversion is an explicit later step.
public struct JSONNumber: Sendable, Comparable, Codable {
    /// The number exactly as written.
    public let lexeme: String
    private let negative: Bool
    private let digits: String
    private let exponent: Int

    /// The number of an integer.
    public init(_ integer: Int) { self.init(validatedInteger: integer) }
    private init(validatedInteger integer: Int) {
        let s = String(integer)
        lexeme = s; negative = integer < 0
        var d = String(s.dropFirst(negative ? 1 : 0)); var e = 0
        if integer == 0 { d = "0" }
        else { while d.last == "0" { d.removeLast(); e += 1 } }
        digits = d; exponent = e
    }
    /// Reads a JSON number lexeme; throws for anything that is not a finite JSON number.
    public init(lexeme s: String) throws {
        let b = Array(s.utf8)
        func invalid() -> CompositionError { .init(.decoding, "number.invalid") }
        guard !b.isEmpty, b.count <= 128 else { throw invalid() }
        var i = 0; let neg = b[0] == 45
        if neg { i += 1 }
        func digit(_ j: Int) -> Bool { j < b.count && b[j] >= 48 && b[j] <= 57 }
        guard digit(i) else { throw invalid() }
        let start = i
        if b[i] == 48 { i += 1; guard !digit(i) else { throw invalid() } }
        else { while digit(i) { i += 1 } }
        var coeff = Array(b[start..<i]); var scale = 0
        if i < b.count, b[i] == 46 {
            i += 1; let frac = i; guard digit(i) else { throw invalid() }
            while digit(i) { i += 1 }; coeff += b[frac..<i]; scale = i-frac
        }
        var exp = 0
        if i < b.count && (b[i] == 101 || b[i] == 69) {
            i += 1; var minus = false
            if i < b.count && (b[i] == 43 || b[i] == 45) { minus = b[i] == 45; i += 1 }
            guard digit(i) else { throw invalid() }
            while digit(i) { exp = exp*10 + Int(b[i]-48); guard exp <= 400 else { throw invalid() }; i += 1 }
            if minus { exp = -exp }
        }
        guard i == b.count, let n = Double(s), n.isFinite else { throw invalid() }
        while coeff.first == 48 { coeff.removeFirst() }
        if coeff.isEmpty { self.lexeme = s; negative = false; digits = "0"; exponent = 0; return }
        guard n != 0 else { throw invalid() } // reject nonzero binary64 underflow
        var e = exp-scale
        while coeff.last == 48 { coeff.removeLast(); e += 1 }
        let d = String(decoding: coeff, as: UTF8.self)
        // Deliberate native tightening: mathematical integer magnitude <= 10^100.
        guard e < 0 || d.count+e <= 100 || (d == "1" && e == 100) else { throw invalid() }
        self.lexeme = s; negative = neg; digits = d; exponent = e
    }
    private init(normalizedDigits: String, exponent: Int, negative: Bool) {
        self.digits=normalizedDigits;self.exponent=exponent;self.negative=negative
        self.lexeme=(negative ? "-":"")+normalizedDigits+"e"+String(exponent)
    }
    func doubled() -> Self {
        if digits == "0" { return self }
        var carry=0, result=[UInt8]()
        for c in digits.utf8.reversed() { let v=Int(c-48)*2+carry;result.append(UInt8(v%10)+48);carry=v/10 }
        if carry>0 { result.append(UInt8(carry)+48) }
        var d=String(decoding:result.reversed(),as:UTF8.self),e=exponent
        while d.last == "0" { d.removeLast();e+=1 }
        return Self(normalizedDigits:d,exponent:e,negative:negative)
    }
    /// Whether the value is a whole number (`1.0` and `1e2` are).
    public var isInteger: Bool { exponent >= 0 }
    /// The nearest `Double`; the one lossy step, taken explicitly.
    public var doubleValue: Double? { Double(lexeme) }
    /// The value as `Int` when it is whole and fits.
    public var intValue: Int? {
        guard isInteger, digits.count + exponent <= 20 else { return nil }
        return Int((negative ? "-" : "") + digits + String(repeating: "0", count: exponent))
    }
    /// Equal decimal values, whatever their spelling (`1`, `1.0`, `10e-1`).
    public static func == (a: Self, b: Self) -> Bool { a.negative == b.negative && a.digits == b.digits && a.exponent == b.exponent }
    private static func magnitudeLess(_ a: Self, _ b: Self) -> Bool {
        if a.digits == "0" { return b.digits != "0" }; if b.digits == "0" { return false }
        let am = a.digits.count+a.exponent, bm = b.digits.count+b.exponent
        if am != bm { return am < bm }
        let n = max(a.digits.count,b.digits.count)
        return a.digits + String(repeating:"0",count:n-a.digits.count) < b.digits + String(repeating:"0",count:n-b.digits.count)
    }
    /// Compares decimal values exactly.
    public static func < (a: Self, b: Self) -> Bool {
        if a == b { return false }; if a.negative != b.negative { return a.negative }
        return a.negative ? magnitudeLess(b,a) : magnitudeLess(a,b)
    }
    // Codable compatibility is intentionally narrower than strict lexical transport.
    /// Decodes from a trusted decoder; use ``CompositionJSON`` at the trust boundary.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let n = try? c.decode(Int.self) { self.init(n); return }
        try self.init(lexeme: String(c.decode(Double.self)))
    }
    /// Encodes the value.
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.singleValueContainer()
        if let i = intValue { try c.encode(i); return }
        guard let d = doubleValue, let back = try? Self(lexeme: String(d)), back == self else { throw CompositionError(.encoding,"number.codablePrecision") }
        try c.encode(d)
    }
}

/// Lossless number lexemes, explicit null, ordered arrays. Object insertion order is nonsemantic.
public indirect enum JSONValue: Sendable, Equatable, Codable {
    /// `null`: a value that is explicitly unavailable, unlike an absent member.
    case null
    /// `true` or `false`.
    case bool(Bool)
    /// A finite number with its exact lexeme.
    case number(JSONNumber)
    /// A string.
    case string(String)
    /// An array, in order.
    case array([JSONValue])
    /// An object; member order carries no meaning.
    case object([String:JSONValue])
    /// The members, when the value is an object.
    public var object: [String:JSONValue]? { if case let .object(v) = self { v } else { nil } }
    /// The items, when the value is an array.
    public var array: [JSONValue]? { if case let .array(v) = self { v } else { nil } }
    /// The text, when the value is a string.
    public var string: String? { if case let .string(v) = self { v } else { nil } }
    /// The number, when the value is a number.
    public var number: JSONNumber? { if case let .number(v) = self { v } else { nil } }
    /// The Boolean, when the value is `true` or `false`.
    public var bool: Bool? { if case let .bool(v) = self { v } else { nil } }
    /// The member `key`, when the value is an object.
    public subscript(_ key: String) -> JSONValue? { object?[key] }
    /// Decodes from a trusted decoder; use ``CompositionJSON`` at the trust boundary.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let x = try? c.decode(Bool.self) { self = .bool(x) }
        else if let x = try? c.decode(JSONNumber.self) { self = .number(x) }
        else if let x = try? c.decode(String.self) { self = .string(x) }
        else if let x = try? c.decode([JSONValue].self) { self = .array(x) }
        else { self = .object(try c.decode([String:JSONValue].self)) }
    }
    /// Encodes the value.
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self { case .null: try c.encodeNil(); case .bool(let v): try c.encode(v); case .number(let v): try c.encode(v); case .string(let v): try c.encode(v); case .array(let v): try c.encode(v); case .object(let v): try c.encode(v) }
    }
}

/// Budgets for JSON input, capped at the R0 maxima.
public struct JSONLimits: Sendable, Equatable {
    /// The largest input, in bytes (at most 1 MiB).
    public let maxBytes: Int
    /// The deepest nesting (at most 48).
    public let maxDepth: Int
    /// The most values in total (at most 25,000).
    public let maxItems: Int
    /// Budgets, each clamped to 1 … the R0 maximum.
    public init(maxBytes: Int = 1_048_576, maxDepth: Int = 48, maxItems: Int = 25_000) {
        self.maxBytes = max(1,min(maxBytes,1_048_576)); self.maxDepth = max(1,min(maxDepth,48)); self.maxItems = max(1,min(maxItems,25_000))
    }
    /// The R0 maxima.
    public static let r0 = Self()
}

func pointer(_ base: String, _ key: String) -> String { base + "/" + key.replacingOccurrences(of:"~",with:"~0").replacingOccurrences(of:"/",with:"~1") }

/// The strict trust boundary, unlike Foundation JSONDecoder (which may coalesce duplicate keys).
public enum CompositionJSON {
    /// Strict JSON: rejects duplicate keys, non-finite numbers, invalid UTF-8, trailing content and
    /// anything over `limits`.
    public static func decode(_ data: Data, limits: JSONLimits = .r0) throws -> JSONValue {
        guard data.count <= limits.maxBytes else { throw CompositionError(.decoding,"budget.bytes") }
        var p = Parser(bytes:Array(data), limits:limits); let v = try p.value(0, ""); p.space()
        guard p.i == p.bytes.count else { throw p.error("trailingContent", "") }; return v
    }
    /// Canonical JSON: sorted keys, numbers as their lexemes, no insignificant whitespace.
    public static func encode(_ value: JSONValue, limits: JSONLimits = .r0) throws -> Data {
        var w = Writer(limits:limits); try w.value(value,0,""); return Data(w.out)
    }
    private struct Parser {
        let bytes: [UInt8], limits: JSONLimits
        var i = 0, items = 0
        func error(_ code:String,_ path:String) -> CompositionError { .init(.decoding,code,pointer:path,byteOffset:i) }
        mutating func space() { while i < bytes.count && [9,10,13,32].contains(bytes[i]) { i += 1 } }
        mutating func consume(_ b:UInt8) -> Bool { guard i < bytes.count, bytes[i] == b else { return false }; i += 1; return true }
        mutating func word(_ s:String,_ path:String) throws { for b in s.utf8 { guard consume(b) else { throw error("syntax.literal",path) } } }
        mutating func value(_ depth:Int,_ path:String) throws -> JSONValue {
            items += 1; guard items <= limits.maxItems else { throw error("budget.items",path) }; guard depth <= limits.maxDepth else { throw error("budget.depth",path) }
            space(); guard i < bytes.count else { throw error("syntax.eof",path) }
            switch bytes[i] {
            case 110: try word("null",path); return .null
            case 116: try word("true",path); return .bool(true)
            case 102: try word("false",path); return .bool(false)
            case 34: return .string(try string(path))
            case 91:
                i += 1; space(); var a=[JSONValue](); if consume(93) { return .array(a) }
                while true { a.append(try value(depth+1,pointer(path,String(a.count)))); space(); if consume(93) { return .array(a) }; guard consume(44) else { throw error("syntax.array",path) }; space() }
            case 123:
                i += 1; space(); var o=[String:JSONValue](); if consume(125) { return .object(o) }
                while true {
                    let k=try string(path); let kp=pointer(path,k)
                    guard o[k] == nil else { throw error("duplicateKey",kp) }; space(); guard consume(58) else { throw error("syntax.colon",kp) }
                    o[k]=try value(depth+1,kp); space(); if consume(125) { return .object(o) }; guard consume(44) else { throw error("syntax.object",path) }; space()
                }
            case 45,48...57:
                let start=i; while i<bytes.count && ((48...57).contains(bytes[i]) || [45,43,46,101,69].contains(bytes[i])) { i+=1 }
                do { return .number(try JSONNumber(lexeme:String(decoding:bytes[start..<i],as:UTF8.self))) } catch { throw self.error("number.invalid",path) }
            default: throw error("syntax.value",path)
            }
        }
        mutating func hex(_ path:String) throws -> UInt32 {
            var v:UInt32=0
            for _ in 0..<4 { guard i<bytes.count else { throw error("syntax.unicode",path) }; let b=bytes[i]; i+=1
                let n:UInt8; switch b { case 48...57:n=b-48; case 65...70:n=b-55; case 97...102:n=b-87; default:throw error("syntax.unicode",path) }; v=v*16+UInt32(n)
            }; return v
        }
        mutating func string(_ path:String) throws -> String {
            guard consume(34) else { throw error("syntax.string",path) }; var out=[UInt8]()
            while i<bytes.count {
                let b=bytes[i]; i+=1
                if b==34 { guard let s=String(bytes:out,encoding:.utf8) else { throw error("syntax.utf8",path) }; return s }
                guard b>=32 else { throw error("syntax.control",path) }
                if b != 92 { out.append(b); continue }
                guard i<bytes.count else { throw error("syntax.escape",path) }; let esc=bytes[i]; i+=1
                switch esc {
                case 34,47,92:out.append(esc)
                case 98:out.append(8); case 102:out.append(12); case 110:out.append(10); case 114:out.append(13); case 116:out.append(9)
                case 117:
                    var n=try hex(path)
                    if (0xD800...0xDBFF).contains(n) { guard consume(92),consume(117) else { throw error("syntax.surrogate",path) }; let low=try hex(path); guard (0xDC00...0xDFFF).contains(low) else { throw error("syntax.surrogate",path) }; n=0x10000+(n-0xD800)*1024+low-0xDC00 }
                    guard let u=Unicode.Scalar(n) else { throw error("syntax.surrogate",path) }; out+=String(u).utf8
                default:throw error("syntax.escape",path)
                }
            }; throw error("syntax.stringEOF",path)
        }
    }
    private struct Writer {
        let limits:JSONLimits; var out=[UInt8](),items=0
        mutating func append(_ s:String,_ path:String) throws { guard s.utf8.count <= limits.maxBytes-out.count else { throw CompositionError(.encoding,"budget.bytes",pointer:path) };out += s.utf8 }
        mutating func string(_ s:String,_ path:String) throws {
            try append("\"",path)
            for scalar in s.unicodeScalars {
                switch scalar.value {
                case 34:try append("\\\"",path);case 92:try append("\\\\",path)
                case 0...31:let h=String(scalar.value,radix:16);try append("\\u"+String(repeating:"0",count:4-h.count)+h,path)
                default:try append(String(scalar),path)
                }
            }; try append("\"",path)
        }
        mutating func value(_ v:JSONValue,_ depth:Int,_ path:String) throws {
            items+=1;guard items<=limits.maxItems else { throw CompositionError(.encoding,"budget.items",pointer:path) };guard depth<=limits.maxDepth else { throw CompositionError(.encoding,"budget.depth",pointer:path) }
            switch v {
            case .null:try append("null",path);case .bool(let b):try append(b ? "true":"false",path);case .number(let n):try append(n.lexeme,path);case .string(let s):try string(s,path)
            case .array(let a):try append("[",path);for (i,x) in a.enumerated(){if i>0{try append(",",path)};try value(x,depth+1,pointer(path,String(i)))};try append("]",path)
            case .object(let o):try append("{",path);for (i,k) in o.keys.sorted(by:{$0.utf8.lexicographicallyPrecedes($1.utf8)}).enumerated(){if i>0{try append(",",path)};try string(k,path);try append(":",path);if let x=o[k]{try value(x,depth+1,pointer(path,k))}};try append("}",path)
            }
        }
    }
}
