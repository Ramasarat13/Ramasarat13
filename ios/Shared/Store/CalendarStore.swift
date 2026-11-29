import Foundation
import Observation

/// The app's single source of truth: which calendars and reminder lists exist,
/// which are shown, and the timeline built from their events and reminders.
/// Views read it; providers feed it. Both the iPhone and the Mac app use it.
@MainActor
@Observable
final class CalendarStore {
    private(set) var access: CalendarAccess
    private(set) var reminderAccess: CalendarAccess
    private(set) var calendars: [CalendarInfo] = []
    private(set) var reminderLists: [CalendarInfo] = []
    /// Event calendars and reminder lists together, for looking up names and colours.
    private(set) var calendarsByID: [String: CalendarInfo] = [:]
    private(set) var hiddenCalendarIDs: Set<String> = []
    /// Every loaded event, hidden calendars included.
    private(set) var events: [CalendarEvent] = []
    /// Every open reminder and those completed today, hidden lists included.
    private(set) var reminders: [ReminderItem] = []
    private(set) var days: [TimelineDay] = []
    /// Start-of-day dates that have at least one visible event or reminder.
    private(set) var daysWithEvents: Set<Date> = []
    /// Midnight at the start of the current day, as of the last build.
    private(set) var today: Date
    private(set) var hasLoaded = false
    private(set) var isDemo: Bool

    let calendar: Calendar

    @ObservationIgnored private var providers: [any CalendarProvider]
    @ObservationIgnored private(set) var range: DateInterval
    @ObservationIgnored private var loadGeneration = 0
    @ObservationIgnored private var buildGeneration = 0
    @ObservationIgnored private let defaults: UserDefaults

    private static let hiddenKey = "calendars.hidden"

    init(
        providers: [any CalendarProvider],
        isDemo: Bool = false,
        defaults: UserDefaults = .standard,
        calendar: Calendar = .autoupdatingCurrent,
        now: Date = .now
    ) {
        self.providers = providers
        self.isDemo = isDemo
        self.defaults = defaults
        self.calendar = calendar
        self.today = calendar.startOfDay(for: now)
        self.range = Self.initialRange(around: now, calendar: calendar)
        self.access = Self.combinedAccess(providers.map(\.access))
        self.reminderAccess = Self.combinedAccess(providers.map(\.reminderAccess))
        if !isDemo {
            self.hiddenCalendarIDs = Set(defaults.stringArray(forKey: Self.hiddenKey) ?? [])
        }
        attachProviders()
    }

    static func live() -> CalendarStore {
        CalendarStore(providers: [AppleCalendarProvider()])
    }

    static func demo() -> CalendarStore {
        CalendarStore(providers: [DemoCalendarProvider()], isDemo: true)
    }

    // MARK: Access

    func refreshAccess() {
        access = Self.combinedAccess(providers.map(\.access))
        reminderAccess = Self.combinedAccess(providers.map(\.reminderAccess))
    }

    /// Asks for calendars, then for reminders, the way the first-run screen promises.
    func requestAccess() async {
        for provider in providers where provider.access == .notDetermined {
            _ = await provider.requestAccess()
        }
        for provider in providers where provider.access == .granted && provider.reminderAccess == .notDetermined {
            _ = await provider.requestReminderAccess()
        }
        refreshAccess()
        await reload()
    }

    func requestReminderAccess() async {
        for provider in providers where provider.reminderAccess == .notDetermined {
            _ = await provider.requestReminderAccess()
        }
        refreshAccess()
        await reload()
    }

    /// Swaps the real calendars for sample data, for trying the app without granting access.
    func useSampleData() {
        providers = [DemoCalendarProvider()]
        isDemo = true
        hiddenCalendarIDs = []
        resetTimeline()
        attachProviders()
        refreshAccess()
    }

    func useAppleCalendar() {
        providers = [AppleCalendarProvider()]
        isDemo = false
        hiddenCalendarIDs = Set(defaults.stringArray(forKey: Self.hiddenKey) ?? [])
        resetTimeline()
        attachProviders()
        refreshAccess()
    }

