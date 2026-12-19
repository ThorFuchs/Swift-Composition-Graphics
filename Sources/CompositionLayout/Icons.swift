// SPDX-License-Identifier: Apache-2.0
import Foundation

/// Icon shapes for widget icon names: ChatKit's own names and the Lucide names that appear in
/// conversation exports, all drawn from Lucide paths on a 24-point grid.
public enum IconCatalog {
    /// An icon's shapes on a 24-point grid.
    public struct Icon: Hashable, Sendable {
        /// The Lucide name the shapes come from.
        public let lucideName: String
        /// The outlines, drawn as 2-point strokes (or filled, see ``filled``).
        public let paths: [ScenePath]
        /// Whether the first shape is filled and the rest drawn in a contrasting color.
        public let filled: Bool
        /// False when the name is unknown and a neutral symbol stands in.
        public let isKnown: Bool
    }

    /// The icon for a widget icon name. Unknown names fall back by prefix, then to a neutral symbol.
    public static func icon(named rawName: String) -> Icon {
        var name = rawName.lowercased().trimmingCharacters(in: .whitespaces)
        // ChatKit's `lucide:<name>` reaches any Lucide icon by its own name.
        if name.hasPrefix("lucide:") { name = String(name.dropFirst("lucide:".count)) }
        var lucide = names[name]
        var known = lucide != nil
        if lucide == nil, shapes[name] != nil { lucide = name; known = true }
        if lucide == nil, let match = prefixes.first(where: { name.hasPrefix($0.0) }) { lucide = match.1; known = true }
        let resolved = lucide ?? fallbackName
        let paths = (shapes[resolved] ?? shapes[fallbackName] ?? []).map(ScenePath.init(iconData:))
        return Icon(lucideName: resolved, paths: paths, filled: filled.contains(name), isKnown: known)
    }
}

