import XCTest
@testable import Strata

@MainActor
final class CalendarStoreTests: XCTestCase {
    private func makeStore() async -> CalendarStore {
        let store = CalendarStore(providers: [DemoCalendarProvider()], isDemo: true)
        await store.reload()
        return store
    }

    func testLoadsCalendarsFromSeveralAccounts() async {
        let store = await makeStore()
        XCTAssertEqual(store.access, .granted)
        XCTAssertEqual(store.calendars.count, 4)
        XCTAssertGreaterThan(store.calendarGroups.count, 1)
        XCTAssertTrue(store.days.contains { $0.date == store.today })
        XCTAssertGreaterThan(store.days.count, 30)
    }

    func testOpensOnTodayAndLoadsEarlierEventsOnRequest() async throws {
        let store = await makeStore()
        XCTAssertEqual(store.days.first?.date, store.today)
        await store.loadEarlier()
        XCTAssertLessThan(try XCTUnwrap(store.days.first?.date), store.today)
        XCTAssertTrue(store.days.contains { $0.date == store.today })
    }

    func testHidingACalendarRemovesItsEvents() async throws {
        let store = await makeStore()
        XCTAssertTrue(store.days.contains { $0.events.contains { $0.calendarID == "demo:work" } })
        store.setVisible(false, calendarID: "demo:work")
        try await waitUntil { !store.days.contains { $0.events.contains { $0.calendarID == "demo:work" } } }
        XCTAssertTrue(store.days.contains { $0.events.contains { $0.calendarID == "demo:personal" } })
    }

    func testAddEditAndDeleteAnEvent() async throws {
        let store = await makeStore()
        var draft = try store.newDraft(on: store.calendar.date(byAdding: .day, value: 200, to: store.today))
        draft.title = "Offsite"
        draft.location = "Goa"
        try await store.save(draft)

        func offsite() -> CalendarEvent? {
            store.days.flatMap(\.events).first { $0.title.hasPrefix("Offsite") }
        }
        let saved = try XCTUnwrap(offsite())
        XCTAssertEqual(saved.location, "Goa")
        XCTAssertEqual(store.calendar.component(.hour, from: saved.start), 9)

        var edit = EventDraft(editing: saved)
        edit.title = "Offsite (moved)"
        edit.calendarID = "demo:work"
        try await store.save(edit)
        let edited = try XCTUnwrap(offsite())
        XCTAssertEqual(edited.title, "Offsite (moved)")
        XCTAssertEqual(edited.calendarID, "demo:work")
        XCTAssertEqual(store.days.flatMap(\.events).filter { $0.title.hasPrefix("Offsite") }.count, 1)

        try await store.delete(edited)
        XCTAssertNil(offsite())
    }

    func testNewEventsAvoidReadOnlyCalendars() async throws {
        let store = await makeStore()
        let draft = try store.newDraft()
        XCTAssertEqual(store.calendarsByID[draft.calendarID]?.isEditable, true)
    }

    func testLoadsReminderListsAndPlacesRemindersOnTheTimeline() async throws {
        let store = await makeStore()
        XCTAssertEqual(store.reminderAccess, .granted)
        XCTAssertEqual(store.reminderLists.count, 2)
        XCTAssertTrue(store.reminderLists.allSatisfy { $0.kind == .reminders })
        let today = try XCTUnwrap(store.days.first { $0.date == store.today })
        let titles = today.reminders.map(\.title)
        XCTAssertTrue(titles.contains("Renew passport"), "Overdue reminders are carried to today")
        XCTAssertTrue(titles.contains("Pick up dry cleaning"))
        XCTAssertFalse(store.days.flatMap(\.reminders).contains { $0.title == "Read Designing Interfaces" })
    }

    func testAddCompleteAndDeleteAReminder() async throws {
        let store = await makeStore()
        let slot = try XCTUnwrap(store.calendar.date(bySettingHour: 16, minute: 30, second: 0, of: store.today))
        var draft = try await store.prepareReminderDraft(on: slot, hasTime: true)
        XCTAssertEqual(draft.due, slot)
        draft.title = "Pay rent"
        try await store.save(draft)

        func rent() -> ReminderItem? { store.reminders.first { $0.title == "Pay rent" } }
        let saved = try XCTUnwrap(rent())
        XCTAssertTrue(saved.hasTime)
        XCTAssertTrue(store.timelineDay(for: slot).reminders.contains(saved))

        try await store.setCompleted(saved, true)
        XCTAssertEqual(rent()?.isCompleted, true)

        try await store.delete(try XCTUnwrap(rent()))
        XCTAssertNil(rent())
    }

    func testANewReminderWithoutATimeIsDueToday() async throws {
        let store = await makeStore()
        let draft = try store.newReminderDraft()
        XCTAssertTrue(draft.hasDueDate)
        XCTAssertFalse(draft.hasTime)
        XCTAssertTrue(store.calendar.isDate(draft.due, inSameDayAs: .now))
        XCTAssertEqual(store.calendarsByID[draft.listID]?.kind, .reminders)
    }

    func testANewEventFromATimeSlotStartsThere() async throws {
        let store = await makeStore()
        let slot = try XCTUnwrap(store.calendar.date(bySettingHour: 14, minute: 30, second: 0, of: store.today))
        let draft = try store.newDraft(at: slot)
        XCTAssertEqual(draft.start, slot)
        XCTAssertEqual(draft.end, slot.addingTimeInterval(3600))
    }

    func testTimelineDayCoversAnyDate() async throws {
        let store = await makeStore()
        let farAway = try XCTUnwrap(store.calendar.date(byAdding: .year, value: 5, to: store.today))
        let day = store.timelineDay(for: farAway)
        XCTAssertEqual(day.date, store.calendar.startOfDay(for: farAway))
        XCTAssertTrue(day.entries.isEmpty)
    }

    private func waitUntil(_ condition: @MainActor () -> Bool) async throws {
        for _ in 0..<200 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("Condition was not met in time")
    }
}
