import Observation
import SwiftUI

enum MacSection: String, Hashable, CaseIterable, Identifiable {
    case timeline, day, reminders

    var id: String { rawValue }

    var title: String {
        switch self {
        case .timeline: "Timeline"
        case .day: "Day"
        case .reminders: "Reminders"
        }
    }

    var icon: String {
        switch self {
        case .timeline: "text.alignleft"
        case .day: "calendar.day.timeline.left"
        case .reminders: "checklist"
        }
    }

    var shortcut: ShortcutSpec {
        switch self {
        case .timeline: Shortcuts.timeline
        case .day: Shortcuts.day
        case .reminders: Shortcuts.reminders
        }
    }
}

enum MacSheet: Identifiable {
    case eventEditor(EventDraft)
    case reminderEditor(ReminderDraft)
    case shortcuts

    var id: String {
        switch self {
        case .eventEditor(let draft): "event-\(draft.id)"
        case .reminderEditor(let draft): "reminder-\(draft.id)"
        case .shortcuts: "shortcuts"
        }
    }
}

/// Everything the Mac window is doing: which view is showing, what is selected,
/// which sheet is open. Menu commands, toolbar buttons and key presses all call
/// the methods here, so a shortcut and a click always do the same thing.
@MainActor
@Observable
final class MacAppModel {
    let store: CalendarStore

    var section: MacSection = .timeline
    var selectedID: String?
    /// The day the Day view shows.
    var focusedDay: Date
    /// Continuous detail level of the timeline; whole numbers are the four levels.
    var zoom: Double
    var sheet: MacSheet?
    var pendingDelete: TimelineEntry?
    var errorMessage: String?
    private(set) var showInspector: Bool
    /// Goes up each time the timeline should scroll back to today.
    private(set) var todayRequests = 0

    private static let zoomKey = "mac.zoomLevel"
    private static let inspectorKey = "mac.showInspector"

    init(store: CalendarStore) {
        self.store = store
        self.focusedDay = store.today
        let defaults = UserDefaults.standard
        if defaults.object(forKey: Self.zoomKey) == nil {
            self.zoom = Double(ZoomLevel.times.rawValue)
        } else {
            self.zoom = Double(TimelineZoom.level(for: Double(defaults.integer(forKey: Self.zoomKey))).rawValue)
        }
        self.showInspector = defaults.object(forKey: Self.inspectorKey) as? Bool ?? true
    }

    // MARK: State

    var level: ZoomLevel { TimelineZoom.level(for: zoom) }

    /// A sheet or confirmation is up; commands that act on the window wait.
    var isModal: Bool { sheet != nil || pendingDelete != nil }

    var canCreate: Bool { !isModal && store.access == .granted }

    var selectedEntry: TimelineEntry? {
        guard let selectedID else { return nil }
        return store.entry(withID: selectedID)
    }

    var selectedReminder: ReminderItem? {
        guard case .reminder(let reminder) = selectedEntry else { return nil }
        return reminder
    }

    var hasEditableSelection: Bool {
        guard !isModal, let entry = selectedEntry else { return false }
        return entry.isEditable
    }

    /// The entries ↑ and ↓ move through, in the order the current view shows them.
    var navigableEntries: [TimelineEntry] {
        switch section {
        case .timeline:
            // Events that span several days appear on each; step through them once.
            var seen = Set<String>()
            return store.days.flatMap(\.entries).filter { seen.insert($0.id).inserted }
        case .day:
            return store.timelineDay(for: focusedDay).entries
        case .reminders:
            return store.reminderSections().flatMap(\.items).map(TimelineEntry.reminder)
        }
    }

    // MARK: Views

    func show(_ section: MacSection) {
        guard self.section != section else { return }
        self.section = section
        if let selectedID, !navigableEntries.contains(where: { $0.id == selectedID }) {
            self.selectedID = nil
        }
    }

    func goToToday() {
        focusedDay = store.today
        if section == .timeline {
            todayRequests += 1
        }
    }

    func previousDay() { shiftDay(by: -1) }

    func nextDay() { shiftDay(by: 1) }

    private func shiftDay(by days: Int) {
        focusedDay = store.calendar.date(byAdding: .day, value: days, to: focusedDay) ?? focusedDay
        selectedID = nil
        show(.day)
    }

    func openDay(_ date: Date) {
        focusedDay = store.calendar.startOfDay(for: date)
        show(.day)
    }

