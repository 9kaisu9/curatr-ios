import XCTest
@testable import Curatr

final class CalendarDayTests: XCTestCase {
    private let berlin = calendar("Europe/Berlin")
    private let losAngeles = calendar("America/Los_Angeles")

    func testADayPickedJustAfterLocalMidnightEastOfUTCIsStoredAsThatDay() {
        // 00:30 on 1 March in Berlin is still 28 February in UTC.
        let picked = try! Date("2026-02-28T23:30:00Z", strategy: .iso8601)

        let value = CalendarDay.value(forPicked: picked, in: berlin)

        XCTAssertEqual(SupabaseEntryRepository.dateOnlyFormatter.string(from: value), "2026-03-01")
    }

    func testADayPickedLateInTheEveningWestOfUTCIsStoredAsThatDay() {
        // 22:00 on 1 March in Los Angeles is already 2 March in UTC.
        let picked = try! Date("2026-03-02T06:00:00Z", strategy: .iso8601)

        let value = CalendarDay.value(forPicked: picked, in: losAngeles)

        XCTAssertEqual(SupabaseEntryRepository.dateOnlyFormatter.string(from: value), "2026-03-01")
    }

    func testAStoredDayShowsAsTheSameDayInAnyTimeZone() {
        let value = SupabaseEntryRepository.dateOnlyFormatter.date(from: "2026-03-01")!

        for calendar in [berlin, losAngeles] {
            let shown = CalendarDay.pickerDate(for: value, in: calendar)
            XCTAssertEqual(calendar.dateComponents([.year, .month, .day], from: shown), DateComponents(year: 2026, month: 3, day: 1))
            XCTAssertEqual(CalendarDay.formatted(value, locale: Locale(identifier: "en_US")), "Mar 1, 2026")
        }
    }

    func testAStoredDayRoundTripsThroughThePicker() {
        let value = SupabaseEntryRepository.dateOnlyFormatter.date(from: "2026-12-31")!

        for calendar in [berlin, losAngeles] {
            XCTAssertEqual(CalendarDay.value(forPicked: CalendarDay.pickerDate(for: value, in: calendar), in: calendar), value)
        }
    }

    private static func calendar(_ identifier: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: identifier)!
        return calendar
    }

    private func calendar(_ identifier: String) -> Calendar {
        Self.calendar(identifier)
    }
}