    // MARK: Loading

    func reload() async {
        refreshAccess()
        guard access == .granted else { return }
        loadGeneration += 1
        let generation = loadGeneration
        let range = self.range
        do {
            var loadedCalendars: [CalendarInfo] = []
            var loadedEvents: [CalendarEvent] = []
            for provider in providers where provider.access == .granted {
                loadedCalendars += try await provider.calendars()
                loadedEvents += try await provider.events(in: range)
            }

            var loadedLists: [CalendarInfo] = []
            var loadedReminders: [ReminderItem] = []
            for provider in providers where provider.reminderAccess == .granted {
                // Reminders join the timeline when they can; a failure here must not hide events.
                do {
                    loadedLists += try await provider.reminderLists()
                    loadedReminders += try await provider.reminders()
                } catch {}
            }

            // A newer reload started while this one was waiting; let it win.
            guard generation == loadGeneration else { return }
            calendars = Self.sorted(loadedCalendars)
            reminderLists = Self.sorted(loadedLists)
            calendarsByID = Dictionary(
                (calendars + reminderLists).map { ($0.id, $0) },
                uniquingKeysWith: { first, _ in first }
            )
            events = loadedEvents
            reminders = loadedReminders
            await rebuild()
        } catch {
            // Keep showing what was already loaded; the next change notification retries.
            hasLoaded = true
        }
    }

    /// Adds three more months of history above the current timeline.
    func loadEarlier() async {
        let start = calendar.date(byAdding: .month, value: -3, to: range.start) ?? range.start
        range = DateInterval(start: start, end: range.end)
        await reload()
    }

    /// Widens the loaded range so it covers the given day, for views that jump to any date.
    func ensureLoaded(_ date: Date) async {
        let day = calendar.startOfDay(for: date)
        guard day < range.start || day >= range.end else { return }
        let monthStart = calendar.dateInterval(of: .month, for: day)?.start ?? day
        let monthsLater = calendar.date(byAdding: .month, value: 2, to: monthStart) ?? range.end
        range = DateInterval(start: min(range.start, monthStart), end: max(range.end, monthsLater))
        await reload()
    }

    private func rebuild() async {
        buildGeneration += 1
        let generation = buildGeneration
        let events = visibleEvents
        let reminders = visibleReminders
        let calendar = self.calendar
        let range = self.range
        let now = Date.now
        let built = await Task.detached(priority: .userInitiated) {
            TimelineBuilder.days(from: events, reminders: reminders, calendar: calendar, today: now, range: range)
        }.value
        guard generation == buildGeneration else { return }
        today = calendar.startOfDay(for: now)
        days = built
        daysWithEvents = Set(built.lazy.filter { !$0.isEmpty }.map(\.date))
        hasLoaded = true
    }

    private func resetTimeline() {
        loadGeneration += 1
        buildGeneration += 1
        calendars = []
        reminderLists = []
        calendarsByID = [:]
        events = []
        reminders = []
        days = []
        daysWithEvents = []
        hasLoaded = false
    }

    private func attachProviders() {
        for provider in providers {
            provider.onChange = { [weak self] in
                Task { @MainActor [weak self] in
                    await self?.reload()
                }
            }
        }
    }

    // MARK: Looking things up

    var visibleEvents: [CalendarEvent] {
        hiddenCalendarIDs.isEmpty ? events : events.filter { !hiddenCalendarIDs.contains($0.calendarID) }
    }

    var visibleReminders: [ReminderItem] {
        hiddenCalendarIDs.isEmpty ? reminders : reminders.filter { !hiddenCalendarIDs.contains($0.listID) }
    }

    /// Everything on one day, whether or not the timeline lists that day.
    func timelineDay(for date: Date) -> TimelineDay {
        let start = calendar.startOfDay(for: date)
        let end = calendar.date(byAdding: .day, value: 1, to: start).map { calendar.startOfDay(for: $0) }
            ?? start.addingTimeInterval(86_400)
        let overlapping = visibleEvents.filter { $0.start < end && ($0.end > start || $0.start >= start) }
        let built = TimelineBuilder.days(
            from: overlapping,
            reminders: visibleReminders,
            calendar: calendar,
            today: today,
            range: DateInterval(start: start, end: end)
        )
        return built.first { $0.date == start } ?? TimelineDay(date: start, end: end, events: [])
    }

