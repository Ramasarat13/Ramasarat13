import Foundation

/// A source of calendars, events, reminder lists and reminders.
///
/// Apple Calendar and Reminders (EventKit) are the first one. Google Calendar is
/// added by writing another type that conforms to this protocol and passing it to
/// `CalendarStore`; the timeline, editors and calendar list only ever see the
/// models in `CalendarModels.swift`. A provider without reminders can leave the
/// reminder methods out and inherit the defaults below.
protocol CalendarProvider: AnyObject {
    /// Stable identifier, used as the prefix of every calendar and event id.
    var id: String { get }
    var displayName: String { get }
    var access: CalendarAccess { get }

    /// Called on the main thread whenever the provider's data changes underneath the app.
    var onChange: (() -> Void)? { get set }

    func requestAccess() async -> CalendarAccess
    func calendars() async throws -> [CalendarInfo]
    /// The calendar new events should go to unless the user picks another.
    func defaultCalendarID() -> String?
    func events(in interval: DateInterval) async throws -> [CalendarEvent]
    /// Creates the event when `draft.existing` is nil, otherwise updates it.
    func save(_ draft: EventDraft, span: EditSpan) async throws
    func delete(_ event: CalendarEvent, span: EditSpan) async throws

    // MARK: Reminders

    var reminderAccess: CalendarAccess { get }
    func requestReminderAccess() async -> CalendarAccess
    func reminderLists() async throws -> [CalendarInfo]
    /// The list new reminders should go to unless the user picks another.
    func defaultReminderListID() -> String?
    /// Every open reminder, plus those completed today so a tick stays visible.
    func reminders() async throws -> [ReminderItem]
    /// Creates the reminder when `draft.existing` is nil, otherwise updates it.
    func save(_ draft: ReminderDraft) async throws
    func setCompleted(_ reminder: ReminderItem, completed: Bool) async throws
    func delete(_ reminder: ReminderItem) async throws
}

extension CalendarProvider {
    var reminderAccess: CalendarAccess { .denied }
    func requestReminderAccess() async -> CalendarAccess { .denied }
    func reminderLists() async throws -> [CalendarInfo] { [] }
    func defaultReminderListID() -> String? { nil }
    func reminders() async throws -> [ReminderItem] { [] }
    func save(_ draft: ReminderDraft) async throws { throw CalendarError.remindersNotAllowed }
    func setCompleted(_ reminder: ReminderItem, completed: Bool) async throws { throw CalendarError.remindersNotAllowed }
    func delete(_ reminder: ReminderItem) async throws { throw CalendarError.remindersNotAllowed }
}
