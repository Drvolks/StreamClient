//
//  EPGDate.swift
//  PVR Client
//
//  Fast parsing of the dates in guide data
//

import Foundation

/// Guide data can hold hundreds of thousands of programmes, and the date
/// formatters are 10 to 30 times slower than reading the digits.
nonisolated enum EPGDate {
    nonisolated(unsafe) private static let fractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
    nonisolated(unsafe) private static let plain = ISO8601DateFormatter()

    /// "yyyy-MM-ddTHH:mm:ss" with optional fractional seconds and any offset.
    /// UTC dates, which Dispatcharr sends, skip the formatters; their fraction
    /// of a second is dropped.
    static func iso8601(_ text: String) -> Date? {
        if text.hasSuffix("Z") || text.hasSuffix("+00:00") {
            let bytes = Array(text.utf8)
            let separators: [(Int, UInt8)] = [(4, 0x2D), (7, 0x2D), (10, 0x54), (13, 0x3A), (16, 0x3A)]
            if bytes.count >= 20, separators.allSatisfy({ bytes[$0.0] == $0.1 }),
               let seconds = epoch(bytes, at: (0, 5, 8, 11, 14, 17)) {
                return Date(timeIntervalSince1970: TimeInterval(seconds))
            }
        }
        return fractional.date(from: text) ?? plain.date(from: text)
    }

    /// "yyyyMMddHHmmss" with an optional " ±HHMM" offset, as Unix seconds.
    static func xmltv(_ text: String) -> Int? {
        let bytes = Array(text.utf8)
        guard bytes.count >= 14, let seconds = epoch(bytes, at: (0, 4, 6, 8, 10, 12)) else { return nil }
        guard bytes.count >= 20, bytes[14] == 0x20, bytes[15] == 0x2B || bytes[15] == 0x2D,
              let hours = twoDigits(bytes, 16), let minutes = twoDigits(bytes, 18) else { return seconds }
        let offset = hours * 3600 + minutes * 60
        return bytes[15] == 0x2B ? seconds - offset : seconds + offset
    }

    private static func twoDigits(_ bytes: [UInt8], _ index: Int) -> Int? {
        let tens = Int(bytes[index]) - 48, units = Int(bytes[index + 1]) - 48
        guard (0...9).contains(tens), (0...9).contains(units) else { return nil }
        return tens * 10 + units
    }

    /// Unix seconds of the UTC date whose fields start at these positions.
    private static func epoch(
        _ bytes: [UInt8], at field: (year: Int, month: Int, day: Int, hour: Int, minute: Int, second: Int)
    ) -> Int? {
        guard let century = twoDigits(bytes, field.year), let yearOfCentury = twoDigits(bytes, field.year + 2),
              let month = twoDigits(bytes, field.month), let day = twoDigits(bytes, field.day),
              let hour = twoDigits(bytes, field.hour), let minute = twoDigits(bytes, field.minute),
              let second = twoDigits(bytes, field.second) else { return nil }
        // Days from civil (Howard Hinnant)
        let year = century * 100 + yearOfCentury - (month <= 2 ? 1 : 0)
        let era = (year >= 0 ? year : year - 399) / 400
        let yearOfEra = year - era * 400
        let dayOfYear = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        let days = era * 146097 + dayOfEra - 719468
        return days * 86400 + hour * 3600 + minute * 60 + second
    }
}

nonisolated extension FormatStyle where Self == Date.ISO8601FormatStyle {
    /// "2026-01-01T12:00:00.000Z"
    static var iso8601WithFractionalSeconds: Self { .init(includingFractionalSeconds: true) }
}
