import Foundation

/// One row of the timeline: a calendar day and everything on it.
struct TimelineDay: Identifiable, Hashable, Sendable {
    /// Midnight at the start of the day.
    let date: Date
    /// Midnight at the start of the next day.
    let end: Date
    /// All-day events first, then by start time.
    let events: [CalendarEvent]
    /// Reminders due this day, plus overdue ones when the day is today.
    let reminders: [ReminderItem]
    /// Events and reminders in display order: all-day events, then reminders
    /// without a time, then everything with a time.
    let entries: [TimelineEntry]

    var id: Date { date }

    init(date: Date, end: Date, events: [CalendarEvent], reminders: [ReminderItem] = []) {
        self.date = date
        self.end = end
        self.reminders = reminders

        let sorted = (events.map(TimelineEntry.event) + reminders.map(TimelineEntry.reminder)).sorted { lhs, rhs in
            let left = Self.sortKey(for: lhs, date: date, end: end)
            let right = Self.sortKey(for: rhs, date: date, end: end)
            if left.group != right.group { return left.group < right.group }
            if left.time != right.time { return left.time < right.time }
            if left.kind != right.kind { return left.kind < right.kind }
            if left.title != right.title { return left.title < right.title }
            return lhs.id < rhs.id
        }
        self.entries = sorted
        self.events = sorted.compactMap { entry in
            if case .event(let event) = entry { return event }
            return nil
        }
    }

    private static func sortKey(
        for entry: TimelineEntry,
        date: Date,
        end: Date
    ) -> (group: Int, time: Date, kind: Int, title: String) {
        switch entry {
        case .event(let event):
            let coversDay = event.isAllDay || (event.start <= date && event.end >= end && event.end > event.start)
            return (coversDay ? 0 : 2, event.start, 0, event.title)
        case .reminder(let reminder):
            let due = reminder.due ?? date
            let timed = reminder.hasTime && due >= date && due < end
            return (timed ? 2 : 1, due, 1, reminder.title)
        }
    }

    var isEmpty: Bool { entries.isEmpty }

    /// How an event sits inside this day. Events longer than a day show up on
    /// every day they cover, so the same event can be placed differently per day.
    enum Placement: Equatable {
        /// An all-day event, or a timed event that covers the whole day.
        case allDay
        /// Starts and ends within the day.
        case within
        /// Starts today and runs past midnight.
        case startsToday
        /// Began on an earlier day and ends today.
        case endsToday
    }

    func placement(of event: CalendarEvent) -> Placement {
        if event.isAllDay { return .allDay }
        let startsBefore = event.start < date
        let endsAfter = event.end > end
        if (startsBefore || event.start == date) && (endsAfter || event.end == end) && event.end > event.start {
            return .allDay
        }
        if startsBefore { return .endsToday }
        if endsAfter { return .startsToday }
        return .within
    }

    /// True when the reminder is due at a time within this day, so it has a place on an hour grid.
    func isTimed(_ reminder: ReminderItem) -> Bool {
        guard reminder.hasTime, let due = reminder.due else { return false }
        return due >= date && due < end
    }

    /// True for entries that sit at a time of day rather than across the whole day.
    func isTimed(_ entry: TimelineEntry) -> Bool {
        switch entry {
        case .event(let event): placement(of: event) != .allDay
        case .reminder(let reminder): isTimed(reminder)
        }
    }

    /// An open reminder whose day or time has passed.
    func isOverdue(_ reminder: ReminderItem, now: Date) -> Bool {
        guard !reminder.isCompleted, let due = reminder.due else { return false }
        if due < date { return true }
        return reminder.hasTime && due < now
    }

    /// Where the "now" marker goes in today's list: after everything that has
    /// already started, before the first timed entry still to come.
    func nowIndex(at now: Date) -> Int {
        entries.firstIndex { entry in
            switch entry {
            case .event(let event):
                let placement = placement(of: event)
                return placement != .allDay && placement != .endsToday && event.start > now
            case .reminder(let reminder):
                guard isTimed(reminder), let due = reminder.due else { return false }
                return due > now
            }
        } ?? entries.count
    }
}

