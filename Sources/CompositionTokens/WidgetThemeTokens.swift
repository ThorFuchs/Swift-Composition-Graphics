// SPDX-License-Identifier: Apache-2.0
import ColorKit
import CompositionLayout
import Foundation
#if os(WASI)
import DesignTokensCore
#else
import DesignTokens
#endif

/// The widget theme as W3C design tokens (DTCG 2025.10), read with Swift-Style-Engine's resolver.
///
/// Token paths, all `color` tokens unless noted:
/// - `widget.text.{prose,secondary,tertiary}`
/// - `widget.status.{success,warning,danger,info,discovery,caution}`
/// - `widget.surface.{default,secondary,tertiary,elevated,elevatedSecondary}`
/// - `widget.border.{default,subtle,strong}`
/// - `widget.chart.{blue,purple,orange,green,red,yellow,pink}`: the series colors
/// - `widget.hue.<name>`: the 500 shade of each primitive hue (`blue-500` …)
/// - `widget.font.{sans,mono}`: `fontFamily` tokens
///
/// A resolver document picks light or dark with an `appearance` modifier (contexts `light` and
/// `dark`). Any path a document leaves out keeps the engine's built-in value.
public enum WidgetThemeTokens {
    /// The name of the resolver modifier that selects `light` or `dark`.
    public static let appearanceModifier = "appearance"
    /// ChatKit's chart color names, in series order; token paths `widget.chart.<name>`.
    public static let chartNames = ["blue", "purple", "orange", "green", "red", "yellow", "pink"]

    static var colorPaths: [(String, WritableKeyPath<WidgetTheme, RGBA>)] { [
        ("widget.text.prose", \.prose), ("widget.text.secondary", \.secondary), ("widget.text.tertiary", \.tertiary),
        ("widget.status.success", \.success), ("widget.status.warning", \.warning), ("widget.status.danger", \.danger),
        ("widget.status.info", \.info), ("widget.status.discovery", \.discovery), ("widget.status.caution", \.caution),
        ("widget.surface.default", \.surface), ("widget.surface.secondary", \.surfaceSecondary),
        ("widget.surface.tertiary", \.surfaceTertiary), ("widget.surface.elevated", \.surfaceElevated),
        ("widget.surface.elevatedSecondary", \.surfaceElevatedSecondary),
        ("widget.border.default", \.border), ("widget.border.subtle", \.borderSubtle), ("widget.border.strong", \.borderStrong),
    ] }

    #if !os(WASI)
    /// The theme from resolved tokens; paths that are absent keep the built-in values.
    public static func theme(from tokens: DesignTokens.Theme, appearance: Appearance) -> WidgetTheme {
        // Only `.font` has no portable value, and no widget path reads one.
        theme(portable: PortableTheme(name: tokens.name, values: tokens.values.compactMapValues(\.portable)), appearance: appearance)
    }
    #endif

    /// The one reading of the widget paths. Not public: an overload of `theme(from:)` would make
    /// `theme(from: .init(name:values:))` ambiguous for existing callers.
    static func theme(portable tokens: PortableTheme, appearance: Appearance) -> WidgetTheme {
        var theme = WidgetTheme.standard(appearance)
        func color(_ path: String) -> RGBA? {
            tokens.color(TokenPath(path)).map { RGBA(red: $0.red, green: $0.green, blue: $0.blue, alpha: $0.alpha) }
        }
        for (path, keyPath) in colorPaths { if let c = color(path) { theme[keyPath: keyPath] = c } }
        for (i, name) in chartNames.enumerated() where i < theme.chart.count {
            if let c = color("widget.chart." + name) { theme.chart[i] = c }
        }
        for name in theme.hues.keys.sorted() { if let c = color("widget.hue." + name) { theme.hues[name] = c } }
        if case .fontFamily(let family)? = tokens[TokenPath("widget.font.sans")] { theme.fontFamily = family }
        if case .fontFamily(let family)? = tokens[TokenPath("widget.font.mono")] { theme.monoFamily = family }
        return theme
    }

    /// Resolves a DTCG resolver document for `appearance`. The `appearance` modifier, when the
    /// document has one, is set to the appearance's name; other modifiers come from `context`.
    public static func theme(resolver: DTCGResolver, appearance: Appearance, context: [String: String] = [:]) throws -> WidgetTheme {
        var context = context
        if resolver.modifiers[appearanceModifier] != nil { context[appearanceModifier] = appearance.rawValue }
        return theme(portable: try resolver.resolvePortable(context: context), appearance: appearance)
    }

    /// The engine's built-in light and dark themes as a resolver document, so that a designer
    /// can start from them. `Themes/widget.resolver.json` is this document.
    public static func builtInResolverDocument() -> JSONValue {
        func tokens(_ theme: WidgetTheme) -> JSONValue {
            var root = JSONValue.object([:])
            func put(_ path: String, _ token: JSONValue) {
                func insert(_ node: JSONValue, _ rest: ArraySlice<Substring>) -> JSONValue {
                    guard let head = rest.first else { return token }
                    var members = node.objectValue ?? [:]
                    members[String(head)] = insert(members[String(head)] ?? .object([:]), rest.dropFirst())
                    return .object(members)
                }
                root = insert(root, path.split(separator: ".")[...])
            }
            func color(_ c: RGBA) -> JSONValue {
                .object(["$type": .string("color"), "$value": .object([
                    "colorSpace": .string("srgb"),
                    "components": .array([c.red, c.green, c.blue].map { .number($0) }),
                    "alpha": .number(c.alpha),
                ])])
            }
            for (path, keyPath) in colorPaths { put(path, color(theme[keyPath: keyPath])) }
            for (i, name) in chartNames.enumerated() where i < theme.chart.count { put("widget.chart." + name, color(theme.chart[i])) }
            for name in theme.hues.keys.sorted() { put("widget.hue." + name, color(theme.hues[name]!)) }
            put("widget.font.sans", .object(["$type": .string("fontFamily"), "$value": .string(theme.fontFamily)]))
            put("widget.font.mono", .object(["$type": .string("fontFamily"), "$value": .string(theme.monoFamily)]))
            return root
        }
        return .object([
            "$schema": .string("https://www.designtokens.org/schemas/2025.10/resolver.json"),
            "name": .string("Composition widget theme"),
            "resolutionOrder": .array([.object(["$ref": .string("#/modifiers/appearance")])]),
            "modifiers": .object([
                "appearance": .object([
                    "default": .string("light"),
                    "contexts": .object(["light": .array([tokens(.light)]), "dark": .array([tokens(.dark)])]),
                ]),
            ]),
        ])
    }

    /// `builtInResolverDocument()` as stable, pretty-printed JSON.
    public static func builtInResolverJSON() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        var data = try encoder.encode(builtInResolverDocument())
        data.append(0x0A)
        return data
    }

}
