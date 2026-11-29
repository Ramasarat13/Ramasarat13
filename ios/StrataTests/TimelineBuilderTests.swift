import XCTest
@testable import Strata

final class TimelineBuilderTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func event(
        _ title: String,
        from start: Date,
        to end: Date,
        allDay: Bool = false
    ) -> CalendarEvent {
        CalendarEvent(
            id: title,
            providerID: "test",
            eventIdentifier: title,
            calendarID: "test:calendar",
            title: title,
            start: start,
            end: end,
            isAllDay: allDay
        )
    }

    private var range: DateInterval {
        DateInterval(start: date(2026, 1, 1), end: date(2027, 1, 1))
    }

    private func build(
        _ events: [CalendarEvent],
        reminders: [ReminderItem] = [],
        today: Date? = nil
    ) -> [TimelineDay] {
        TimelineBuilder.days(
            from: events,
            reminders: reminders,
            calendar: calendar,
            today: today ?? date(2026, 11, 11, 15),
            range: range
        )
    }

    func testTodayIsListedEvenWithoutEvents() {
        let days = build([])
        XCTAssertEqual(days.map(\.date), [date(2026, 11, 11)])
        XCTAssertTrue(days[0].events.isEmpty)
    }

    func testOnlyDaysWithEventsAreListed() {
        let days = build([
            event("A", from: date(2026, 11, 9, 10), to: date(2026, 11, 9, 11)),
            event("B", from: date(2026, 11, 14, 10), to: date(2026, 11, 14, 11)),
        ])
        XCTAssertEqual(days.map(\.date), [date(2026, 11, 9), date(2026, 11, 11), date(2026, 11, 14)])
    }

    func testMultiDayEventAppearsOnEveryDayItCovers() {
        let trip = event("Trip", from: date(2026, 11, 20), to: date(2026, 11, 23).addingTimeInterval(-1), allDay: true)
        let days = build([trip]).filter { $0.events.contains(trip) }
        XCTAssertEqual(days.map(\.date), [date(2026, 11, 20), date(2026, 11, 21), date(2026, 11, 22)])
    }

    func testEventEndingAtMidnightStaysOnItsOwnDay() {
        let late = event("Late", from: date(2026, 11, 20, 22), to: date(2026, 11, 21))
        let days = build([late]).filter { $0.events.contains(late) }
        XCTAssertEqual(days.map(\.date), [date(2026, 11, 20)])
        XCTAssertEqual(days[0].placement(of: late), .within)
    }

    func testOvernightEventIsPlacedDifferentlyOnEachDay() {
        let flight = event("Flight", from: date(2026, 11, 20, 23), to: date(2026, 11, 21, 6))
        let days = build([flight]).filter { $0.events.contains(flight) }
        XCTAssertEqual(days.count, 2)
        XCTAssertEqual(days[0].placement(of: flight), .startsToday)
        XCTAssertEqual(days[1].placement(of: flight), .endsToday)
    }

    func testAllDayEventsSortFirstThenByStartTime() {
        let days = build([
            event("Lunch", from: date(2026, 11, 20, 13), to: date(2026, 11, 20, 14)),
            event("Standup", from: date(2026, 11, 20, 9, 30), to: date(2026, 11, 20, 9, 45)),
            event("Birthday", from: date(2026, 11, 20), to: date(2026, 11, 21).addingTimeInterval(-1), allDay: true),
        ])
        let day = days.first { $0.date == date(2026, 11, 20) }
        XCTAssertEqual(day?.events.map(\.title), ["Birthday", "Standup", "Lunch"])
    }

    func testEventsOutsideTheLoadedRangeAreClipped() {
        let old = event("Old", from: date(2025, 6, 1, 10), to: date(2025, 6, 1, 11))
        let spanning = event("Spanning", from: date(2025, 12, 30), to: date(2026, 1, 3).addingTimeInterval(-1), allDay: true)
        let days = build([old, spanning])
        XCTAssertFalse(days.contains { $0.events.contains(old) })
        XCTAssertEqual(days.filter { $0.events.contains(spanning) }.map(\.date), [date(2026, 1, 1), date(2026, 1, 2)])
    }

    func testNowMarkerSitsBeforeTheNextTimedEvent() {
        let now = date(2026, 11, 11, 15)
        let days = build([
            event("Holiday", from: date(2026, 11, 11), to: date(2026, 11, 12).addingTimeInterval(-1), allDay: true),
            event("Morning", from: date(2026, 11, 11, 9), to: date(2026, 11, 11, 10)),
            event("Ongoing", from: date(2026, 11, 11, 14, 30), to: date(2026, 11, 11, 15, 30)),
            event("Evening", from: date(2026, 11, 11, 19), to: date(2026, 11, 11, 20)),
        ], today: now)
        XCTAssertEqual(days[0].events.map(\.title), ["Holiday", "Morning", "Ongoing", "Evening"])
        XCTAssertEqual(days[0].nowIndex(at: now), 3)
        XCTAssertEqual(days[0].nowIndex(at: date(2026, 11, 11, 23)), 4)
    }

    func testAllDayDraftIsNormalizedToWholeDays() {
        var draft = EventDraft(calendarID: "test:calendar", start: date(2026, 11, 20, 14), end: date(2026, 11, 21, 9))
        draft.isAllDay = true
        let normalized = draft.normalized(calendar: calendar)
        XCTAssertEqual(normalized.start, date(2026, 11, 20))
        XCTAssertEqual(normalized.end, date(2026, 11, 22).addingTimeInterval(-1))
    }

    // MARK: Reminders

    private func reminder(
        _ title: String,
        due: Date?,
        hasTime: Bool = false,
        completed: Bool = false
    ) -> ReminderItem {
        ReminderItem(
            id: "rem-\(title)",
            providerID: "test",
            reminderIdentifier: title,
            listID: "test:list",
            title: title,
            due: due,
            hasTime: hasTime,
            isCompleted: completed
        )
    }

    private func titles(_ day: TimelineDay?) -> [String] {
        (day?.entries ?? []).map(\.title)
    }

    func testRemindersJoinTheirDayBetweenAllDayAndTimedEvents() {
        let days = build(
            [
                event("Lunch", from: date(2026, 11, 20, 13), to: date(2026, 11, 20, 14)),
                event("Holiday", from: date(2026, 11, 20), to: date(2026, 11, 21).addingTimeInterval(-1), allDay: true),
                event("Standup", from: date(2026, 11, 20, 9, 30), to: date(2026, 11, 20, 9, 45)),
            ],
            reminders: [
                reminder("Call bank", due: date(2026, 11, 20, 11), hasTime: true),
                reminder("Buy milk", due: date(2026, 11, 20)),
            ]
        )
        let day = days.first { $0.date == date(2026, 11, 20) }
        XCTAssertEqual(titles(day), ["Holiday", "Buy milk", "Standup", "Call bank", "Lunch"])
        XCTAssertEqual(day?.events.map(\.title), ["Holiday", "Standup", "Lunch"])
    }

    func testAReminderAloneStillListsItsDay() {
        let days = build([], reminders: [reminder("Renew passport", due: date(2026, 12, 3))])
        XCTAssertEqual(days.map(\.date), [date(2026, 11, 11), date(2026, 12, 3)])
    }

    func testOverdueRemindersAreCarriedToToday() {
        let late = reminder("Pay rent", due: date(2026, 11, 8))
        let days = build([], reminders: [late], today: date(2026, 11, 11, 15))
        XCTAssertEqual(days.map(\.date), [date(2026, 11, 11)])
        XCTAssertTrue(days[0].isOverdue(late, now: date(2026, 11, 11, 15)))
        XCTAssertFalse(days[0].isTimed(late))
    }

    func testRemindersWithoutADateStayOffTheTimeline() {
        let days = build([], reminders: [reminder("Someday", due: nil)])
        XCTAssertEqual(days.map(\.date), [date(2026, 11, 11)])
        XCTAssertTrue(days[0].entries.isEmpty)
    }

    func testNowMarkerCountsTimedReminders() {
        let now = date(2026, 11, 11, 15)
        let days = build(
            [event("Morning", from: date(2026, 11, 11, 9), to: date(2026, 11, 11, 10))],
            reminders: [
                reminder("Anytime", due: date(2026, 11, 11)),
                reminder("Later", due: date(2026, 11, 11, 17), hasTime: true),
            ],
            today: now
        )
        XCTAssertEqual(titles(days.first), ["Anytime", "Morning", "Later"])
        XCTAssertEqual(days[0].nowIndex(at: now), 2)
    }

    func testReminderSectionsGroupByWhenTheyAreDue() {
        let now = date(2026, 11, 11, 15)
        let sections = ReminderSection.make(
            from: [
                reminder("Late", due: date(2026, 11, 9)),
                reminder("Missed call", due: date(2026, 11, 11, 10), hasTime: true),
                reminder("Tonight", due: date(2026, 11, 11, 20), hasTime: true),
                reminder("Friday", due: date(2026, 11, 13)),
                reminder("Someday", due: nil),
                reminder("Done", due: date(2026, 11, 11), completed: true),
            ],
            calendar: calendar,
            now: now
        )
        XCTAssertEqual(sections.map(\.title), ["Overdue", "Today", "Upcoming", "No Date", "Completed Today"])
        XCTAssertEqual(sections[0].items.map(\.title), ["Late", "Missed call"])
        XCTAssertEqual(sections[1].items.map(\.title), ["Tonight"])
    }
}
