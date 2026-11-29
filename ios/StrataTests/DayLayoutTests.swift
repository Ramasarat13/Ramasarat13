import XCTest
@testable import Strata

final class DayLayoutTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        return calendar
    }()

    private func time(_ hour: Int, _ minute: Int = 0, day: Int = 20) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!
    }

    private func event(_ title: String, _ start: Date, _ end: Date, allDay: Bool = false) -> CalendarEvent {
        CalendarEvent(
            id: title, providerID: "test", eventIdentifier: title, calendarID: "test:calendar",
            title: title, start: start, end: end, isAllDay: allDay
        )
    }

    private func day(_ events: [CalendarEvent], reminders: [ReminderItem] = []) -> TimelineDay {
        TimelineDay(date: time(0), end: time(0, day: 21), events: events, reminders: reminders)
    }

    private func layout(_ day: TimelineDay) -> [String: DayLayoutItem] {
        Dictionary(uniqueKeysWithValues: DayLayout.items(for: day, calendar: calendar).map { ($0.entry.title, $0) })
    }

    func testEventsSitAtTheirWallClockMinutes() {
        let items = layout(day([event("Lunch", time(13), time(14, 30))]))
        XCTAssertEqual(items["Lunch"]?.startMinute, 13 * 60)
        XCTAssertEqual(items["Lunch"]?.endMinute, 14 * 60 + 30)
        XCTAssertEqual(items["Lunch"]?.columns, 1)
    }

    func testOverlappingEventsShareTheWidth() {
        let items = layout(day([
            event("A", time(9), time(11)),
            event("B", time(10), time(12)),
            event("C", time(10, 30), time(11)),
            event("Later", time(15), time(16)),
        ]))
        XCTAssertEqual(items["A"]?.column, 0)
        XCTAssertEqual(items["B"]?.column, 1)
        XCTAssertEqual(items["C"]?.column, 2)
        XCTAssertEqual(Set(["A", "B", "C"].compactMap { items[$0]?.columns }), [3])
        // Not overlapping anything, so it gets the full width again.
        XCTAssertEqual(items["Later"]?.column, 0)
        XCTAssertEqual(items["Later"]?.columns, 1)
    }

    func testAFreedColumnIsReused() {
        let items = layout(day([
            event("A", time(9), time(10)),
            event("B", time(9, 30), time(11)),
            event("C", time(10), time(10, 30)),
        ]))
        XCTAssertEqual(items["C"]?.column, 0)
        XCTAssertEqual(items["A"]?.columns, 2)
    }

    func testAllDayEventsAndUntimedRemindersStayOffTheGrid() {
        let items = layout(day(
            [event("Holiday", time(0), time(0, day: 21).addingTimeInterval(-1), allDay: true)],
            reminders: [
                ReminderItem(id: "r1", providerID: "test", reminderIdentifier: "r1", listID: "l", title: "Any time", due: time(0)),
                ReminderItem(id: "r2", providerID: "test", reminderIdentifier: "r2", listID: "l", title: "At four",
                             due: time(16), hasTime: true),
            ]
        ))
        XCTAssertEqual(Set(items.keys), ["At four"])
        XCTAssertEqual(items["At four"]?.startMinute, 16 * 60)
        XCTAssertEqual(items["At four"]?.endMinute, 16 * 60 + DayLayout.reminderMinutes)
    }

    func testOvernightEventsAreClippedToTheDay() {
        let items = layout(day([
            event("Flight", time(22), time(6, day: 21)),
            event("Tiny", time(12), time(12, 5)),
        ]))
        XCTAssertEqual(items["Flight"]?.startMinute, 22 * 60)
        XCTAssertEqual(items["Flight"]?.endMinute, DayLayout.minutesInDay)
        // Very short events still get room to be read and clicked.
        XCTAssertEqual(items["Tiny"]?.endMinute, 12 * 60 + DayLayout.minimumMinutes)
    }
}