    func entry(withID id: String) -> TimelineEntry? {
        if let event = events.first(where: { $0.id == id }) { return .event(event) }
        if let reminder = reminders.first(where: { $0.id == id }) { return .reminder(reminder) }
        return nil
    }

    /// Visible open reminders, grouped Overdue, Today, Upcoming, No Date, Completed Today.
    func reminderSections(now: Date = .now) -> [ReminderSection] {
        ReminderSection.make(from: visibleReminders, calendar: calendar, now: now)
    }

    // MARK: Calendars

    var calendarGroups: [CalendarGroup] { Self.groups(of: calendars) }

    var reminderListGroups: [CalendarGroup] { Self.groups(of: reminderLists) }

    var editableCalendars: [CalendarInfo] {
        calendars.filter(\.isEditable)
    }

    var editableReminderLists: [CalendarInfo] {
        reminderLists.filter(\.isEditable)
    }

    func isVisible(_ calendarID: String) -> Bool {
        !hiddenCalendarIDs.contains(calendarID)
    }

    func setVisible(_ visible: Bool, calendarID: String) {
        if visible {
            hiddenCalendarIDs.remove(calendarID)
        } else {
            hiddenCalendarIDs.insert(calendarID)
        }
        visibilityChanged()
    }

    func setAllVisible(_ visible: Bool) {
        hiddenCalendarIDs = visible ? [] : Set((calendars + reminderLists).map(\.id))
        visibilityChanged()
    }

    private func visibilityChanged() {
        if !isDemo {
            defaults.set(Array(hiddenCalendarIDs).sorted(), forKey: Self.hiddenKey)
        }
        Task { await rebuild() }
    }

    // MARK: Events

