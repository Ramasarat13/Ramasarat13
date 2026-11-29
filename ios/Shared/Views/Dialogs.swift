import SwiftUI

extension View {
    /// Asks before deleting, offering "this one" or "all future" for repeating events.
    func deleteEventDialog(
        _ event: Binding<CalendarEvent?>,
        onDelete: @escaping (CalendarEvent, EditSpan) -> Void
    ) -> some View {
        deleteEntryDialog(
            Binding(
                get: { event.wrappedValue.map(TimelineEntry.event) },
                set: { if $0 == nil { event.wrappedValue = nil } }
            ),
            onDelete: { entry, span in
                if case .event(let target) = entry { onDelete(target, span) }
            }
        )
    }

    /// Asks before deleting an event or a reminder. Repeating events offer
    /// "this one" or "all future".
    func deleteEntryDialog(
        _ entry: Binding<TimelineEntry?>,
        onDelete: @escaping (TimelineEntry, EditSpan) -> Void
    ) -> some View {
        confirmationDialog(
            entry.wrappedValue.map { "Delete “\($0.title)”?" } ?? "Delete?",
            isPresented: Binding(
                get: { entry.wrappedValue != nil },
                set: { if !$0 { entry.wrappedValue = nil } }
            ),
            titleVisibility: .visible,
            presenting: entry.wrappedValue
        ) { target in
            if target.isRecurringEvent {
                Button("Delete This Event Only", role: .destructive) { onDelete(target, .thisEvent) }
                Button("Delete All Future Events", role: .destructive) { onDelete(target, .futureEvents) }
            } else {
                Button(target.isReminder ? "Delete Reminder" : "Delete Event", role: .destructive) {
                    onDelete(target, .thisEvent)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { target in
            Text(target.isRecurringEvent ? "This is a repeating event." : "This can't be undone.")
        }
    }

    func errorAlert(_ message: Binding<String?>) -> some View {
        alert(
            "Something went wrong",
            isPresented: Binding(
                get: { message.wrappedValue != nil },
                set: { if !$0 { message.wrappedValue = nil } }
            ),
            presenting: message.wrappedValue
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { text in
            Text(text)
        }
    }
}

/// The fields of a reminder, shared by the iPhone and Mac editors.
struct ReminderFormFields: View {
    @Binding var draft: ReminderDraft
    let lists: [CalendarInfo]
    var titleFocus: FocusState<Bool>.Binding

    var body: some View {
        Section {
            TextField("Title", text: $draft.title, prompt: Text("New Reminder"))
                .font(.title3.weight(.semibold))
                .focused(titleFocus)
                .accessibilityIdentifier("reminderTitle")
            TextField("Notes", text: $draft.notes, prompt: Text("Notes"), axis: .vertical)
                .lineLimit(2...6)
        }

        Section {
            Toggle(isOn: $draft.hasDueDate.animation()) {
                Label("Date", systemImage: "calendar")
            }
            if draft.hasDueDate {
                DatePicker("Day", selection: $draft.due, displayedComponents: .date)
                Toggle(isOn: $draft.hasTime.animation()) {
                    Label("Time", systemImage: "clock")
                }
                if draft.hasTime {
                    DatePicker("Time", selection: $draft.due, displayedComponents: .hourAndMinute)
                }
            }
        } footer: {
            if !draft.hasDueDate {
                Text("Reminders without a date stay in your lists and don't appear on the timeline.")
            } else if draft.hasTime {
                Text("You'll be reminded at this time.")
            }
        }

        Section {
            Picker("List", selection: $draft.listID) {
                ForEach(lists) { list in
                    Text(list.title).tag(list.id)
                }
            }
            Picker("Priority", selection: $draft.priority) {
                ForEach(ReminderPriority.allCases, id: \.self) { priority in
                    Text(priority.label).tag(priority)
                }
            }
        }

        if draft.existing != nil {
            Section {
                Toggle("Completed", isOn: $draft.isCompleted)
            }
        }
    }
}