enum TimelineBuilder {
    /// Groups events and reminders into days. Only days with something on them are
    /// listed, plus today. Reminders without a date stay off the timeline; overdue
    /// ones are carried to today so they can't be missed.
    static func days(
        from events: [CalendarEvent],
        reminders: [ReminderItem] = [],
        calendar: Calendar,
        today: Date,
        range: DateInterval
    ) -> [TimelineDay] {
        var eventBuckets: [Date: [CalendarEvent]] = [:]
        var reminderBuckets: [Date: [ReminderItem]] = [:]
        let lastInstantInRange = range.end.addingTimeInterval(-1)

        for event in events {
            // An event that ends exactly at midnight belongs to the day before.
            let lastInstant = event.end > event.start ? event.end.addingTimeInterval(-1) : event.start
            var day = calendar.startOfDay(for: max(event.start, range.start))
            let lastDay = calendar.startOfDay(for: min(lastInstant, lastInstantInRange))
            while day <= lastDay {
                eventBuckets[day, default: []].append(event)
                guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
                day = calendar.startOfDay(for: next)
            }
        }

        let todayStart = calendar.startOfDay(for: today)
        for reminder in reminders {
            guard let due = reminder.due else { continue }
            let day = max(calendar.startOfDay(for: due), todayStart)
            guard day >= range.start, day < range.end else { continue }
            reminderBuckets[day, default: []].append(reminder)
        }

        var dates = Set(eventBuckets.keys).union(reminderBuckets.keys)
        if range.contains(todayStart) {
            dates.insert(todayStart)
        }

        return dates.sorted().map { date in
            let end = calendar.date(byAdding: .day, value: 1, to: date).map { calendar.startOfDay(for: $0) }
                ?? date.addingTimeInterval(86_400)
            return TimelineDay(
                date: date,
                end: end,
                events: eventBuckets[date] ?? [],
                reminders: reminderBuckets[date] ?? []
            )
        }
    }
}

/// Open reminders grouped the way a list of them reads best.
struct ReminderSection: Identifiable, Hashable {
    let id: String
    let title: String
    let items: [ReminderItem]
    var isOverdue = false

    static func make(from reminders: [ReminderItem], calendar: Calendar, now: Date) -> [ReminderSection] {
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? today.addingTimeInterval(86_400)

        func ordered(_ items: [ReminderItem]) -> [ReminderItem] {
            items.sorted { lhs, rhs in
                let left = lhs.due ?? .distantFuture
                let right = rhs.due ?? .distantFuture
                if left != right { return left < right }
                if lhs.priority != rhs.priority { return lhs.priority.rawValue > rhs.priority.rawValue }
                return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
            }
        }

        let open = reminders.filter { !$0.isCompleted }
        let overdue = open.filter { reminder in
            guard let due = reminder.due else { return false }
            return due < today || (reminder.hasTime && due < now)
        }
        let overdueIDs = Set(overdue.map(\.id))
        let dueToday = open.filter { reminder in
            guard let due = reminder.due, !overdueIDs.contains(reminder.id) else { return false }
            return due >= today && due < tomorrow
        }
        let upcoming = open.filter { ($0.due ?? .distantPast) >= tomorrow }
        let someday = open.filter { $0.due == nil }
        let done = reminders.filter(\.isCompleted)

        return [
            ReminderSection(id: "overdue", title: "Overdue", items: ordered(overdue), isOverdue: true),
            ReminderSection(id: "today", title: "Today", items: ordered(dueToday)),
            ReminderSection(id: "upcoming", title: "Upcoming", items: ordered(upcoming)),
            ReminderSection(id: "someday", title: "No Date", items: ordered(someday)),
            ReminderSection(id: "done", title: "Completed Today", items: ordered(done)),
        ]
        .filter { !$0.items.isEmpty }
    }
}
