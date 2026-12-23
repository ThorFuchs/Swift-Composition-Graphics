// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import Foundation

/// Readable JSON with the same bytes on every platform: sorted keys, two spaces, and arrays of
/// plain values on one line. `JSONEncoder` formats empty and nested values differently per platform.
enum PrettyJSON {
    static func data(_ value: JSONValue) throws -> Data { Data((try write(value, "") + "\n").utf8) }

    static func write(_ value: JSONValue, _ indent: String) throws -> String {
        let inner = indent + "  "
        switch value {
        case .object(let members) where !members.isEmpty:
            let lines = try members.keys.sorted().map { try inner + scalar(.string($0)) + ": " + write(members[$0]!, inner) }
            return "{\n" + lines.joined(separator: ",\n") + "\n" + indent + "}"
        case .array(let items) where items.contains { $0.object != nil || $0.array != nil }:
            return "[\n" + (try items.map { try inner + write($0, inner) }).joined(separator: ",\n") + "\n" + indent + "]"
        case .array(let items): return "[" + (try items.map(scalar)).joined(separator: ", ") + "]"
        case .object: return "{}"
        default: return try scalar(value)
        }
    }

    static func scalar(_ value: JSONValue) throws -> String { String(decoding: try CompositionJSON.encode(value), as: UTF8.self) }
}