    func setLevel(_ level: ZoomLevel) {
        UserDefaults.standard.set(level.rawValue, forKey: Self.zoomKey)
        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
            zoom = Double(level.rawValue)
        }
    }

    func moreDetail() {
        if let next = level.moreDetail { setLevel(next) }
    }

    func lessDetail() {
        if let next = level.lessDetail { setLevel(next) }
    }

    func titlesOnly() { setLevel(.titles) }

    func setInspector(_ visible: Bool) {
        showInspector = visible
        UserDefaults.standard.set(visible, forKey: Self.inspectorKey)
    }

    func toggleInspector() { setInspector(!showInspector) }

    func toggleShortcuts() {
        if case .shortcuts = sheet {
            sheet = nil
        } else if sheet == nil {
            sheet = .shortcuts
        }
    }

    func refresh() {
        Task { await store.reload() }
    }

    func loadEarlier() {
        Task { await store.loadEarlier() }
    }

    // MARK: Selection

    func select(_ entry: TimelineEntry?) {
        selectedID = entry?.id
        // On the timeline the Day view follows along, so ⌘2 opens the selected item's day.
        if section == .timeline, let entry, let day = day(of: entry) {
            focusedDay = day
        }
    }

    func clearSelection() { selectedID = nil }

    func selectNext() { moveSelection(by: 1) }

    func selectPrevious() { moveSelection(by: -1) }

    private func moveSelection(by step: Int) {
        let entries = navigableEntries
        guard !entries.isEmpty else { return }
        guard let selectedID, let index = entries.firstIndex(where: { $0.id == selectedID }) else {
            select(step > 0 ? entries.first : entries.last)
            return
        }
        select(entries[min(max(index + step, 0), entries.count - 1)])
    }

    private func day(of entry: TimelineEntry) -> Date? {
        switch entry {
        case .event(let event):
            return store.calendar.startOfDay(for: max(event.start, store.today))
        case .reminder(let reminder):
            guard let due = reminder.due else { return nil }
            return store.calendar.startOfDay(for: max(due, store.today))
        }
    }

    // MARK: Creating

    func newEvent(at start: Date? = nil) {
        guard canCreate else { return }
        do {
            let draft: EventDraft
            if let start {
                draft = try store.newDraft(at: start)
            } else {
                draft = try store.newDraft(on: section == .day ? focusedDay : nil)
            }
            sheet = .eventEditor(draft)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func newReminder(at date: Date? = nil, hasTime: Bool = false) {
        guard canCreate else { return }
        let day = date ?? (section == .day ? focusedDay : nil)
        Task {
            do {
                sheet = .reminderEditor(try await store.prepareReminderDraft(on: day, hasTime: hasTime && date != nil))
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    /// From a time slot (`hasTime`) or a day's heading (no time).
    func create(_ kind: NewItemKind, at date: Date, hasTime: Bool) {
        switch kind {
        case .event:
            if hasTime {
                newEvent(at: date)
            } else {
                do {
                    sheet = .eventEditor(try store.newDraft(on: date))
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
        case .reminder:
            newReminder(at: date, hasTime: hasTime)
        }
    }

    // MARK: Acting on items

    func edit(_ entry: TimelineEntry) {
        guard !isModal, entry.isEditable else { return }
        select(entry)
        switch entry {
        case .event(let event): sheet = .eventEditor(EventDraft(editing: event))
        case .reminder(let reminder): sheet = .reminderEditor(ReminderDraft(editing: reminder))
        }
    }

    func editSelection() {
        if let entry = selectedEntry { edit(entry) }
    }

    func requestDelete(_ entry: TimelineEntry) {
        guard !isModal, entry.isEditable else { return }
        pendingDelete = entry
    }

    func deleteSelection() {
        if let entry = selectedEntry { requestDelete(entry) }
    }

    func confirmDelete(_ entry: TimelineEntry, span: EditSpan) {
        Task {
            do {
                switch entry {
                case .event(let event): try await store.delete(event, span: span)
                case .reminder(let reminder): try await store.delete(reminder)
                }
                if selectedID == entry.id { selectedID = nil }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func toggle(_ reminder: ReminderItem) {
        Task {
            do {
                try await store.setCompleted(reminder, !reminder.isCompleted)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func toggleSelectedReminder() {
        guard !isModal, let reminder = selectedReminder else { return }
        toggle(reminder)
    }

    /// Space: ticks a reminder off, or shows an event's details.
    func spaceAction() {
        guard !isModal, let entry = selectedEntry else { return }
        switch entry {
        case .reminder(let reminder): toggle(reminder)
        case .event: setInspector(true)
        }
    }
}
