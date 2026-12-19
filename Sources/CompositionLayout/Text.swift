// SPDX-License-Identifier: Apache-2.0
import Foundation

/// The four weights of the engine's faces, as CSS weights.
public enum FontWeight: Int, Hashable, Sendable, Comparable {
    /// 400.
    case regular = 400
    /// 500.
    case medium = 500
    /// 600.
    case semibold = 600
    /// 700.
    case bold = 700

    /// Lighter weights order first.
    public static func < (a: FontWeight, b: FontWeight) -> Bool { a.rawValue < b.rawValue }

    init?(token: String?) {
        switch token {
        case "normal", "regular": self = .regular
        case "medium": self = .medium
        case "semibold": self = .semibold
        case "bold": self = .bold
        default: return nil
        }
    }

    /// Whether the standard faces draw this weight with the bold face.
    public var usesBoldFace: Bool { self >= .semibold }
}

/// A resolved font: family, size in points, weight and slant.
public struct FontSpec: Hashable, Sendable {
    /// The two families the engine draws.
    public enum Family: Hashable, Sendable {
        /// Proportional text: Source Sans 3 (or Helvetica with the standard faces).
        case sans
        /// Code: Cascadia Mono (or Courier).
        case mono
    }
    /// The family.
    public var family: Family
    /// The size, in points.
    public var size: Double
    /// The weight.
    public var weight: FontWeight
    /// Whether the face is italic.
    public var italic: Bool

    /// A font of `size` points.
    public init(family: Family = .sans, size: Double, weight: FontWeight = .regular, italic: Bool = false) {
        self.family = family; self.size = size; self.weight = weight; self.italic = italic
    }
}

/// Measures text for layout. The engine never estimates text from character counts; every width
/// comes from a measurer, and the renderers draw with the same fonts.
public protocol TextMeasurer: Sendable {
    /// The advance width of `text` in points.
    func width(of text: String, font: FontSpec) -> Double
    /// Distance from the baseline up to the top of the tallest glyphs, in points.
    func ascent(_ font: FontSpec) -> Double
    /// Distance from the baseline down, positive, in points.
    func descent(_ font: FontSpec) -> Double
}

/// Deterministic metrics of the PDF standard fonts Helvetica, Helvetica-Bold and Courier, without
/// kerning. Renderers that draw those fonts without kerning match it exactly, on every platform.
public struct StandardFontMetrics: TextMeasurer {
    /// The Helvetica and Courier metrics.
    public init() {}

    /// The advance width of `text`, in points, without kerning.
    public func width(of text: String, font: FontSpec) -> Double {
        if font.family == .mono { return Double(text.unicodeScalars.count) * 0.6 * font.size }
        let table = font.weight.usesBoldFace ? Self.boldWidths : Self.regularWidths
        var units = 0
        for scalar in text.unicodeScalars {
            if let w = table[scalar.value] { units += Int(w); continue }
            units += Int(Self.fallbackWidth(scalar, bold: font.weight.usesBoldFace))
        }
        return Double(units) / 1000 * font.size
    }

    /// 0.77 em, Helvetica's ascender.
    public func ascent(_ font: FontSpec) -> Double { 0.77 * font.size }
    /// 0.23 em, Helvetica's descender.
    public func descent(_ font: FontSpec) -> Double { 0.23 * font.size }

    static func fallbackWidth(_ s: Unicode.Scalar, bold: Bool) -> UInt16 {
        switch s.value {
        case 0x2000...0x200B, 0x202F, 0x205F: return 278
        case 0x2010...0x2015: return s.value >= 0x2014 ? 1000 : 556
        case 0x2190...0x21FF: return 584
        case 0x2600...0x27BF, 0x1F000...0x1FAFF: return 1000
        case 0x3000...0x9FFF, 0xAC00...0xD7AF, 0xFF00...0xFFEF: return 1000
        default: return bold ? 611 : 556
        }
    }
}

// MARK: Inline text

