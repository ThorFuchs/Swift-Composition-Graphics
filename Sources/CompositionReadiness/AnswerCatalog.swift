// SPDX-License-Identifier: Apache-2.0
import CompositionCore
import CompositionDiagrams
import CompositionLayout
import DiagramKit
import Foundation

/// The visual answers in `Examples/Catalog/Answers`: explanatory graphics written in both languages.
///
/// They are examples of layout, not new profiles. An answer that uses an R0 profile names it.
/// `composition-render --answers` draws them, `Tools/update_examples.sh` keeps the drawings current.
public struct AnswerCatalog: Sendable {
    public struct Source: Sendable {
        /// The file, relative to the catalogue.
        public let file: String
        /// The widest column the source is meant for; nil for any wider one.
        public let maxWidth: Double?
    }
    public struct Answer: Sendable {
        public let id: String
        public let title: String
        /// What a reader asked.
        public let question: String
        /// What the example shows about the languages.
        public let shows: String
        public let language: DiagramLanguage
        public let profile: ProfileID?
        /// Narrow first; the last one has no `maxWidth`.
        public let sources: [Source]
        /// A file in the other spelling that gives the same drawing as the widest source.
        public let equivalent: String?
        /// Words in reading order; the drawing holds them in this order.
        public let reads: [String]

        /// The source for a column of `width` points.
        public func source(width: Double) -> Source { sources.first { width <= $0.maxWidth ?? .infinity } ?? sources[sources.count - 1] }
    }

    public let folder: URL
    public let widths: [Double]
    public let answers: [Answer]

    /// Reads a catalogue file. Throws for an unknown language, a missing key or a source list without an open end.
    public init(contentsOf file: URL) throws {
        folder = file.deletingLastPathComponent()
        let root = try CompositionJSON.decode(Data(contentsOf: file))
        func fail(_ pointer: String) -> CompositionError { CompositionError(.registry, "answerCatalog", pointer: pointer) }
        guard root["schemaVersion"]?.number?.intValue == 1, let widths = root["widths"]?.array?.compactMap({ $0.number?.doubleValue }), !widths.isEmpty,
              let answers = root["answers"]?.array else { throw fail("/") }
        self.widths = widths
        self.answers = try answers.enumerated().map { index, a in
            func text(_ key: String) throws -> String {
                guard let value = a[key]?.string, !value.isEmpty else { throw fail("/answers/\(index)/\(key)") }
                return value
            }
            let sources = try (a["sources"]?.array ?? []).map { s -> Source in
                guard let file = s["file"]?.string else { throw fail("/answers/\(index)/sources") }
                return Source(file: file, maxWidth: s["maxWidth"]?.number?.doubleValue)
            }
            guard let last = sources.last, last.maxWidth == nil else { throw fail("/answers/\(index)/sources") }
            let language: DiagramLanguage
            switch try text("language") {
            case "widget": language = .widget
            case "composition": language = .composition
            default: throw fail("/answers/\(index)/language")
            }
            return try Answer(id: text("id"), title: text("title"), question: text("question"), shows: text("shows"), language: language,
                              profile: a["profile"]?.string.flatMap(ProfileID.init(rawValue:)), sources: sources,
                              equivalent: a["equivalent"]?.string, reads: a["reads"]?.array?.compactMap(\.string) ?? [])
        }
    }

    /// Draws an answer for a column of `width` points, or `file` in its place.
    public func drawing(_ answer: Answer, width: Double, appearance: Appearance, file: String? = nil,
                        options: CompositionDiagramOptions = CompositionDiagramOptions()) throws -> CompositionDrawing {
        let data = try Data(contentsOf: folder.appendingPathComponent(file ?? answer.source(width: width).file))
        var source = String(decoding: data, as: UTF8.self)
        var options = options
        options.defaultWidth = width
        if answer.language == .composition {
            // A request states its own width, so the same request is drawn in another frame.
            var request = try CompositionJSON.decode(data).object ?? [:]
            var frame = request["frame"]?.object ?? [:]
            frame["width"] = .number(JSONNumber(Int(width)))
            request["frame"] = .object(frame)
            source = String(decoding: try CompositionJSON.encode(.object(request)), as: UTF8.self)
        }
        return try CompositionDiagramEngine.drawing(for: DiagramRequest(language: answer.language, source: source, appearance: appearance == .dark ? .dark : .light),
                                                    options: options)
    }

    /// `three-steps-640.svg`, `three-steps-640~dark.svg`
    public static func fileName(_ id: String, width: Double, appearance: Appearance) -> String { "\(id)-\(Int(width))\(appearance == .dark ? "~dark" : "").svg" }
}
