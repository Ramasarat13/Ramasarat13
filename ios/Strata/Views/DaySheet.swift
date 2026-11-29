import SwiftUI

/// A day hour by hour, opened from a day's heading on the timeline. Tapping an
/// empty slot asks whether to add an event or a reminder at that time.
struct DaySheet: View {
    @Environment(CalendarStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var date: Date
    @State private var route: SheetRoute?
    @State private var errorMessage: String?

    init(date: Date) {
        _date = State(initialValue: date)
    }

    private var isToday: Bool { store.calendar.isDate(date, inSameDayAs: .now) }

    var body: some View {
        NavigationStack {
            SwiftUI.TimelineView(.everyMinute) { context in
                DayGridView(
                    day: store.timelineDay(for: date),
                    calendars: store.calendarsByID,
                    now: context.date,
                    hourHeight: 60,
                    onOpen: { route = .open($0) },
                    onToggleReminder: { reminder in
                        Task { try? await store.setCompleted(reminder, !reminder.isCompleted) }
                    },
                    onCreate: { kind, slot, hasTime in create(kind, at: slot, hasTime: hasTime) }
                )
            }
            .navigationTitle(date.formatted(.dateTime.weekday(.wide).day().month(.wide)))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    if !isToday {
                        Button("Today") { date = store.today }
                    }
                    Button {
                        shift(by: -1)
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    .accessibilityLabel("Previous Day")
                    Button {
                        shift(by: 1)
                    } label: {
                        Image(systemName: "chevron.right")
                    }
                    .accessibilityLabel("Next Day")
                }
            }
        }
        .task(id: date) { await store.ensureLoaded(date) }
        .sheet(item: $route) { SheetContent(route: $0) }
        .errorAlert($errorMessage)
    }

    private func shift(by days: Int) {
        date = store.calendar.date(byAdding: .day, value: days, to: date) ?? date
    }

    private func create(_ kind: NewItemKind, at slot: Date, hasTime: Bool) {
        Task {
            do {
                route = try await store.newItemRoute(kind, at: slot, hasTime: hasTime)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

#Preview("Day") {
    let store = CalendarStore.demo()
    return DaySheet(date: .now)
        .environment(store)
        .task { await store.reload() }
}