/// A styled piece of inline text.
public struct InlineRun: Hashable, Sendable {
    /// The text.
    public var text: String
    /// Whether it is bold (`**…**`).
    public var bold = false
    /// Whether it is italic (`*…*`).
    public var italic = false
    /// Whether it is code (a span in backticks), drawn monospaced.
    public var code = false
    /// Whether it is struck through (`~~…~~`).
    public var strike = false
    /// Whether it is link text; links are drawn, never followed.
    public var link = false

    /// A run of `text` with its styles.
    public init(_ text: String, bold: Bool = false, italic: Bool = false, code: Bool = false, strike: Bool = false, link: Bool = false) {
        self.text = text; self.bold = bold; self.italic = italic; self.code = code; self.strike = strike; self.link = link
    }
}

/// The inline Markdown that widget text uses: `**bold**`, `*italic*` / `_italic_`, code in backticks,
/// `~~strike~~`, `[text](url)` (drawn as text; links are never followed) and hard line breaks.
/// List markers and headings at the start of a line become a bullet or bold text.
public enum InlineMarkdown {
    /// The styled runs of `text`; line breaks are kept as `\n` runs.
    public static func parse(_ text: String) -> [InlineRun] {
        var runs: [InlineRun] = []
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        for (index, rawLine) in lines.enumerated() {
            var line = Substring(rawLine)
            var heading = false
            if let hashes = line.firstIndex(where: { $0 != "#" }), hashes != line.startIndex, line[hashes] == " " {
                heading = true
                line = line[line.index(after: hashes)...]
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") || line.hasPrefix("+ ") {
                runs.append(InlineRun("\u{2022} "))
                line = line.dropFirst(2)
            }
            var lineRuns = inline(String(line))
            if heading { for i in lineRuns.indices { lineRuns[i].bold = true } }
            runs += lineRuns
            if index < lines.count - 1 { runs.append(InlineRun("\n")) }
        }
        return merge(runs)
    }

    static func inline(_ text: String) -> [InlineRun] {
        let chars = Array(text)
        var runs: [InlineRun] = []
        var buffer = ""
        var bold = false, italic = false, strike = false
        var i = 0
        func flush() {
            if !buffer.isEmpty { runs.append(InlineRun(buffer, bold: bold, italic: italic, strike: strike)); buffer = "" }
        }
        func closes(_ marker: [Character], from start: Int) -> Bool {
            var j = start
            while j + marker.count <= chars.count {
                if Array(chars[j..<j + marker.count]) == marker { return true }
                j += 1
            }
            return false
        }
        while i < chars.count {
            let c = chars[i]
            if c == "\\", i + 1 < chars.count, "*_`~[]()#\\".contains(chars[i + 1]) {
                buffer.append(chars[i + 1]); i += 2; continue
            }
            if c == "`", let end = chars[(i + 1)...].firstIndex(of: "`") {
                flush()
                runs.append(InlineRun(String(chars[(i + 1)..<end]), bold: bold, italic: italic, code: true, strike: strike))
                i = end + 1
                continue
            }
            if c == "[", let close = chars[(i + 1)...].firstIndex(of: "]"), close + 1 < chars.count, chars[close + 1] == "(",
               let paren = chars[(close + 2)...].firstIndex(of: ")") {
                flush()
                for var run in inline(String(chars[(i + 1)..<close])) {
                    run.bold = run.bold || bold; run.italic = run.italic || italic; run.link = true
                    runs.append(run)
                }
                i = paren + 1
                continue
            }
            if (c == "*" || c == "_"), i + 1 < chars.count, chars[i + 1] == c, bold || closes([c, c], from: i + 2) {
                flush(); bold.toggle(); i += 2; continue
            }
            if c == "~", i + 1 < chars.count, chars[i + 1] == "~", strike || closes(["~", "~"], from: i + 2) {
                flush(); strike.toggle(); i += 2; continue
            }
            if c == "*" || c == "_" {
                let prev: Character? = i > 0 ? chars[i - 1] : nil
                let next: Character? = i + 1 < chars.count ? chars[i + 1] : nil
                let opens = !italic && next.map { !$0.isWhitespace } == true && (c == "*" || prev.map { !$0.isLetter && !$0.isNumber } ?? true) && closes([c], from: i + 1)
                let ends = italic && prev.map { !$0.isWhitespace } == true
                if opens || ends { flush(); italic.toggle(); i += 1; continue }
            }
            buffer.append(c)
            i += 1
        }
        flush()
        return runs
    }

