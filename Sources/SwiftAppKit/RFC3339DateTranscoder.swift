import Foundation
import OpenAPIRuntime

/// Reads every `date-time` field an RFC 3339 API writes, whatever its fraction of a second, and writes milliseconds.
///
/// FastAPI writes microseconds, and Go's `time.Time` writes up to nanoseconds. Each leaves the fraction out where it
/// is zero. The runtime's default ISO 8601 transcoder refuses any fraction, so a single such field fails the whole
/// answer. A reading with no offset is a wall clock, such as an event's start at its venue. It is decoded as if it
/// were UTC, so ``wallClock(of:)`` gives the reading back unchanged, and the zone that goes with it resolves it.
public struct RFC3339DateTranscoder: DateTranscoder {
    public init() {}

    public func encode(_ date: Date) throws -> String {
        date.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true, timeZone: .gmt))
    }

    public func decode(_ text: String) throws -> Date {
        guard let date = Self.parse(text) else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: [], debugDescription: "\(text) is not an RFC 3339 date-time"))
        }
        return date
    }

    /// The year, month, day, hour, minute and second a reading with no offset carried, which ``decode(_:)`` read as
    /// UTC.
    public static func wallClock(of date: Date) -> DateComponents {
        utc.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
    }

    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    static func parse(_ text: String) -> Date? {
        let pattern = /(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2}):(\d{2})(\.\d+)?(Z|z|[+-]\d{2}:?\d{2})?/
        guard let match = text.wholeMatch(of: pattern) else {
            return nil
        }
        let parts = DateComponents(
            year: Int(match.1), month: Int(match.2), day: Int(match.3),
            hour: Int(match.4), minute: Int(match.5), second: Int(match.6)
        )
        guard var date = utc.date(from: parts) else {
            return nil
        }
        if let fraction = match.7, let seconds = Double("0" + fraction) {
            date += seconds
        }
        if let zone = match.8, zone != "Z", zone != "z" {
            let digits = zone.dropFirst().filter(\.isNumber)
            guard let hours = Int(digits.prefix(2)), let minutes = Int(digits.suffix(2)) else {
                return nil
            }
            let offset = TimeInterval(hours * 3600 + minutes * 60)
            date -= zone.hasPrefix("-") ? -offset : offset
        }
        return date
    }
}
