// SPDX-License-Identifier: Apache-2.0
import Foundation

/// Deterministic number text for the R0 `numberFormat` values. It does not depend on the
/// platform's locale data, so a widget looks the same on every machine. Locales beginning with
/// `de` use a decimal comma and grouping dots; `fr` a decimal comma and thin-space grouping;
/// every other locale is written as English.
public struct NumberText: Sendable, Equatable {
    /// The R0 `numberFormat` values.
    public enum Format: String, Sendable, CaseIterable {
        /// Up to two fraction digits, trailing zeros dropped: `12.5`.
        case decimal
        /// Rounded to a whole number: `1,280`.
        case integer
        /// A fraction times 100: `0.96` is `96%`.
        case percent
        /// Mantissa and exponent: `1.28E3`.
        case scientific
        /// Thousands, millions, billions, trillions: `2.8M` (`2,8 Mio.` in German).
        case compact
        /// Two fraction digits (none for JPY and similar) and the currency symbol.
        case currency
    }

    /// The BCP 47 tag that selects separators, such as `de-DE`.
    public var locale: String

    /// Number text for `locale`; English when nil.
    public init(locale: String? = nil) { self.locale = locale ?? "en" }

    var language: String { String(locale.lowercased().prefix(2)) }
    var decimalSeparator: String { ["de", "fr", "es", "it", "nl", "pt"].contains(language) ? "," : "." }
    var groupSeparator: String {
        switch language {
        case "de", "es", "it", "nl", "pt": "."
        case "fr": "\u{202F}"
        default: ","
        }
    }

    /// `value` in `format`. A currency without a code is written as a decimal.
    public func format(_ value: Double, _ format: Format, currency: String? = nil) -> String {
        guard value.isFinite else { return "\u{2014}" }
        switch format {
        case .integer: return fixed(value, decimals: 0)
        case .decimal: return fixed(value, decimals: 2, trim: true)
        case .percent:
            let text = fixed(value * 100, decimals: 1, trim: true)
            return language == "en" ? text + "%" : text + "\u{00A0}%"
        case .scientific:
            guard value != 0 else { return "0" }
            let exponent = Int(floor(log10(abs(value))))
            let mantissa = value / pow(10, Double(exponent))
            return fixed(mantissa, decimals: 2, trim: true) + "E" + String(exponent)
        case .compact:
            let steps: [(Double, String, String)] = [(1e12, "T", "\u{00A0}Bio."), (1e9, "B", "\u{00A0}Mrd."), (1e6, "M", "\u{00A0}Mio."), (1e3, "K", "\u{00A0}Tsd.")]
            for (size, en, de) in steps where abs(value) >= size {
                let scaled = value / size
                return fixed(scaled, decimals: abs(scaled) < 10 ? 1 : 0, trim: true) + (language == "de" ? de : en)
            }
            return fixed(value, decimals: 1, trim: true)
        case .currency:
            guard let code = currency?.uppercased() else { return fixed(value, decimals: 2, trim: true) }
            let decimals = ["JPY", "KRW", "CLP", "ISK", "HUF"].contains(code) ? 0 : 2
            let symbol = ["EUR": "\u{20AC}", "USD": "$", "GBP": "\u{00A3}", "JPY": "\u{00A5}", "INR": "\u{20B9}", "KRW": "\u{20A9}"][code] ?? code
            let amount = fixed(abs(value), decimals: decimals)
            let sign = value < 0 ? "\u{2212}" : ""
            if language == "en" { return sign + symbol + (symbol.count > 1 ? "\u{00A0}" : "") + amount }
            return sign + amount + "\u{00A0}" + symbol
        }
    }

    /// `value` with `unit` after it; `%` follows without a space.
    public func format(_ value: Double, _ format: Format, unit: String?, currency: String? = nil) -> String {
        let text = self.format(value, format, currency: currency)
        guard let unit, !unit.isEmpty else { return text }
        return unit == "%" ? text + unit : text + "\u{00A0}" + unit
    }

    /// Digits rounded half away from zero, grouped by thousands.
    func fixed(_ value: Double, decimals: Int, trim: Bool = false) -> String {
        let factor = pow(10, Double(decimals))
        let scaled = (abs(value) * factor).rounded(.toNearestOrAwayFromZero)
        let whole = (scaled / factor).rounded(.down)
        let fraction = Int((scaled - whole * factor).rounded())
        var digits = String(format: "%.0f", whole)
        var grouped = ""
        while digits.count > 3 {
            grouped = groupSeparator + digits.suffix(3) + grouped
            digits = String(digits.dropLast(3))
        }
        grouped = digits + grouped
        var text = grouped
        if decimals > 0 {
            var fractionText = String(fraction)
            while fractionText.count < decimals { fractionText = "0" + fractionText }
            if trim { while fractionText.hasSuffix("0") { fractionText.removeLast() } }
            if !fractionText.isEmpty { text += decimalSeparator + fractionText }
        }
        return (value < 0 && scaled > 0 ? "\u{2212}" : "") + text
    }
}
