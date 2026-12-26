// SPDX-License-Identifier: Apache-2.0
import CompositionMarkup
import Foundation

/// Light or dark: which set of theme colors is used.
public enum Appearance: String, Hashable, Sendable, CaseIterable {
    /// Dark text on light surfaces.
    case light
    /// Light text on dark surfaces.
    case dark
}

/// The engine's own look for the widget vocabulary: colors for the semantic color names, the
/// type, radius and control scales. The names follow the public ChatKit widget reference; the
/// values are this project's own. A later wave reads them from design tokens.
public struct WidgetTheme: Hashable, Sendable {
    /// Light or dark.
    public var appearance: Appearance
    /// The family name of proportional text: a name of `UIFontMetrics.Family`. Any other name is drawn in Source Sans 3.
    public var fontFamily: String = "Source Sans 3"
    /// The family name of code.
    public var monoFamily: String = "Cascadia Mono"

    /// Body text (`prose`, `primary`, `emphasis`).
    public var prose: RGBA
    /// Secondary text.
    public var secondary: RGBA
    /// Tertiary text and axis labels.
    public var tertiary: RGBA
    /// Positive status.
    public var success: RGBA
    /// Warning status.
    public var warning: RGBA
    /// Errors and destructive status (`danger`, `error`).
    public var danger: RGBA
    /// Informational status and selection.
    public var info: RGBA
    /// New or highlighted things.
    public var discovery: RGBA
    /// Caution, between warning and danger.
    public var caution: RGBA

    /// The base surface.
    public var surface: RGBA
    /// A recessed surface.
    public var surfaceSecondary: RGBA
    /// A more recessed surface (tracks, placeholders).
    public var surfaceTertiary: RGBA
    /// A raised surface (cards).
    public var surfaceElevated: RGBA
    /// A raised secondary surface.
    public var surfaceElevatedSecondary: RGBA

    /// The default border.
    public var border: RGBA
    /// A subtle border and grid lines.
    public var borderSubtle: RGBA
    /// A strong border.
    public var borderStrong: RGBA

    /// Shade-500 colors of the primitive hues (`blue-500` …).
    public var hues: [String: RGBA]
    /// Series colors, in the order of ChatKit's chart color names.
    public var chart: [RGBA]

    /// The names of the ``chart`` colors that series without a color of their own get, in order.
    public var seriesOrder = WidgetTheme.chartNames
    /// The colors of series without a color of their own, in place of ``seriesOrder``. Empty keeps that order.
    /// A series that names a color of ``chart`` gets that one.
    public var seriesColors: [RGBA] = []
    /// A gradient or pattern for the color of ``seriesColors`` at the same place, or nil. Bars, areas and their
    /// legend have it in place of the color; lines and dots stay plain, and so do series that name a color of
    /// their own.
    public var seriesFills: [SceneFill?] = []

    /// The largest corner radius of bars, in points.
    public var markRadius = 4.0
    /// The gap between the pieces of a stacked bar, in points. With a gap every piece has four round
    /// corners, and a bar on the axis too; with 0 only the free end of an unstacked bar is round.
    public var markGap = 0.0
    /// How far the upper end of bars and areas moves towards white, from 0 (flat) to 1.
    public var markGradient = 0.0

    /// The built-in light theme.
    public static let light = WidgetTheme(
        appearance: .light,
        prose: RGBA(0x1D1F23), secondary: RGBA(0x5E636E), tertiary: RGBA(0x6B707B),
        success: RGBA(0x18794E), warning: RGBA(0x9C4A07), danger: RGBA(0xC42B2B), info: RGBA(0x1F63D6),
        discovery: RGBA(0x7445D8), caution: RGBA(0x8A5B00),
        surface: RGBA(0xFFFFFF), surfaceSecondary: RGBA(0xF5F6F8), surfaceTertiary: RGBA(0xECEEF1),
        surfaceElevated: RGBA(0xFFFFFF), surfaceElevatedSecondary: RGBA(0xF9FAFB),
        border: RGBA(0xDADDE2), borderSubtle: RGBA(0xE9EBEE), borderStrong: RGBA(0xB4B9C2),
        hues: WidgetTheme.baseHues,
        chart: [RGBA(0x2F6FEB), RGBA(0x8250DF), RGBA(0xE8730C), RGBA(0x1F9D55), RGBA(0xD93636), RGBA(0xD4A20B), RGBA(0xD9488F)])

