// SPDX-License-Identifier: Apache-2.0
import Foundation

/// A day of the Gregorian calendar, counted without a time zone or the platform's calendar.
struct CivilDay: Sendable, Hashable, Comparable {
    /// Days since 1970-01-01.
    var number: Int

    init(number: Int) { self.number = number }

    init(year: Int, month: Int, day: Int = 1) {
        // March is the first month of the shifted year, so a leap day is the last day of it.
        let year = month <= 2 ? year - 1 : year
        let era = Self.floor(year, 400), ofEra = year - era * 400
        let ofYear = (153 * ((month + 9) % 12) + 2) / 5 + day - 1
        number = era * 146_097 + ofEra * 365 + ofEra / 4 - ofEra / 100 + ofYear - 719_468
    }

    /// Reads `YYYY-MM-DD`; nil for any other text and for a day that does not exist.
    init?(_ text: String) {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, zip(parts, [4, 2, 2]).allSatisfy({ part, count in
            part.utf8.count == count && part.utf8.allSatisfy { (48...57).contains($0) }
        }) else { return nil }
        let values = parts.compactMap { Int($0) }
        guard values.count == 3, (1...12).contains(values[1]), values[2] >= 1 else { return nil }
        self.init(year: values[0], month: values[1], day: values[2])
        guard components == (values[0], values[1], values[2]) else { return nil }
    }

    var components: (year: Int, month: Int, day: Int) {
        let shifted = number + 719_468, era = Self.floor(shifted, 146_097), ofEra = shifted - era * 146_097
        let year = (ofEra - ofEra / 1460 + ofEra / 36_524 - ofEra / 146_096) / 365
        let ofYear = ofEra - (365 * year + year / 4 - year / 100), month = (5 * ofYear + 2) / 153
        let civil = month < 10 ? month + 3 : month - 9
        return (year + era * 400 + (civil <= 2 ? 1 : 0), civil, ofYear - (153 * month + 2) / 5 + 1)
    }

    /// 0 for Monday to 6 for Sunday.
    var weekday: Int { number + 3 - Self.floor(number + 3, 7) * 7 }

    static func < (a: Self, b: Self) -> Bool { a.number < b.number }

    static func floor(_ a: Int, _ b: Int) -> Int { a >= 0 ? a / b : -((b - 1 - a) / b) }

    // MARK: Words

    /// `12 Mar 2027`, `12. März 2027` or `12 mars 2027`; without the year when `year` is false.
    func text(_ language: String, year: Bool = true) -> String {
        let (y, month, day) = components
        let name = Self.month(month, language, short: true)
        return "\(day)\(language == "de" ? "." : "")\u{00A0}\(name)" + (year ? "\u{00A0}\(y)" : "")
    }

    static func month(_ month: Int, _ language: String, short: Bool) -> String {
        let names = switch (language, short) {
        case ("de", false): ["Januar", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober", "November", "Dezember"]
        case ("de", true): ["Jan", "Feb", "März", "Apr", "Mai", "Juni", "Juli", "Aug", "Sep", "Okt", "Nov", "Dez"]
        case ("fr", false): ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"]
        case ("fr", true): ["janv.", "févr.", "mars", "avr.", "mai", "juin", "juil.", "août", "sept.", "oct.", "nov.", "déc."]
        case (_, false): ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
        default: ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        }
        return names[month - 1]
    }
}
