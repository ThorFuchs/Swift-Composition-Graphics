// SPDX-License-Identifier: Apache-2.0

/// Deterministic metrics of the widget engine's own faces from Swift-Fonts: Source Sans 3
/// (Regular, It, Medium, Semibold, SemiboldIt, Bold, BoldIt) and Cascadia Mono Regular, without
/// kerning. The tables come from the font files (`Tools/build_ui_metrics.py`), so layout is the
/// same on every platform and matches the PDF writer, which draws those files.
///
/// Proportional text can also be Inter, the font of the rounded theme. Its files are in the Sans
/// pack of Swift-Fonts (`FontPackSans`), which an app links itself; the metrics need no files.
public struct UIFontMetrics: TextMeasurer {
    /// The families of proportional text that have metrics. The raw value is the family name.
    public enum Family: String, Hashable, Sendable, CaseIterable {
        /// Source Sans 3, always bundled.
        case sourceSans3 = "Source Sans 3"
        /// Inter, from the Sans pack of Swift-Fonts.
        case inter = "Inter"
    }

    /// The family of proportional text. Nil leaves it to the theme: a ``CompositionRenderer`` uses the
    /// family its `WidgetTheme/fontFamily` names, and Source Sans 3 for a name without metrics.
    public var family: Family?

    /// The metrics of the family the theme names; on their own, those of Source Sans 3.
    public init() {}

    /// The metrics of `family`, whatever the theme names.
    public init(family: Family) { self.family = family }

    /// One face: its PostScript name, vertical metrics and advance widths in font units.
    public struct Face: Sendable {
        /// The PostScript name, such as `SourceSans3-Semibold`.
        public let postScriptName: String
        /// Font units per em.
        public let unitsPerEm: Double
        /// The typographic ascender, in font units.
        public let ascent: Double
        /// The typographic descender, positive, in font units.
        public let descent: Double
        let widths: [UInt32: UInt16]

        init(postScriptName: String, unitsPerEm: Double, ascent: Double, descent: Double, table: String) {
            self.postScriptName = postScriptName
            self.unitsPerEm = unitsPerEm
            self.ascent = ascent
            self.descent = descent
            var widths: [UInt32: UInt16] = [:]
            for entry in table.split(separator: ",") {
                let parts = entry.split(separator: ":")
                guard parts.count == 2, let width = UInt16(parts[1]) else { continue }
                let range = parts[0].split(separator: "-")
                guard let start = UInt32(range[0], radix: 16) else { continue }
                let end = range.count > 1 ? UInt32(range[1], radix: 16) ?? start : start
                for code in start...end { widths[code] = width }
            }
            self.widths = widths
        }

        /// Whether the face has a glyph for `scalar`.
        public func covers(_ scalar: Unicode.Scalar) -> Bool { widths[scalar.value] != nil }
    }

    /// The face of `family` that draws `font`; see ``face(_:)``.
    public static func face(_ font: FontSpec, of family: Family) -> Face {
        guard family == .inter, font.family == .sans else { return face(font) }
        switch (font.weight, font.italic) {
        case (.regular, false): return interRegularFace
        case (.medium, false): return interMediumFace
        case (.semibold, false): return interSemiboldFace
        case (.bold, false): return interBoldFace
        case (.regular, true), (.medium, true): return interItalicFace
        case (.semibold, true): return interSemiboldItalicFace
        case (.bold, true): return interBoldItalicFace
        }
    }

    private func face(_ font: FontSpec) -> Face { Self.face(font, of: family ?? .sourceSans3) }

    /// The Source Sans 3 or Cascadia Mono face that draws `font`. Medium italic uses the regular italic; Cascadia Mono has one face.
    public static func face(_ font: FontSpec) -> Face {
        if font.family == .mono { return monoFace }
        switch (font.weight, font.italic) {
        case (.regular, false): return regularFace
        case (.medium, false): return mediumFace
        case (.semibold, false): return semiboldFace
        case (.bold, false): return boldFace
        case (.regular, true), (.medium, true): return italicFace
        case (.semibold, true): return semiboldItalicFace
        case (.bold, true): return boldItalicFace
        }
    }

    /// The advance width of `text`, in points, without kerning or ligatures.
    public func width(of text: String, font: FontSpec) -> Double {
        let face = face(font)
        var units = 0.0
        for scalar in text.unicodeScalars {
            if let w = face.widths[scalar.value] { units += Double(w); continue }
            units += Self.fallbackWidth(scalar) * face.unitsPerEm
        }
        return units / face.unitsPerEm * font.size
    }

    /// The face's ascender at the font's size.
    public func ascent(_ font: FontSpec) -> Double {
        let face = face(font)
        return face.ascent / face.unitsPerEm * font.size
    }

    /// The face's descender at the font's size.
    public func descent(_ font: FontSpec) -> Double {
        let face = face(font)
        return face.descent / face.unitsPerEm * font.size
    }

    /// Characters the faces do not cover, in ems: a platform fallback font draws them, so their
    /// width is an estimate by script.
    static func fallbackWidth(_ s: Unicode.Scalar) -> Double {
        switch s.value {
        case 0x200B...0x200F, 0xFE00...0xFE0F, 0x2060...0x2064: 0
        case 0x2600...0x27BF, 0x1F000...0x1FAFF: 1
        case 0x1100...0x11FF, 0x2E80...0x9FFF, 0xAC00...0xD7AF, 0xF900...0xFAFF, 0xFF00...0xFF60, 0x20000...0x3FFFF: 1
        default: 0.55
        }
    }
}