    /// The built-in dark theme.
    public static let dark = WidgetTheme(
        appearance: .dark,
        prose: RGBA(0xECEDEF), secondary: RGBA(0xB3B7BF), tertiary: RGBA(0x8E939C),
        success: RGBA(0x4CC38A), warning: RGBA(0xF0A04B), danger: RGBA(0xF68984), info: RGBA(0x7AABFF),
        discovery: RGBA(0xB79EFC), caution: RGBA(0xE2B53E),
        surface: RGBA(0x1B1C1F), surfaceSecondary: RGBA(0x24262A), surfaceTertiary: RGBA(0x2D2F34),
        surfaceElevated: RGBA(0x232428), surfaceElevatedSecondary: RGBA(0x2A2C31),
        border: RGBA(0x3A3D44), borderSubtle: RGBA(0x2E3036), borderStrong: RGBA(0x555963),
        hues: WidgetTheme.baseHues,
        chart: [RGBA(0x5B8DEF), RGBA(0xA27FEA), RGBA(0xF08D3A), RGBA(0x44B87A), RGBA(0xEC6363), RGBA(0xE6BE3A), RGBA(0xE76FAA)])

    /// The built-in theme of `appearance`.
    public static func standard(_ appearance: Appearance) -> WidgetTheme { appearance == .light ? .light : .dark }

    static let baseHues: [String: RGBA] = {
        let base: [String: UInt32] = [
            "red": 0xE03B3B, "rose": 0xE0436A, "pink": 0xDB4C9A, "fuchsia": 0xC34BD6, "purple": 0x9053E0,
            "violet": 0x7B5CE6, "indigo": 0x5B63E3, "blue": 0x3478EE, "sky": 0x1E9BD8, "cyan": 0x14A7BD,
            "teal": 0x13A08F, "emerald": 0x15A36C, "green": 0x2EA043, "lime": 0x7AB51D, "yellow": 0xE3B505,
            "amber": 0xF0A20C, "orange": 0xF07A1A, "brown": 0x9A6B45, "gray": 0x7A808A, "slate": 0x6E7A8C,
            "zinc": 0x787B83, "neutral": 0x7C7C7C, "stone": 0x81796F,
        ]
        var out = base.mapValues { RGBA($0) }
        out["grey"] = out["gray"]
        return out
    }()

    // MARK: Colors

    /// A text or foreground color: a semantic name, a primitive (`blue-500`), a CSS color or a
    /// theme-aware `{ light, dark }` object.
    public func color(_ value: MarkupLiteral?) -> RGBA? {
        guard let value else { return nil }
        if value.isObject {
            let key = appearance == .light ? "light" : "dark"
            return color(value[key]) ?? color(value["light"]) ?? color(value["dark"])
        }
        guard let s = value.string?.trimmingCharacters(in: .whitespaces).lowercased(), !s.isEmpty else { return nil }
        switch s {
        case "prose", "default", "primary", "emphasis": return prose
        case "secondary": return secondary
        case "tertiary": return tertiary
        case "success": return success
        case "warning": return warning
        case "caution": return caution
        case "danger", "error": return danger
        case "info": return info
        case "discovery": return discovery
        case "subtle", "border-subtle": return borderSubtle
        case "border", "border-default": return border
        case "strong", "border-strong": return borderStrong
        case "white": return .white
        case "black": return .black
        default:
            if let chartIndex = Self.chartNames.firstIndex(of: s) { return chart[chartIndex] }
            return primitive(s) ?? RGBA.css(s)
        }
    }

    /// A fill: a surface name or any ``color(_:)``.
    public func background(_ value: MarkupLiteral?) -> RGBA? {
        if let value, value.isObject, let own = value[appearance == .light ? "light" : "dark"] { return background(own) }
        switch value?.string?.lowercased() {
        case "surface"?: return surface
        case "surface-secondary"?: return surfaceSecondary
        case "surface-tertiary"?: return surfaceTertiary
        case "surface-elevated"?: return surfaceElevated
        case "surface-elevated-secondary"?: return surfaceElevatedSecondary
        // The first series color, see-through so that overlapping areas stay visible.
        case "accent-soft"?: return (seriesColors.first ?? chart[0]).opacity(0.14)
        case let name? where name.hasPrefix("accent-"):
            // `accent-1` to `accent-100`: the same color at that many percent, for steps of one color.
            guard let percent = Int(name.dropFirst(7)), (1...100).contains(percent) else { return color(value) }
            return (seriesColors.first ?? chart[0]).opacity(Double(percent) / 100)
        default: return color(value)
        }
    }

    /// A border color: `default`, `subtle`, `strong` or any ``color(_:)``.
    public func borderColor(_ value: MarkupLiteral?) -> RGBA? {
        switch value?.string?.lowercased() {
        case "default"?: return border
        default: return color(value)
        }
    }

    static let chartNames = ["blue", "purple", "orange", "green", "red", "yellow", "pink"]

