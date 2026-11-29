import Foundation

/// A timed entry placed on a day's hour grid.
struct DayLayoutItem: Identifiable, Hashable {
    let entry: TimelineEntry
    /// Minutes after midnight, wall-clock.
    let startMinute: Int
    let endMinute: Int
    /// Which side-by-side column the entry takes when it overlaps others, and how
    /// many columns its group of overlapping entries needs.
    var column = 0
    var columns = 1

    var id: String { entry.id }
}

enum DayLayout {
    static let minutesInDay = 24 * 60
    /// Short events still get enough height to be read and clicked.
    static let minimumMinutes = 20
    /// A reminder with a time is drawn as a chip of this length.
    static let reminderMinutes = 30

    /// The day's timed entries, placed so overlapping ones sit side by side.
    static func items(for day: TimelineDay, calendar: Calendar) -> [DayLayoutItem] {
        var placed: [DayLayoutItem] = []
        for entry in day.entries {
            switch entry {
            case .event(let event):
                guard day.placement(of: event) != .allDay else { continue }
                let start = minute(of: max(event.start, day.date), in: day, calendar: calendar)
                let end = minute(of: min(event.end, day.end), in: day, calendar: calendar)
                let clampedStart = min(start, minutesInDay - minimumMinutes)
                placed.append(
                    DayLayoutItem(
                        entry: entry,
                        startMinute: clampedStart,
                        endMinute: min(max(end, clampedStart + minimumMinutes), minutesInDay)
                    )
                )
            case .reminder(let reminder):
                guard day.isTimed(reminder), let due = reminder.due else { continue }
                let start = min(minute(of: due, in: day, calendar: calendar), minutesInDay - reminderMinutes)
                placed.append(DayLayoutItem(entry: entry, startMinute: start, endMinute: start + reminderMinutes))
            }
        }
        return assignColumns(placed)
    }

    /// Minutes after the day's midnight on the wall clock; the next midnight is 24:00.
    static func minute(of date: Date, in day: TimelineDay, calendar: Calendar) -> Int {
        if date >= day.end { return minutesInDay }
        if date <= day.date { return 0 }
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    /// Greedy interval colouring: each entry takes the first column that is free when
    /// it starts, and every entry in a run of overlaps shares that run's column count.
    static func assignColumns(_ items: [DayLayoutItem]) -> [DayLayoutItem] {
        let sorted = items.sorted { lhs, rhs in
            if lhs.startMinute != rhs.startMinute { return lhs.startMinute < rhs.startMinute }
            if lhs.endMinute != rhs.endMinute { return lhs.endMinute > rhs.endMinute }
            return lhs.id < rhs.id
        }

        var result: [DayLayoutItem] = []
        var group: [DayLayoutItem] = []
        var columnEnds: [Int] = []
        var groupEnd = Int.min

        func closeGroup() {
            let count = max(columnEnds.count, 1)
            for var item in group {
                item.columns = count
                result.append(item)
            }
            group.removeAll()
            columnEnds.removeAll()
        }

        for var item in sorted {
            if item.startMinute >= groupEnd, !group.isEmpty {
                closeGroup()
                groupEnd = Int.min
            }
            if let free = columnEnds.firstIndex(where: { $0 <= item.startMinute }) {
                item.column = free
                columnEnds[free] = item.endMinute
            } else {
                item.column = columnEnds.count
                columnEnds.append(item.endMinute)
            }
            groupEnd = max(groupEnd, item.endMinute)
            group.append(item)
        }
        closeGroup()
        return result
    }
}
