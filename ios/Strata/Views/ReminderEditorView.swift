import SwiftUI

/// The form for adding a new reminder or changing an existing one.
struct ReminderEditorView: View {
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

    private var canSave: Bool {
        !draft.title.trimmed.isEmpty && !isSaving
    }

    var body: some View {
        NavigationStack {
            Form {
                ReminderFormFields(draft: $draft, lists: store.editableReminderLists, titleFocus: $titleFocused)

                if let existing = draft.existing {
                    Section {
                        Button("Delete Reminder", role: .destructive) {
                            pendingDelete = .reminder(existing)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .navigationTitle(draft.isNew ? "New Reminder" : "Edit Reminder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(draft.isNew ? "Add" : "Save") {
                        let draft = self.draft
                        finish { try await store.save(draft) }
                    }
                    .disabled(!canSave)
                }
            }
        }
        .onAppear {
            if draft.isNew { titleFocused = true }
        }
        .deleteEntryDialog($pendingDelete) { entry, _ in
            if case .reminder(let reminder) = entry {
                finish { try await store.delete(reminder) }
            }
        }
        .errorAlert($errorMessage)
        .interactiveDismissDisabled(isSaving)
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

#Preview("New reminder") {
    let store = CalendarStore.demo()
    return ReminderEditorView(draft: ReminderDraft(listID: "demo:reminders", due: .now))
        .environment(store)
        .task { await store.reload() }
}