    /// A new event on the given day at 9:00, or in the next full hour when the day is today.
    func newDraft(on day: Date? = nil, now: Date = .now) throws -> EventDraft {
        let target = calendar.startOfDay(for: day ?? now)
        let start: Date
        if calendar.isDate(target, inSameDayAs: now) {
            start = calendar.dateInterval(of: .hour, for: now)?.end ?? now
        } else {
            start = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: target) ?? target
        }
        return try newDraft(at: start)
    }

    /// A new hour-long event starting exactly at `start`, as when a time slot is picked.
    func newDraft(at start: Date) throws -> EventDraft {
        guard let calendarID = defaultCalendarID() else { throw CalendarError.noEditableCalendar }
        return EventDraft(calendarID: calendarID, start: start, end: start.addingTimeInterval(3600))
    }

    private func defaultCalendarID() -> String? {
        let editable = editableCalendars
        for provider in providers {
            if let id = provider.defaultCalendarID(), editable.contains(where: { $0.id == id }) {
                return id
            }
        }
        return (editable.first { isVisible($0.id) } ?? editable.first)?.id
    }

    func save(_ draft: EventDraft, span: EditSpan = .thisEvent) async throws {
        let draft = draft.normalized(calendar: calendar)
        guard
            let target = calendarsByID[draft.calendarID],
            let provider = provider(target.providerID)
        else {
            throw CalendarError.calendarNotFound
        }

        if let existing = draft.existing, existing.providerID != target.providerID {
            // Moving between accounts of different providers: create the copy, then remove the original.
            var copy = draft
            copy.existing = nil
            try await provider.save(copy, span: .thisEvent)
            try await self.provider(existing.providerID)?.delete(existing, span: span)
        } else {
            try await provider.save(draft, span: span)
        }
        await reload()
    }

    func delete(_ event: CalendarEvent, span: EditSpan = .thisEvent) async throws {
        guard let provider = provider(event.providerID) else { throw CalendarError.eventNotFound }
        try await provider.delete(event, span: span)
        await reload()
    }

    // MARK: Reminders

    /// A new reminder draft, asking for access to Reminders first if it hasn't been asked yet.
    func prepareReminderDraft(on date: Date? = nil, hasTime: Bool = false) async throws -> ReminderDraft {
        if reminderAccess == .notDetermined {
            await requestReminderAccess()
        }
        guard reminderAccess == .granted else { throw CalendarError.remindersNotAllowed }
        return try newReminderDraft(on: date, hasTime: hasTime)
    }

    /// A reminder due on the given day (today by default). With `hasTime` it is due
    /// exactly at `date`; without, the time shown when one is added is 9:00, or the
    /// next full hour today.
    func newReminderDraft(on date: Date? = nil, hasTime: Bool = false, now: Date = .now) throws -> ReminderDraft {
        guard let listID = defaultReminderListID() else { throw CalendarError.noReminderList }
        let due: Date
        if let date, hasTime {
            due = date
        } else {
            let day = calendar.startOfDay(for: date ?? now)
            if calendar.isDate(day, inSameDayAs: now) {
                let nextHour = calendar.dateInterval(of: .hour, for: now)?.end ?? now
                due = calendar.isDate(nextHour, inSameDayAs: day) ? nextHour : day
            } else {
                due = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day
            }
        }
        return ReminderDraft(listID: listID, due: due, hasDueDate: true, hasTime: hasTime)
    }

    private func defaultReminderListID() -> String? {
        let editable = editableReminderLists
        for provider in providers {
            if let id = provider.defaultReminderListID(), editable.contains(where: { $0.id == id }) {
                return id
            }
        }
        return (editable.first { isVisible($0.id) } ?? editable.first)?.id
    }

    func save(_ draft: ReminderDraft) async throws {
        guard
            let list = calendarsByID[draft.listID],
            let provider = provider(list.providerID)
        else {
            throw CalendarError.calendarNotFound
        }
        try await provider.save(draft)
        await reload()
    }

    func setCompleted(_ reminder: ReminderItem, _ completed: Bool) async throws {
        guard let provider = provider(reminder.providerID) else { throw CalendarError.reminderNotFound }
        // Tick it on screen straight away; the provider catches up a moment later.
        if let index = reminders.firstIndex(where: { $0.id == reminder.id }) {
            reminders[index].isCompleted = completed
            reminders[index].completionDate = completed ? .now : nil
            await rebuild()
        }
        do {
            try await provider.setCompleted(reminder, completed: completed)
        } catch {
            await reload()
            throw error
        }
        await reload()
    }

    func delete(_ reminder: ReminderItem) async throws {
        guard let provider = provider(reminder.providerID) else { throw CalendarError.reminderNotFound }
        try await provider.delete(reminder)
        await reload()
    }

    private func provider(_ id: String) -> (any CalendarProvider)? {
        providers.first { $0.id == id }
    }

    // MARK: Helpers

    private static func combinedAccess(_ all: [CalendarAccess]) -> CalendarAccess {
        if all.contains(.granted) { return .granted }
        return all.first ?? .notDetermined
    }

    private static func sorted(_ calendars: [CalendarInfo]) -> [CalendarInfo] {
        calendars.sorted {
            if $0.accountName != $1.accountName {
                return $0.accountName.localizedStandardCompare($1.accountName) == .orderedAscending
            }
            return $0.title.localizedStandardCompare($1.title) == .orderedAscending
        }
    }

    private static func groups(of calendars: [CalendarInfo]) -> [CalendarGroup] {
        Dictionary(grouping: calendars) { "\($0.providerID)|\($0.accountName)" }
            .map { key, members in
                CalendarGroup(id: key, name: members.first?.accountName ?? "", calendars: members)
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// From today to two years ahead. The timeline opens on today as its first row,
    /// so it never has to jump into the middle of a long list; `loadEarlier()` adds the past.
    private static func initialRange(around now: Date, calendar: Calendar) -> DateInterval {
        let start = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .month, value: 24, to: start) ?? start.addingTimeInterval(86_400 * 730)
        return DateInterval(start: start, end: end)
    }
}
