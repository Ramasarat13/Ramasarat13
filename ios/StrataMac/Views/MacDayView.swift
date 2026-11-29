import SwiftUI

/// One day hour by hour. Click an empty slot to choose between a new event and a
/// new reminder (then E or R). ← → change the day, ↑ ↓ move between items.
struct MacDayView: View {
    @Environment(CalendarStore.self) private var store
    @Environment(MacAppModel.self) private var model

    @FocusState private var focused: Bool

    var body: some View {
        SwiftUI.TimelineView(.everyMinute) { context in
            DayGridView(
                day: store.timelineDay(for: model.focusedDay),
                calendars: store.calendarsByID,
                now: context.date,
                selectedID: model.selectedID,
                hourHeight: 52,
                onOpen: { model.select($0) },
                onActivate: { model.edit($0) },
                onToggleReminder: { model.toggle($0) },
                onCreate: { kind, date, hasTime in model.create(kind, at: date, hasTime: hasTime) }
            )
        }
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(.leftArrow) {
            model.previousDay()
            return .handled
        }
        .onKeyPress(.rightArrow) {
            model.nextDay()
            return .handled
        }
        .onKeyPress(.upArrow) {
            model.selectPrevious()
            return .handled
        }
        .onKeyPress(.downArrow) {
            model.selectNext()
            return .handled
        }
        .onKeyPress(.return) {
            guard model.selectedEntry != nil else { return .ignored }
            model.editSelection()
            return .handled
        }
        .onKeyPress(.space) {
            guard model.selectedEntry != nil else { return .ignored }
            model.spaceAction()
            return .handled
        }
        .onKeyPress(.delete) {
            guard model.selectedEntry != nil else { return .ignored }
            model.deleteSelection()
            return .handled
        }
        .onKeyPress(.escape) {
            guard model.selectedID != nil else { return .ignored }
            model.clearSelection()
            return .handled
        }
        .onChange(of: model.selectedID) { _, _ in focused = true }
        .onChange(of: model.focusedDay) { _, _ in focused = true }
        .task(id: model.focusedDay) { await store.ensureLoaded(model.focusedDay) }
        .task {
            try? await Task.sleep(for: .milliseconds(150))
            focused = true
        }
    }
}

/// Every open reminder, grouped Overdue, Today, Upcoming and No Date.
struct MacRemindersView: View {
    @Environment(CalendarStore.self) private var store
    @Environment(MacAppModel.self) private var model

    @FocusState private var focused: Bool

    var body: some View {
        let sections = store.reminderSections()
        Group {
            if store.reminderAccess != .granted {
                ContentUnavailableView {
                    Label("Reminders Are Off", systemImage: "checklist")
                } description: {
                    Text("Allow Strata to read your reminders to see them here and on the timeline.")
                } actions: {
                    Button("Allow Access to Reminders") {
                        Task { await store.requestReminderAccess() }
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else if sections.isEmpty {
                ContentUnavailableView {
                    Label("All Done", systemImage: "checkmark.circle")
                } description: {
                    Text("No open reminders. Press \(Shortcuts.newReminder.caps.joined()) to add one.")
                }
            } else {
                list(sections)
            }
        }
    }

    private func list(_ sections: [ReminderSection]) -> some View {
        List(selection: Binding<String?>(get: { model.selectedID }, set: { model.selectedID = $0 })) {
            ForEach(sections) { section in
                Section {
                    ForEach(section.items) { reminder in
                        MacReminderRow(reminder: reminder, isOverdue: section.isOverdue)
                            .tag(reminder.id)
                    }
                } header: {
                    Text(section.title)
                        .foregroundStyle(section.isOverdue ? Color.live : Color.secondary)
                }
            }
        }
        .listStyle(.inset)
        .contextMenu(forSelectionType: String.self) { ids in
            if let reminder = reminder(in: ids) {
                Button(reminder.isCompleted ? "Mark as Not Completed" : "Mark as Completed") { model.toggle(reminder) }
                Button("Edit…") { model.edit(.reminder(reminder)) }
                Divider()
                Button("Delete…") { model.requestDelete(.reminder(reminder)) }
            }
        } primaryAction: { ids in
            if let id = ids.first, let entry = store.entry(withID: id) {
                model.edit(entry)
            }
        }
        .onKeyPress(.space) {
            guard model.selectedEntry != nil else { return .ignored }
            model.spaceAction()
            return .handled
        }
        .onDeleteCommand { model.deleteSelection() }
        .focused($focused)
        .task {
            try? await Task.sleep(for: .milliseconds(150))
            focused = true
        }
    }
}

extension MacRemindersView {
    private func reminder(in ids: Set<String>) -> ReminderItem? {
        guard let id = ids.first, case .reminder(let reminder) = store.entry(withID: id) else { return nil }
        return reminder
    }
}

private struct MacReminderRow: View {
    @Environment(CalendarStore.self) private var store
    @Environment(MacAppModel.self) private var model

    let reminder: ReminderItem
    let isOverdue: Bool

    private var list: CalendarInfo? { store.calendarsByID[reminder.listID] }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            ReminderCheckbox(isCompleted: reminder.isCompleted, color: (list?.color ?? .gray).color, size: 16) {
                model.toggle(reminder)
            }
            .padding(.top, 1)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    if reminder.priority != .none {
                        Text(reminder.priority.marks)
                            .foregroundStyle(Color.live)
                            .fontWeight(.semibold)
                    }
                    Text(reminder.displayTitle)
                        .strikethrough(reminder.isCompleted)
                        .foregroundStyle(reminder.isCompleted ? Color.secondary : Color.primary)
                }
                .font(.body)
                if let detail {
                    Text(detail)
                        .font(.callout)
                        .foregroundStyle(isOverdue ? Color.live : Color.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            if let list {
                Text(list.title)
                    .font(.caption)
                    .foregroundStyle(list.color.color)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("reminder-\(reminder.displayTitle)")
    }

    private var detail: String? {
        var parts: [String] = []
        if let due = reminder.due {
            parts.append(
                reminder.hasTime
                    ? due.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute())
                    : due.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
            )
        }
        if let notes = reminder.notes {
            parts.append(notes)
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