    static func merge(_ runs: [InlineRun]) -> [InlineRun] {
        var out: [InlineRun] = []
        for run in runs where !run.text.isEmpty {
            if var last = out.last, last.bold == run.bold, last.italic == run.italic, last.code == run.code,
               last.strike == run.strike, last.link == run.link, run.text != "\n", last.text != "\n" {
                last.text += run.text
                out[out.count - 1] = last
            } else {
                out.append(run)
            }
        }
        return out
    }
}

// MARK: Line breaking

/// A piece of a laid-out line.
public struct LineFragment: Hashable, Sendable {
    /// The text of this piece.
    public var text: String
    /// The font it is drawn in.
    public var font: FontSpec
    /// The run it comes from.
    public var run: InlineRun
    /// Its offset from the line's start.
    public var x: Double
    /// Its advance width.
    public var width: Double
}

/// One line of a ``TextBlock``.
public struct LaidLine: Hashable, Sendable {
    /// The pieces, left to right.
    public var fragments: [LineFragment]
    /// The line's width.
    public var width: Double
}

/// Text laid out into lines at a width.
public struct TextBlock: Hashable, Sendable {
    /// The lines, top to bottom.
    public var lines: [LaidLine]
    /// The distance between baselines.
    public var lineHeight: Double
    /// The base font.
    public var font: FontSpec
    /// Whether text was cut with an ellipsis.
    public var truncated: Bool

    /// The widest line.
    public var width: Double { lines.map(\.width).max() ?? 0 }
    /// Lines times line height.
    public var height: Double { Double(lines.count) * lineHeight }
}

/// Greedy line breaking over styled runs, with optional line limit and ellipsis.
public struct LineBreaker {
    /// The metrics.
    public let measurer: any TextMeasurer
    /// The font of unstyled runs.
    public let baseFont: FontSpec

    /// A breaker with `measurer` and `baseFont`.
    public init(measurer: any TextMeasurer, baseFont: FontSpec) {
        self.measurer = measurer
        self.baseFont = baseFont
    }

    func font(for run: InlineRun) -> FontSpec {
        var f = baseFont
        if run.bold { f.weight = max(f.weight, .bold) }
        if run.italic { f.italic = true }
        if run.code { f.family = .mono; f.size = baseFont.size * 0.9 }
        return f
    }

    /// A word or space with its font.
    struct Piece { var text: String; var run: InlineRun; var font: FontSpec; var width: Double; var isSpace: Bool; var isBreak: Bool }

    func pieces(_ runs: [InlineRun]) -> [Piece] {
        var out: [Piece] = []
        for run in runs {
            if run.text == "\n" {
                out.append(Piece(text: "", run: run, font: font(for: run), width: 0, isSpace: false, isBreak: true))
                continue
            }
            let f = font(for: run)
            var current = ""
            var currentIsSpace: Bool?
            func emit() {
                guard !current.isEmpty, let space = currentIsSpace else { return }
                let text = space ? " " : current
                out.append(Piece(text: text, run: run, font: f, width: measurer.width(of: text, font: f), isSpace: space, isBreak: false))
                current = ""
            }
            for ch in run.text {
                if ch == "\n" {
                    emit(); currentIsSpace = nil
                    out.append(Piece(text: "", run: run, font: f, width: 0, isSpace: false, isBreak: true))
                    continue
                }
                let space = ch == " " || ch == "\t"
                if currentIsSpace != space { emit(); currentIsSpace = space }
                current.append(space ? " " : ch)
                // Allow breaks after hyphens and slashes inside long words.
                if !space, ch == "-" || ch == "/" { emit(); currentIsSpace = nil }
            }
            emit()
        }
        return out
    }

    /// The width of the longest unbreakable word.
    public func minimumWidth(_ runs: [InlineRun]) -> Double {
        pieces(runs).filter { !$0.isSpace }.map(\.width).max() ?? 0
    }

    /// The width of the text without wrapping.
    public func maximumWidth(_ runs: [InlineRun]) -> Double {
        layout(runs, width: .infinity, maxLines: nil, lineHeight: 0).width
    }

