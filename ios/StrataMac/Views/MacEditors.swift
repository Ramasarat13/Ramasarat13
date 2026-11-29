import SwiftUI

/// Adds or changes an event. ↩ saves, esc cancels.
struct MacEventEditor: View {
    @Environment(CalendarStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var draft: EventDraft
    @State private var isSaving = false
    @State private var askingSpan = false
    @State private var pendingDelete: CalendarEvent?
    @State private var errorMessage: String?
    @FocusState private var titleFocused: Bool

    private let recurrenceOptions: [Recurrence]
    private let alertOptions: [EventAlert]

    init(draft: EventDraft) {
        _draft = State(initialValue: draft)
        // Keep whatever the event already has selectable, even if this app can't create it.
        recurrenceOptions = Recurrence.selectable + (draft.recurrence == .custom ? [.custom] : [])
        alertOptions = EventAlert.presets + (EventAlert.presets.contains(draft.alert) ? [] : [draft.alert])
    }

    private var canSave: Bool { !draft.title.trimmed.isEmpty && !isSaving }

    private var dateComponents: DatePickerComponents {
        draft.isAllDay ? .date : [.date, .hourAndMinute]
    }

    private var calendarColor: Color {
        (store.calendarsByID[draft.calendarID]?.color ?? .gray).color
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("Title", text: $draft.title, prompt: Text("New Event"))
                        .font(.title3)
                        .focused($titleFocused)
                        .accessibilityIdentifier("eventTitle")
                    TextField("Location", text: $draft.location, prompt: Text("Add a place or video call"))
                }

                Section {
                    Toggle("All-day", isOn: $draft.isAllDay)
                    DatePicker("Starts", selection: $draft.start, displayedComponents: dateComponents)
                    DatePicker("Ends", selection: $draft.end, in: draft.start..., displayedComponents: dateComponents)
                    Picker("Repeat", selection: $draft.recurrence) {
                        ForEach(recurrenceOptions, id: \.self) { option in
                            Text(option.label).tag(option)
                        }
                    }
                }

                Section {
                    HStack {
                        Picker("Calendar", selection: $draft.calendarID) {
                            ForEach(store.editableCalendars) { calendar in
                                Text("\(calendar.title) · \(calendar.accountName)").tag(calendar.id)
                            }
                        }
                        Circle()
                            .fill(calendarColor)
                            .frame(width: 10, height: 10)
                    }
                    Picker("Alert", selection: $draft.alert) {
                        ForEach(alertOptions, id: \.self) { option in
                            Text(option.label).tag(option)
                        }
                    }
                }

                Section {
                    TextField("URL", text: $draft.urlString, prompt: Text("Add a link"))
                        .autocorrectionDisabled()
                    TextField("Notes", text: $draft.notes, prompt: Text("Add notes"), axis: .vertical)
                        .lineLimit(3...8)
                }
            }
            .formStyle(.grouped)

            Divider()

            HStack {
                if let existing = draft.existing {
                    Button("Delete Event…", role: .destructive) { pendingDelete = existing }
                }
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(draft.isNew ? "Add Event" : "Save") { attemptSave() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave)
                    .accessibilityIdentifier("saveEvent")
            }
            .padding(16)
        }
        .frame(width: 500, height: 620)
        .onAppear {
            if draft.isNew { titleFocused = true }
        }
        .onChange(of: draft.start) { oldStart, newStart in
            // Moving the start keeps the event the same length.
            draft.end = draft.end.addingTimeInterval(newStart.timeIntervalSince(oldStart))
        }
        .confirmationDialog("This is a repeating event.", isPresented: $askingSpan) {
            Button("Save for This Event Only") { save(span: .thisEvent) }
            Button("Save for Future Events") { save(span: .futureEvents) }
            Button("Cancel", role: .cancel) {}
        }
        .deleteEventDialog($pendingDelete) { target, span in
            finish { try await store.delete(target, span: span) }
        }
        .errorAlert($errorMessage)
    }

    private func attemptSave() {
        guard canSave else { return }
        if draft.existing?.isRecurring == true {
            askingSpan = true
        } else {
            save(span: .thisEvent)
        }
    }

    private func save(span: EditSpan) {
        let draft = self.draft
        finish { try await store.save(draft, span: span) }
    }

    private func finish(_ work: @escaping () async throws -> Void) {
        isSaving = true
        Task {
            do {
                try await work()
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
                isSaving = false
            }
        }
    }
}

/// Adds or changes a reminder. ↩ saves, esc cancels.
struct MacReminderEditor: View {
    @Environment(CalendarStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var draft: ReminderDraft
    @State private var isSaving = false
    @State private var pendingDelete: TimelineEntry?
    @State private var errorMessage: String?
    @FocusState private var titleFocused: Bool

    init(draft: ReminderDraft) {
        _draft = State(initialValue: draft)
    }

    private var canSave: Bool { !draft.title.trimmed.isEmpty && !isSaving }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                ReminderFormFields(draft: $draft, lists: store.editableReminderLists, titleFocus: $titleFocused)
            }
            .formStyle(.grouped)

            Divider()

            HStack {
                if let existing = draft.existing {
                    Button("Delete Reminder…", role: .destructive) { pendingDelete = .reminder(existing) }
                }
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(draft.isNew ? "Add Reminder" : "Save") {
                    let draft = self.draft
                    finish { try await store.save(draft) }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!canSave)
                .accessibilityIdentifier("saveReminder")
            }
            .padding(16)
        }
        .frame(width: 460, height: 500)
        .onAppear {
            if draft.isNew { titleFocused = true }
        }
        .deleteEntryDialog($pendingDelete) { entry, _ in
            if case .reminder(let reminder) = entry {
                finish { try await store.delete(reminder) }
            }
        }
        .errorAlert($errorMessage)
    }

    private func finish(_ work: @escaping () async throws -> Void) {
        isSaving = true
        Task {
            do {
                try await work()
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
                isSaving = false
            }
        }
    }
}
