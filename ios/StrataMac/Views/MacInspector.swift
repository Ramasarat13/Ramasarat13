import AppKit
import SwiftUI

/// The details of whatever is selected, on the right of the window.
struct MacInspector: View {
    @Environment(CalendarStore.self) private var store
    @Environment(MacAppModel.self) private var model

    var body: some View {
        if let entry = model.selectedEntry {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    switch entry {
                    case .event(let event): EventDetails(event: event)
                    case .reminder(let reminder): ReminderDetails(reminder: reminder)
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityIdentifier("inspector")
        } else {
            ContentUnavailableView {
                Label("No Selection", systemImage: "cursorarrow.click.2")
            } description: {
                Text("Select an event or reminder to see it here. Use ↑ and ↓ to move between items.")
            }
            .accessibilityIdentifier("inspector-empty")
        }
    }
}

private struct EventDetails: View {
    @Environment(CalendarStore.self) private var store
    @Environment(MacAppModel.self) private var model

    let event: CalendarEvent

    private var calendar: CalendarInfo? { store.calendarsByID[event.calendarID] }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(event.displayTitle)
                .font(.title2.weight(.semibold))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            if store.calendar.isDate(event.start, inSameDayAs: event.end) || event.isAllDay {
                Text(event.start, format: .dateTime.weekday(.wide).day().month(.wide))
            }
            Text(Formatting.span(of: event, calendar: store.calendar))
                .foregroundStyle(.secondary)
        }
        .padding(.leading, 12)
        .overlay(alignment: .leading) {
            Capsule()
                .fill((calendar?.color ?? .gray).color)
                .frame(width: 4)
        }

        VStack(alignment: .leading, spacing: 14) {
            if let calendar {
                DetailLine(icon: "calendar") { Text("\(calendar.title) · \(calendar.accountName)") }
            }
            if event.isRecurring {
                DetailLine(icon: "repeat") {
                    Text(event.recurrence == .custom ? "Repeats" : "Repeats \(event.recurrence.label.lowercased())")
                }
            }
            if event.alert != .none {
                DetailLine(icon: "bell") { Text(event.alert.label) }
            }
            if let location = event.location {
                DetailLine(icon: "mappin.and.ellipse") {
                    Button(location) { openInMaps(location) }
                        .buttonStyle(.link)
                }
            }
            if let url = event.url {
                DetailLine(icon: "link") {
                    Link(url.host() ?? url.absoluteString, destination: url)
                }
            }
            if !event.attendees.isEmpty {
                DetailLine(icon: "person.2") { Text(event.attendees.formatted(.list(type: .and))) }
            }
            if let notes = event.notes {
                DetailLine(icon: "text.alignleft") {
                    Text(notes).textSelection(.enabled)
                }
            }
        }

        if event.isEditable {
            HStack {
                Button("Edit…") { model.edit(.event(event)) }
                    .help(Shortcuts.edit.hint)
                Spacer()
                Button("Delete…", role: .destructive) { model.requestDelete(.event(event)) }
                    .help(Shortcuts.delete.hint)
            }
            .controlSize(.large)
        }
    }

    private func openInMaps(_ location: String) {
        var components = URLComponents(string: "https://maps.apple.com/")
        components?.queryItems = [URLQueryItem(name: "q", value: location)]
        if let url = components?.url {
            NSWorkspace.shared.open(url)
        }
    }
}

private struct ReminderDetails: View {
    @Environment(CalendarStore.self) private var store
    @Environment(MacAppModel.self) private var model

    let reminder: ReminderItem

    private var list: CalendarInfo? { store.calendarsByID[reminder.listID] }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ReminderCheckbox(isCompleted: reminder.isCompleted, color: (list?.color ?? .gray).color, size: 20) {
                model.toggle(reminder)
            }
            .padding(.top, 4)
            Text(reminder.displayTitle)
                .font(.title2.weight(.semibold))
                .strikethrough(reminder.isCompleted)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }

        VStack(alignment: .leading, spacing: 14) {
            DetailLine(icon: "calendar") {
                if let due = reminder.due {
                    Text(
                        reminder.hasTime
                            ? due.formatted(.dateTime.weekday(.wide).day().month(.wide).hour().minute())
                            : due.formatted(.dateTime.weekday(.wide).day().month(.wide))
                    )
                } else {
                    Text("No date").foregroundStyle(.secondary)
                }
            }
            if let list {
                DetailLine(icon: "list.bullet") {
                    Text(list.title).foregroundStyle(list.color.color)
                }
            }
            if reminder.priority != .none {
                DetailLine(icon: "exclamationmark") { Text("\(reminder.priority.label) priority") }
            }
            if let notes = reminder.notes {
                DetailLine(icon: "text.alignleft") {
                    Text(notes).textSelection(.enabled)
                }
            }
        }

        VStack(alignment: .leading, spacing: 10) {
            Button(reminder.isCompleted ? "Mark as Not Completed" : "Mark as Completed") {
                model.toggle(reminder)
            }
            .help(Shortcuts.complete.hint)
            if reminder.isEditable {
                HStack {
                    Button("Edit…") { model.edit(.reminder(reminder)) }
                        .help(Shortcuts.edit.hint)
                    Spacer()
                    Button("Delete…", role: .destructive) { model.requestDelete(.reminder(reminder)) }
                        .help(Shortcuts.delete.hint)
                }
            }
        }
        .controlSize(.large)
    }
}

private struct DetailLine<Content: View>: View {
    let icon: String
    @ViewBuilder var content: Content

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(.secondary)
                .frame(width: 18)
                .accessibilityHidden(true)
            content
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
