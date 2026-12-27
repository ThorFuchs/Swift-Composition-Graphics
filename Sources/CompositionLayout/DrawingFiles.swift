// SPDX-License-Identifier: Apache-2.0
import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Checks the files of a drawing by another renderer when they are added. Later nobody could say why a place stays empty:
/// a viewer shows nothing for a damaged file, and leaves out what an SVG would load.
enum DrawingFiles {
    typealias Failure = LocalAssets.Failure

    /// A whole PDF with one page that can be drawn.
    ///
    /// Everywhere the end of the file has to be there. Where CoreGraphics draws the page, it also opens the file.
    static func check(pdf: Data) throws(Failure) {
        guard pdf.starts(with: Array("%PDF-".utf8)) else { throw .corrupt("the PDF has no header") }
        guard pdf.suffix(1024).range(of: Data("%%EOF".utf8)) != nil else { throw .corrupt("the PDF has no end") }
        #if canImport(CoreGraphics)
        guard let provider = CGDataProvider(data: pdf as CFData), let document = CGPDFDocument(provider) else { throw .corrupt("the PDF can't be read") }
        guard document.isUnlocked else { throw .unsupported("the PDF needs a password") }
        guard document.numberOfPages == 1 else { throw .unsupported("the PDF has \(document.numberOfPages) pages, not one") }
        guard let box = document.page(at: 1)?.getBoxRect(.cropBox), box.width > 0, box.height > 0 else { throw .corrupt("the page of the PDF has no size") }
        #endif
    }

    /// An SVG that a viewer can show as an image: well-formed, with a size, and complete without a network, scripts or
    /// other files. In an image none of these would run or load, so the picture would only miss a part.
    static func check(svg: String) throws(Failure) {
        var scanner = SVGScanner(bytes: Array(svg.utf8))
        try scanner.scan()
    }
}

/// Reads the tags and attributes of an XML file. It checks what an XML reader refuses in files of common renderers, but it
/// is not a full XML reader.
private struct SVGScanner {
    typealias Failure = LocalAssets.Failure
    let bytes: [UInt8]
    private var at = 0
    /// The names of the elements that are open, as they are written.
    private var open: [String] = []
    private var hasRoot = false
    private var declared: Set<String> = ["xml", "xmlns"], used: Set<String> = [], namespaces: Set<String> = []

    init(bytes: [UInt8]) { self.bytes = bytes }

    private func has(_ text: String) -> Bool { bytes[at...].starts(with: text.utf8) }
    private static func isSpace(_ byte: UInt8) -> Bool { byte == 0x20 || (0x09...0x0D).contains(byte) }
    private func string(_ range: Range<Int>) -> String { String(decoding: bytes[range], as: UTF8.self) }
    private static func local(_ name: String) -> String { name.split(separator: ":").last.map(String.init) ?? name }

    /// Moves behind the next `text` and returns what stands before it.
    private mutating func skip(to text: String, _ what: String) throws(Failure) -> Range<Int> {
        let start = at, end = Array(text.utf8)
        while at + end.count <= bytes.count {
            if bytes[at] == end[0], bytes[at..<at + end.count].elementsEqual(end) { defer { at += end.count }; return start..<at }
            at += 1
        }
        throw .corrupt("the SVG has \(what) without an end")
    }

    mutating func scan() throws(Failure) {
        if has("\u{FEFF}") { at += 3 }
        while at < bytes.count {
            if bytes[at] != UInt8(ascii: "<") {
                let start = at
                while at < bytes.count, bytes[at] != UInt8(ascii: "<") { at += 1 }
                let text = string(start..<at)
                guard !open.isEmpty || text.allSatisfy(\.isWhitespace) else { throw .corrupt("the SVG has text outside its root element") }
                try references(text)
                if open.last.map(Self.local) == "style" { try style(text, "style") }
            } else if has("<!--") {
                at += 4
                _ = try skip(to: "-->", "a comment")
            } else if has("<![CDATA[") {
                guard let element = open.last else { throw .corrupt("the SVG has text outside its root element") }
                at += 9
                let text = try string(skip(to: "]]>", "a CDATA section"))
                if Self.local(element) == "style" { try style(text, "style") }
            } else if has("<!") {
                // The address of a document type is never read, but entities in it could stand for anything.
                guard !hasRoot else { throw .corrupt("the SVG has a document type after its start") }
                guard try !bytes[skip(to: ">", "a document type")].contains(UInt8(ascii: "[")) else { throw .unsupported("a document type with declarations") }
            } else if has("<?") {
                at += 2
                let text = try string(skip(to: "?>", "a processing instruction"))
                guard !text.hasPrefix("xml-stylesheet") else { throw .externalReference("a style sheet") }
            } else if has("</") {
                at += 2
                let name = try string(skip(to: ">", "a tag")).trimmingCharacters(in: .whitespacesAndNewlines)
                guard let last = open.popLast(), last == name else { throw .corrupt("the SVG closes \(name) where it is not open") }
            } else {
                at += 1
                try element()
            }
        }
        guard hasRoot else { throw .corrupt("the SVG has no root element") }
        if let name = open.last { throw .corrupt("the SVG does not close \(name)") }
        if let prefix = used.subtracting(declared).min() { throw .corrupt("the SVG does not declare the prefix \(prefix)") }
        guard namespaces.contains("http://www.w3.org/2000/svg") else { throw .corrupt("the SVG does not name its namespace") }
    }