    /// `red-100` … `gray-900`: the hue's shade 500 lightened or darkened.
    public func primitive(_ s: String) -> RGBA? {
        let parts = s.split(separator: "-")
        guard parts.count == 2, let shade = Double(parts[1]), (50...950).contains(shade),
              let base = hues[String(parts[0])] else { return nil }
        if shade < 500 { return base.mixed(with: .white, (500 - shade) / 500 * 0.9) }
        if shade > 500 { return base.mixed(with: .black, (shade - 500) / 500 * 0.75) }
        return base
    }

    /// The color that reads on top of `fill`: near-black or white, whichever contrasts more.
    public func contrastingText(on fill: RGBA) -> RGBA {
        let dark = RGBA(0x16181B)
        return dark.contrast(with: fill) > RGBA.white.contrast(with: fill) ? dark : .white
    }

    // MARK: Type

    /// A size and line height, in points.
    public struct TypeStyle: Hashable, Sendable {
        /// The font size.
        public var size: Double
        /// The distance between baselines.
        public var lineHeight: Double
    }

    /// `Text` sizes: `3xs` 9 … `xl` 20 points; 16 by default.
    public func textStyle(_ token: String?) -> TypeStyle {
        switch token {
        case "3xs": TypeStyle(size: 9, lineHeight: 12)
        case "2xs": TypeStyle(size: 10, lineHeight: 14)
        case "xs": TypeStyle(size: 12, lineHeight: 16)
        case "sm": TypeStyle(size: 14, lineHeight: 20)
        case "lg": TypeStyle(size: 18, lineHeight: 26)
        case "xl": TypeStyle(size: 20, lineHeight: 28)
        default: TypeStyle(size: 16, lineHeight: 24)
        }
    }

    /// `Title` sizes: `sm` 16 … `5xl` 48 points; 20 by default.
    public func titleStyle(_ token: String?) -> TypeStyle {
        switch token {
        case "xs", "sm": TypeStyle(size: 16, lineHeight: 22)
        case "lg": TypeStyle(size: 24, lineHeight: 30)
        case "xl": TypeStyle(size: 28, lineHeight: 34)
        case "2xl": TypeStyle(size: 32, lineHeight: 38)
        case "3xl": TypeStyle(size: 36, lineHeight: 42)
        case "4xl": TypeStyle(size: 40, lineHeight: 46)
        case "5xl": TypeStyle(size: 48, lineHeight: 54)
        default: TypeStyle(size: 20, lineHeight: 26)
        }
    }

    /// `Caption` sizes: `sm` 12, `md` 13, `lg` 14 points.
    public func captionStyle(_ token: String?) -> TypeStyle {
        switch token {
        case "xs", "sm": TypeStyle(size: 12, lineHeight: 16)
        case "lg": TypeStyle(size: 14, lineHeight: 20)
        default: TypeStyle(size: 13, lineHeight: 18)
        }
    }

    /// `Label` sizes.
    public func labelStyle(_ token: String?) -> TypeStyle {
        switch token {
        case "xs": TypeStyle(size: 12, lineHeight: 16)
        case "md": TypeStyle(size: 14, lineHeight: 20)
        case "lg": TypeStyle(size: 16, lineHeight: 22)
        default: TypeStyle(size: 13, lineHeight: 18)
        }
    }

    // MARK: Scales

    /// Corner radius by token (`sm` 6 … `4xl` 32, `full`), or points.
    public func radius(_ value: MarkupLiteral?) -> Double? {
        guard let value else { return nil }
        if case .number(let n) = value { return max(0, n) }
        guard let s = value.string else { return nil }
        switch s {
        case "none": return 0
        case "2xs": return 2
        case "xs": return 4
        case "sm": return 6
        case "md": return 8
        case "lg": return 12
        case "xl": return 16
        case "2xl": return 20
        case "3xl": return 24
        case "4xl": return 32
        case "full", "100%", "50%": return .infinity
        default: return Double(s.hasSuffix("px") ? String(s.dropLast(2)) : s).map { max(0, $0) }
        }
    }

    /// Heights of buttons and fields by size token.
    public func controlHeight(_ token: String?, default fallback: Double = 36) -> Double {
        switch token {
        case "3xs": 22
        case "2xs": 24
        case "xs": 26
        case "sm": 28
        case "md": 32
        case "lg": 36
        case "xl": 40
        case "2xl": 44
        case "3xl": 48
        default: fallback
        }
    }

    /// Icon sizes: `3xs` 10 … `3xl` 32 points; 16 by default.
    public func iconSize(_ token: String?) -> Double {
        switch token {
        case "3xs": 10
        case "2xs": 11
        case "xs": 12
        case "sm": 14
        case "lg": 20
        case "xl": 24
        case "2xl": 28
        case "3xl": 32
        default: 16
        }
    }
}
