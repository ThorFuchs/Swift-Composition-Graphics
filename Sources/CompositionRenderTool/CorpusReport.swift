// SPDX-License-Identifier: Apache-2.0
// `composition-render --corpus PATH…`: lays out every widget found in Markdown, text and JSON
// files (for example an OpenAI export's conversations.json) and prints counts only. No widget
// content, text or attribute value is printed; only tag names, icon names and diagnostic codes.
import CompositionLayout
import CompositionMarkup
import Foundation

struct CorpusReport {
    var files = 0
    var texts = 0
    var widgets = 0
    var tags: [String: Int] = [:]
    var codes: [String: Int] = [:]
    var unknownTags: [String: Int] = [:]
    var unknownIcons: [String: Int] = [:]
    var placeholders: [String: Int] = [:]
    var widgetsWithWarnings = 0
    var zeroHeight = 0
    var totalSeconds = 0.0
    var slowest = 0.0

    mutating func scan(_ paths: [String], renderer: CompositionRenderer) {
        for path in paths {
            let url = URL(fileURLWithPath: path)
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) else { continue }
            if isDirectory.boolValue {
                let walker = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil)
                var found: [URL] = []
                while let next = walker?.nextObject() as? URL { found.append(next) }
                for file in found.sorted(by: { $0.path < $1.path }) { scanFile(file, renderer: renderer) }
            } else {
                scanFile(url, renderer: renderer)
            }
        }
    }

    mutating func scanFile(_ url: URL, renderer: CompositionRenderer) {
        let ext = url.pathExtension.lowercased()
        guard ["md", "markdown", "txt", "json", "widget"].contains(ext), let data = try? Data(contentsOf: url) else { return }
        files += 1
        if ext == "json", let object = try? JSONSerialization.jsonObject(with: data) {
            var strings: [String] = []
            collect(object, into: &strings)
            for s in strings where s.contains("<") { scanText(s, renderer: renderer) }
        } else {
            scanText(String(decoding: data, as: UTF8.self), renderer: renderer)
        }
    }

    func collect(_ object: Any, into strings: inout [String]) {
        switch object {
        case let s as String: strings.append(s)
        case let a as [Any]: for item in a { collect(item, into: &strings) }
        case let d as [String: Any]: for key in d.keys.sorted() { collect(d[key]!, into: &strings) }
        default: break
        }
    }

    mutating func scanText(_ text: String, renderer: CompositionRenderer) {
        texts += 1
        for segment in MarkupParser.split(text) {
            guard case .widget(let element, _) = segment else { continue }
            widgets += 1
            count(element)
            let start = Date()
            let result = renderer.layout(element)
            let seconds = Date().timeIntervalSince(start)
            totalSeconds += seconds
            slowest = max(slowest, seconds)
            if result.scene.size.height <= 0 { zeroHeight += 1 }
            if result.diagnostics.contains(where: { $0.severity == .warning }) { widgetsWithWarnings += 1 }
            for d in result.diagnostics {
                codes[d.code.rawValue, default: 0] += 1
                let tag = d.path.split(separator: "/").last.map { String($0.prefix { $0 != "[" }) } ?? ""
                switch d.code {
                case .unknownTag: unknownTags[tag, default: 0] += 1
                case .notYetSupported: placeholders[tag, default: 0] += 1
                case .unknownIcon:
                    // "icon NAME is unknown; …": the icon name only.
                    let name = d.message.dropFirst(5).prefix { $0 != " " }
                    unknownIcons[String(name), default: 0] += 1
                default: break
                }
            }
        }
    }

    mutating func count(_ element: MarkupElement) {
        tags[element.canonicalName, default: 0] += 1
        for child in element.children { if case .element(let e) = child { count(e) } }
    }

    func text() -> String {
        func table(_ title: String, _ counts: [String: Int], limit: Int = 40) -> String {
            guard !counts.isEmpty else { return "\(title): none\n" }
            let rows = counts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(limit)
            return "\(title):\n" + rows.map { "  \(String($0.value).leftPadded(8))  \($0.key)" }.joined(separator: "\n") + "\n"
        }
        let average = widgets > 0 ? totalSeconds / Double(widgets) * 1000 : 0
        var out = """
        files scanned: \(files)
        text blocks: \(texts)
        widgets laid out: \(widgets)
        widgets with warnings: \(widgetsWithWarnings)
        zero-height widgets: \(zeroHeight)
        layout time: average \(String(format: "%.2f", average)) ms, longest \(String(format: "%.2f", slowest * 1000)) ms

        """
        out += table("tags", tags)
        out += table("diagnostics by code", codes)
        out += table("placeholders by tag", placeholders)
        out += table("unknown tags", unknownTags)
        out += table("unknown icons", unknownIcons)
        return out
    }
}

extension String {
    func leftPadded(_ width: Int) -> String { String(repeating: " ", count: max(0, width - count)) + self }
}