    private mutating func name() throws(Failure) -> String {
        let start = at
        while at < bytes.count, !Self.isSpace(bytes[at]), !"=/><\"'".utf8.contains(bytes[at]) { at += 1 }
        guard at > start else { throw .corrupt("the SVG has a tag without a name") }
        let name = string(start..<at)
        if let colon = name.firstIndex(of: ":") { used.insert(String(name[..<colon])) }
        return name
    }

    private mutating func skipSpace() { while at < bytes.count, Self.isSpace(bytes[at]) { at += 1 } }

    private mutating func element() throws(Failure) {
        let name = try name(), local = Self.local(name)
        guard !open.isEmpty || !hasRoot && local == "svg" else { throw .corrupt("the SVG has the root element \(name)") }
        guard local.lowercased() != "script" else { throw .unsupported("a script") }
        var attributes: [String: String] = [:]
        while true {
            skipSpace()
            guard at < bytes.count else { throw .corrupt("the SVG has a tag without an end") }
            if bytes[at] == UInt8(ascii: ">") { at += 1; open.append(name); break }
            if has("/>") { at += 2; break }
            let key = try self.name()
            skipSpace()
            guard at < bytes.count, bytes[at] == UInt8(ascii: "=") else { throw .corrupt("the SVG has the attribute \(key) without a value") }
            at += 1
            skipSpace()
            guard at < bytes.count, bytes[at] == UInt8(ascii: "\"") || bytes[at] == UInt8(ascii: "'") else { throw .corrupt("the SVG has the attribute \(key) without quotes") }
            at += 1
            let value = try string(skip(to: bytes[at - 1] == UInt8(ascii: "'") ? "'" : "\"", "an attribute"))
            guard !value.contains("<") else { throw .corrupt("the SVG has < in the attribute \(key)") }
            guard attributes.updateValue(value, forKey: key) == nil else { throw .corrupt("the SVG has the attribute \(key) twice") }
            try references(value)
            try check(key, value, of: local)
        }
        if !hasRoot {
            hasRoot = true
            // Without a size, a viewer cuts the drawing off instead of fitting it into its place.
            guard attributes["viewBox"] != nil || attributes["width"] != nil && attributes["height"] != nil else {
                throw .corrupt("the SVG has neither a viewBox nor a width and height")
            }
        }
    }

    private mutating func check(_ key: String, _ value: String, of element: String) throws(Failure) {
        if key == "xmlns" { namespaces.insert(value); return }
        if key.hasPrefix("xmlns:") { declared.insert(String(key.dropFirst(6))); namespaces.insert(value); return }
        let local = Self.local(key).lowercased(), address = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !local.hasPrefix("on") else { throw .unsupported("the script \(key) on \(element)") }
        switch local {
        case "href", "src", "srcset", "poster":
            guard !address.hasPrefix("javascript:") else { throw .unsupported("a script in \(key) on \(element)") }
            // A link loads nothing.
            guard element == "a" || address.isEmpty || address.hasPrefix("#") || address.hasPrefix("data:") else { throw .externalReference("\(key) on \(element)") }
        default: try style(value, "\(key) on \(element)")
        }
    }

    /// Only addresses within the file are complete.
    private func style(_ text: String, _ place: String) throws(Failure) {
        guard text.contains("(") || text.contains("@") else { return }
        let text = text.lowercased()
        guard !text.contains("@import") else { throw .externalReference("@import in \(place)") }
        for part in text.components(separatedBy: "url(").dropFirst() {
            let address = part.replacingOccurrences(of: "&quot;", with: "").drop { $0.isWhitespace || $0 == "\"" || $0 == "'" }
            guard address.hasPrefix("#") || address.hasPrefix("data:") || address.hasPrefix(")") else { throw .externalReference("url() in \(place)") }
        }
    }

    /// XML knows five names; the others of HTML, such as `&nbsp;`, end the drawing in a viewer.
    private func references(_ text: String) throws(Failure) {
        for part in text.split(separator: "&", omittingEmptySubsequences: false).dropFirst() {
            let name = part.prefix { $0 != ";" }
            let isNumber = name.hasPrefix("#x") ? !name.dropFirst(2).isEmpty && name.dropFirst(2).allSatisfy(\.isHexDigit)
                : name.hasPrefix("#") && name.count > 1 && name.dropFirst().allSatisfy { ("0"..."9").contains($0) }
            guard name.count < part.count, isNumber || ["amp", "lt", "gt", "quot", "apos"].contains(name) else { throw .corrupt("the SVG has the unknown reference &\(name.prefix(12))") }
        }
    }
}