    /// Breaks `runs` into lines no wider than `width`; with `maxLines`, the last line ends in an ellipsis.
    public func layout(_ runs: [InlineRun], width: Double, maxLines: Int?, lineHeight: Double) -> TextBlock {
        var lines: [LaidLine] = []
        var fragments: [LineFragment] = []
        var x = 0.0
        var truncated = false
        func endLine() {
            while var last = fragments.last, last.text.hasSuffix(" ") {
                while last.text.hasSuffix(" ") { last.text.removeLast() }
                if last.text.isEmpty { fragments.removeLast(); continue }
                last.width = measurer.width(of: last.text, font: last.font)
                fragments[fragments.count - 1] = last
            }
            let w = fragments.last.map { $0.x + $0.width } ?? 0
            lines.append(LaidLine(fragments: fragments, width: w))
            fragments = []
            x = 0
        }
        func append(_ p: Piece) {
            if let last = fragments.last, last.font == p.font, last.run == p.run {
                fragments[fragments.count - 1].text += p.text
                fragments[fragments.count - 1].width = measurer.width(of: fragments[fragments.count - 1].text, font: p.font)
                x = fragments[fragments.count - 1].x + fragments[fragments.count - 1].width
            } else {
                fragments.append(LineFragment(text: p.text, font: p.font, run: p.run, x: x, width: p.width))
                x += p.width
            }
        }
        for piece in pieces(runs) {
            if piece.isBreak { endLine(); continue }
            if piece.isSpace {
                if fragments.isEmpty { continue }
                append(piece)
                continue
            }
            if x + piece.width > width + 0.001, !fragments.isEmpty {
                endLine()
            }
            if piece.width > width + 0.001 {
                // A word longer than the line: break it by characters.
                var chunk = ""
                for ch in piece.text {
                    let candidate = chunk + String(ch)
                    if !chunk.isEmpty, x + measurer.width(of: candidate, font: piece.font) > width + 0.001 {
                        append(Piece(text: chunk, run: piece.run, font: piece.font, width: measurer.width(of: chunk, font: piece.font), isSpace: false, isBreak: false))
                        endLine()
                        chunk = String(ch)
                    } else {
                        chunk = candidate
                    }
                }
                if !chunk.isEmpty {
                    append(Piece(text: chunk, run: piece.run, font: piece.font, width: measurer.width(of: chunk, font: piece.font), isSpace: false, isBreak: false))
                }
                continue
            }
            append(piece)
        }
        if !fragments.isEmpty || lines.isEmpty { endLine() }
        if let maxLines, maxLines > 0, lines.count > maxLines {
            truncated = true
            lines = Array(lines.prefix(maxLines))
            lines[maxLines - 1] = ellipsize(lines[maxLines - 1], width: width)
        }
        if width.isFinite {
            for i in lines.indices where lines[i].width > width + 0.001 {
                lines[i] = ellipsize(lines[i], width: width)
                truncated = true
            }
        }
        return TextBlock(lines: lines, lineHeight: lineHeight, font: baseFont, truncated: truncated)
    }

    /// Shortens a line so that it ends with "…" within `width`.
    func ellipsize(_ line: LaidLine, width: Double) -> LaidLine {
        var fragments = line.fragments
        let ellipsis = "\u{2026}"
        guard let lastFont = fragments.last?.font else { return line }
        let ellipsisWidth = measurer.width(of: ellipsis, font: lastFont)
        while let last = fragments.last {
            var text = last.text
            while !text.isEmpty, last.x + measurer.width(of: text, font: last.font) + ellipsisWidth > width + 0.001 {
                text.removeLast()
            }
            while text.hasSuffix(" ") { text.removeLast() }
            if !text.isEmpty || fragments.count == 1 {
                fragments[fragments.count - 1].text = text + ellipsis
                fragments[fragments.count - 1].width = measurer.width(of: text + ellipsis, font: last.font)
                break
            }
            fragments.removeLast()
        }
        let w = fragments.last.map { $0.x + $0.width } ?? 0
        return LaidLine(fragments: fragments, width: w)
    }
}
