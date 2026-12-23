// SPDX-License-Identifier: Apache-2.0
import Foundation

/// An sRGB color with straight alpha, components in 0…1.
public struct RGBA: Hashable, Sendable {
    /// Red, 0…1.
    public var red: Double
    /// Green, 0…1.
    public var green: Double
    /// Blue, 0…1.
    public var blue: Double
    /// Opacity, 0…1.
    public var alpha: Double

    /// A color from components, each clamped to 0…1.
    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = min(1, max(0, red)); self.green = min(1, max(0, green))
        self.blue = min(1, max(0, blue)); self.alpha = min(1, max(0, alpha))
    }

    /// `0xRRGGBB`.
    public init(_ hex: UInt32, alpha: Double = 1) {
        self.init(red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255,
                  blue: Double(hex & 255) / 255, alpha: alpha)
    }

    /// Opaque white.
    public static let white = RGBA(0xFFFFFF)
    /// Opaque black.
    public static let black = RGBA(0x000000)
    /// Fully transparent.
    public static let clear = RGBA(0x000000, alpha: 0)

    /// The color with its alpha multiplied by `factor`.
    public func opacity(_ factor: Double) -> RGBA { RGBA(red: red, green: green, blue: blue, alpha: alpha * factor) }

    /// Linear blend in sRGB: `fraction` 0 is self, 1 is `other`.
    public func mixed(with other: RGBA, _ fraction: Double) -> RGBA {
        let f = min(1, max(0, fraction))
        return RGBA(red: red + (other.red - red) * f, green: green + (other.green - green) * f,
                    blue: blue + (other.blue - blue) * f, alpha: alpha + (other.alpha - alpha) * f)
    }

    /// Relative luminance (WCAG).
    public var luminance: Double {
        func channel(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * channel(red) + 0.7152 * channel(green) + 0.0722 * channel(blue)
    }

    /// The WCAG contrast ratio with `other`, 1…21; both are taken as opaque.
    public func contrast(with other: RGBA) -> Double {
        let a = luminance, b = other.luminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// `#rrggbb`, without alpha.
    public var hex: String {
        func byte(_ c: Double) -> String {
            let v = Int((c * 255).rounded())
            let s = String(v, radix: 16)
            return s.count == 1 ? "0" + s : s
        }
        return "#" + byte(red) + byte(green) + byte(blue)
    }

    /// Parses `#rgb`, `#rgba`, `#rrggbb`, `#rrggbbaa`, `rgb(…)`, `rgba(…)` and `transparent`.
    public static func css(_ text: String) -> RGBA? {
        let s = text.trimmingCharacters(in: .whitespaces).lowercased()
        if s == "transparent" { return .clear }
        if s.hasPrefix("#") {
            var digits = String(s.dropFirst())
            if digits.count == 3 || digits.count == 4 { digits = digits.map { "\($0)\($0)" }.joined() }
            guard digits.count == 6 || digits.count == 8, let v = UInt64(digits, radix: 16) else { return nil }
            if digits.count == 6 { return RGBA(UInt32(v)) }
            return RGBA(UInt32(v >> 8), alpha: Double(v & 255) / 255)
        }
        if s.hasPrefix("rgb"), let open = s.firstIndex(of: "("), let close = s.lastIndex(of: ")"), open < close {
            let body = s[s.index(after: open)..<close].replacingOccurrences(of: "/", with: ",")
            let parts = body.split(whereSeparator: { $0 == "," || $0 == " " }).map(String.init)
            func value(_ p: String, scale: Double) -> Double? {
                if p.hasSuffix("%") { return Double(p.dropLast()).map { $0 / 100 } }
                return Double(p).map { $0 / scale }
            }
            guard parts.count >= 3, let r = value(parts[0], scale: 255), let g = value(parts[1], scale: 255),
                  let b = value(parts[2], scale: 255) else { return nil }
            let a = parts.count > 3 ? value(parts[3], scale: 1) ?? 1 : 1
            return RGBA(red: r, green: g, blue: b, alpha: a)
        }
        return nil
    }
}
