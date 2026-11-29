import SwiftUI

/// Every sheet the iPhone app can show.
enum SheetRoute: Identifiable {
    case detail(CalendarEvent)
    case editor(EventDraft)
    case reminder(ReminderDraft)
    case day(Date)

    var id: String {
        switch self {
        case .detail(let event): "detail-\(event.id)"
        case .editor(let draft): "editor-\(draft.id)"
        case .reminder(let draft): "reminder-\(draft.id)"
        case .day(let date): "day-\(date.timeIntervalSinceReferenceDate)"
        }
    }

    /// Tapping an entry: events show their details, reminders open straight into editing.
    static func open(_ entry: TimelineEntry) -> SheetRoute {
        switch entry {
        case .event(let event): .detail(event)
        case .reminder(let reminder): .reminder(ReminderDraft(editing: reminder))
        }
    }

    static func edit(_ entry: TimelineEntry) -> SheetRoute {
        switch entry {
        case .event(let event): .editor(EventDraft(editing: event))
        case .reminder(let reminder): .reminder(ReminderDraft(editing: reminder))
        }
    }
}

struct SheetContent: View {
    let route: SheetRoute

    var body: some View {
        switch route {
        case .detail(let event): EventDetailView(event: event)
        case .editor(let draft): EventEditorView(draft: draft)
        case .reminder(let draft): ReminderEditorView(draft: draft)
        case .day(let date): DaySheet(date: date)
        }
    }
}

extension CalendarStore {
    /// The sheet for a new event or reminder, or the reason one can't be made.
    func newItemRoute(_ kind: NewItemKind, at date: Date? = nil, hasTime: Bool = false) async throws -> SheetRoute {
        switch kind {
        case .event:
            if let date, hasTime {
                return .editor(try newDraft(at: date))
            }
            return .editor(try newDraft(on: date))
        case .reminder:
            return .reminder(try await prepareReminderDraft(on: date, hasTime: hasTime))
        }
    }
}
