import Foundation

/// A Date Field holds a calendar day, never an instant: no time of day, and the same day for
/// everyone whatever their time zone. `FieldValue.date` carries it as that day's midnight in UTC —
/// what `field_value.date_value`'s `yyyy-MM-dd` reads back as (`SupabaseEntryRepository
/// .dateOnlyFormatter`), and what Voice Entry's extraction proposes.
///
/// Date pickers and people work in local time, so every value crosses between the two here and
/// nowhere else. Read a picked local date's day in UTC directly and it can land a day off — just
/// after midnight east of UTC, late evening west of it.
enum CalendarDay {
    static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    /// The stored value for the day `picked` falls on in `calendar` — the device's own, by default.
    static func value(forPicked picked: Date, in calendar: Calendar = .current) -> Date {
        sameDay(picked, from: calendar, to: utc)
    }

    /// A date for a picker that shows the stored `value`'s day in `calendar`.
    static func pickerDate(for value: Date, in calendar: Calendar = .current) -> Date {
        sameDay(value, from: utc, to: calendar)
    }

    /// The last instant of the stored `value`'s day — the inclusive end of a range ending on it.
    static func endOfDay(_ value: Date) -> Date {
        (utc.dateInterval(of: .day, for: value)?.end ?? value).addingTimeInterval(-0.001)
    }

    /// The stored `value`'s day as text, e.g. "Mar 1, 2026" — read in UTC, so it is never shown
    /// as the day before or after.
    static func formatted(_ value: Date, locale: Locale = .current) -> String {
        value.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, locale: locale, calendar: utc, timeZone: utc.timeZone))
    }

    /// Midnight, in `target`, of the calendar day `date` falls on in `source`.
    private static func sameDay(_ date: Date, from source: Calendar, to target: Calendar) -> Date {
        target.date(from: source.dateComponents([.year, .month, .day], from: date)) ?? date
    }
}
