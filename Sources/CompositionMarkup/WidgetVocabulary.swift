// SPDX-License-Identifier: Apache-2.0

/// The widget tags the engine knows, in their canonical (export dialect) spelling.
public enum WidgetVocabulary {
    /// Canonical names of tags that start a widget when they open a line of Markdown.
    public static let rootTags: Set<String> = [
        "basic", "box", "row", "col", "card", "grid", "list", "table", "listview", "text", "title", "caption",
        "badge", "divider", "spacer", "icon", "button", "select", "label", "checkbox", "radio-group",
        "chart", "markdown", "form", "image", "input", "textarea", "date-picker", "transition",
        "pressable", "segmented-control",
    ]

    /// Canonical names that may close a line without opening one (a stray closing tag).
    static let strayClosers: Set<String> = rootTags.union(["grid-item", "list-item", "table-row", "table-cell"])

    /// Lowercase, with ChatKit's dotted and camel-case names mapped onto the export dialect:
    /// `Table.Row` → `table-row`, `RadioGroup` → `radio-group`.
    public static func canonical(_ name: String) -> String {
        let lower = name.lowercased()
        switch lower {
        case "table.row": return "table-row"
        case "table.cell": return "table-cell"
        case "radiogroup": return "radio-group"
        case "datepicker": return "date-picker"
        case "listviewitem": return "list-item"
        case "segmentedcontrol": return "segmented-control"
        case "asyncimage", "img": return "image"
        case "overlayitem": return "overlay-item"
        default: return lower
        }
    }
}
