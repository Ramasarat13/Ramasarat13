import SwiftUI

/// One keyboard shortcut. Menu commands bind their keys from here and the
/// shortcuts panel lists the same values, so the two can't drift apart.
struct ShortcutSpec: Identifiable {
    let id: String
    let title: String
    /// What the key cap shows: "N", "↑", "⌫", "Space".
    let keyLabel: String
    var modifiers: EventModifiers = []
    /// The key a menu command binds. Nil for keys handled inside a view, such as the arrows.
    var key: KeyEquivalent? = nil
    /// Where it works, when not everywhere.
    var note: String? = nil

    var caps: [String] {
        var symbols: [String] = []
        if modifiers.contains(.control) { symbols.append("⌃") }
        if modifiers.contains(.option) { symbols.append("⌥") }
        if modifiers.contains(.shift) { symbols.append("⇧") }
        if modifiers.contains(.command) { symbols.append("⌘") }
        return symbols + [keyLabel]
    }

    /// For tooltips: "New Event  ⌘N".
    var hint: String { "\(title)  \(caps.joined())" }
}

struct ShortcutGroup: Identifiable {
    let title: String
    let items: [ShortcutSpec]
    var id: String { title }
}

enum Shortcuts {
    // Create
    static let newEvent = ShortcutSpec(id: "newEvent", title: "New Event", keyLabel: "N", modifiers: .command, key: "n")
    static let newReminder = ShortcutSpec(
        id: "newReminder", title: "New Reminder", keyLabel: "N", modifiers: [.shift, .command], key: "n"
    )
    static let chooseEvent = ShortcutSpec(
        id: "chooseEvent", title: "Event", keyLabel: "E", note: "After clicking a time slot"
    )
    static let chooseReminder = ShortcutSpec(
        id: "chooseReminder", title: "Reminder", keyLabel: "R", note: "After clicking a time slot"
    )

    // View
    static let timeline = ShortcutSpec(id: "timeline", title: "Timeline", keyLabel: "1", modifiers: .command, key: "1")
    static let day = ShortcutSpec(id: "day", title: "Day", keyLabel: "2", modifiers: .command, key: "2")
    static let reminders = ShortcutSpec(id: "reminders", title: "Reminders", keyLabel: "3", modifiers: .command, key: "3")
    static let moreDetail = ShortcutSpec(
        id: "moreDetail", title: "More Detail", keyLabel: "=", modifiers: .command, key: "=", note: "Or spread two fingers"
    )
    static let lessDetail = ShortcutSpec(
        id: "lessDetail", title: "Less Detail", keyLabel: "-", modifiers: .command, key: "-", note: "Or pinch"
    )
    static let titlesOnly = ShortcutSpec(id: "titlesOnly", title: "Titles Only", keyLabel: "0", modifiers: .command, key: "0")
    static let toggleInspector = ShortcutSpec(
        id: "toggleInspector", title: "Show or Hide Details", keyLabel: "I", modifiers: [.option, .command], key: "i"
    )
    static let toggleSidebar = ShortcutSpec(
        id: "toggleSidebar", title: "Show or Hide Sidebar", keyLabel: "S", modifiers: [.control, .command]
    )

    // Go
    static let today = ShortcutSpec(id: "today", title: "Today", keyLabel: "T", modifiers: .command, key: "t")
    static let previousDay = ShortcutSpec(
        id: "previousDay", title: "Previous Day", keyLabel: "[", modifiers: .command, key: "["
    )
    static let nextDay = ShortcutSpec(id: "nextDay", title: "Next Day", keyLabel: "]", modifiers: .command, key: "]")
    static let previousDayArrow = ShortcutSpec(
        id: "previousDayArrow", title: "Previous Day", keyLabel: "←", note: "In the Day view"
    )
    static let nextDayArrow = ShortcutSpec(id: "nextDayArrow", title: "Next Day", keyLabel: "→", note: "In the Day view")
    static let selectPrevious = ShortcutSpec(id: "selectPrevious", title: "Select Previous Item", keyLabel: "↑")
    static let selectNext = ShortcutSpec(id: "selectNext", title: "Select Next Item", keyLabel: "↓")
    static let clearSelection = ShortcutSpec(id: "clearSelection", title: "Clear Selection", keyLabel: "esc")

    // Selected item
    static let edit = ShortcutSpec(id: "edit", title: "Edit", keyLabel: "E", modifiers: .command, key: "e")
    static let editReturn = ShortcutSpec(id: "editReturn", title: "Edit", keyLabel: "↩", note: "Or double-click")
    static let complete = ShortcutSpec(
        id: "complete", title: "Mark Reminder as Completed", keyLabel: "C", modifiers: [.shift, .command], key: "c"
    )
    static let completeSpace = ShortcutSpec(
        id: "completeSpace", title: "Tick Off Reminder, or Show Event Details", keyLabel: "Space"
    )
    static let delete = ShortcutSpec(id: "delete", title: "Delete", keyLabel: "⌫", modifiers: .command, key: .delete)
    static let deleteKey = ShortcutSpec(id: "deleteKey", title: "Delete", keyLabel: "⌫")

    // General
    static let refresh = ShortcutSpec(id: "refresh", title: "Refresh Calendars", keyLabel: "R", modifiers: .command, key: "r")
    static let showShortcuts = ShortcutSpec(
        id: "showShortcuts", title: "Keyboard Shortcuts", keyLabel: "/", modifiers: .command, key: "/"
    )

    static let groups: [ShortcutGroup] = [
        ShortcutGroup(title: "Create", items: [newEvent, newReminder, chooseEvent, chooseReminder]),
        ShortcutGroup(title: "Go", items: [
            today, previousDay, nextDay, previousDayArrow, nextDayArrow, selectPrevious, selectNext, clearSelection,
        ]),
        ShortcutGroup(title: "View", items: [
            timeline, day, reminders, moreDetail, lessDetail, titlesOnly, toggleInspector, toggleSidebar,
        ]),
        ShortcutGroup(title: "Selected Item", items: [edit, editReturn, completeSpace, complete, delete, deleteKey]),
        ShortcutGroup(title: "General", items: [showShortcuts, refresh]),
    ]
}

extension View {
    /// Binds a catalogue shortcut to a button. Shortcuts handled inside views bind nothing.
    @ViewBuilder
    func shortcut(_ spec: ShortcutSpec) -> some View {
        if let key = spec.key {
            keyboardShortcut(key, modifiers: spec.modifiers)
        } else {
            self
        }
    }
}

// MARK: - Menus

/// The menu bar. Every command also has a key, listed in the shortcuts panel.
struct StrataCommands: Commands {
    let model: MacAppModel

    var body: some Commands {
        SidebarCommands()

        CommandGroup(replacing: .newItem) {
            Button("New Event") { model.newEvent() }
                .shortcut(Shortcuts.newEvent)
                .disabled(!model.canCreate)
            Button("New Reminder") { model.newReminder() }
                .shortcut(Shortcuts.newReminder)
                .disabled(!model.canCreate)
        }

        CommandGroup(after: .sidebar) {
            Divider()
            ForEach(MacSection.allCases) { section in
                Button(section.title) { model.show(section) }
                    .shortcut(section.shortcut)
                    .disabled(model.isModal)
            }
            Divider()
            Button("More Detail") { model.moreDetail() }
                .shortcut(Shortcuts.moreDetail)
                .disabled(model.isModal || model.level == .notes)
            Button("Less Detail") { model.lessDetail() }
                .shortcut(Shortcuts.lessDetail)
                .disabled(model.isModal || model.level == .titles)
            Button("Titles Only") { model.titlesOnly() }
                .shortcut(Shortcuts.titlesOnly)
                .disabled(model.isModal)
            Divider()
            Button(model.showInspector ? "Hide Details" : "Show Details") { model.toggleInspector() }
                .shortcut(Shortcuts.toggleInspector)
            Button("Load Earlier Events") { model.loadEarlier() }
            Button("Refresh Calendars") { model.refresh() }
                .shortcut(Shortcuts.refresh)
        }

        CommandMenu("Go") {
            Button("Today") { model.goToToday() }
                .shortcut(Shortcuts.today)
                .disabled(model.isModal)
            Button("Previous Day") { model.previousDay() }
                .shortcut(Shortcuts.previousDay)
                .disabled(model.isModal)
            Button("Next Day") { model.nextDay() }
                .shortcut(Shortcuts.nextDay)
                .disabled(model.isModal)
        }

        CommandMenu("Item") {
            Button("Edit…") { model.editSelection() }
                .shortcut(Shortcuts.edit)
                .disabled(!model.hasEditableSelection)
            Button(model.selectedReminder?.isCompleted == true ? "Mark as Not Completed" : "Mark as Completed") {
                model.toggleSelectedReminder()
            }
            .shortcut(Shortcuts.complete)
            .disabled(model.isModal || model.selectedReminder == nil)
            Divider()
            Button("Delete…") { model.deleteSelection() }
                .shortcut(Shortcuts.delete)
                .disabled(!model.hasEditableSelection)
        }

        CommandGroup(replacing: .help) {
            Button("Keyboard Shortcuts") { model.toggleShortcuts() }
                .shortcut(Shortcuts.showShortcuts)
        }
    }
}

// MARK: - Panel

/// Every shortcut in one place, opened from the bottom of the sidebar or with ⌘/.
struct ShortcutsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private var groups: [ShortcutGroup] {
        let text = query.trimmed.lowercased()
        guard !text.isEmpty else { return Shortcuts.groups }
        return Shortcuts.groups.compactMap { group in
            let items = group.items.filter { item in
                item.title.lowercased().contains(text)
                    || item.caps.joined().lowercased().contains(text)
                    || (item.note?.lowercased().contains(text) ?? false)
                    || group.title.lowercased().contains(text)
            }
            return items.isEmpty ? nil : ShortcutGroup(title: group.title, items: items)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Keyboard Shortcuts")
                        .font(.title2.weight(.semibold))
                    Text("Everything in Strata can be done from the keyboard.")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                TextField("Search shortcuts", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 200)
                    .focused($searchFocused)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 18)

            Divider()

            ScrollView {
                if groups.isEmpty {
                    Text("No shortcuts match “\(query)”.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 60)
                } else {
                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: 36, alignment: .top),
                            GridItem(.flexible(), alignment: .top),
                        ],
                        alignment: .leading,
                        spacing: 28
                    ) {
                        ForEach(groups) { group in
                            groupView(group)
                        }
                    }
                    .padding(24)
                }
            }

            Divider()

            HStack {
                Text("Tip: hover over a toolbar button to see its shortcut.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
        }
        .frame(width: 760, height: 600)
        .onExitCommand { dismiss() }
        .accessibilityIdentifier("shortcutsPanel")
    }

    private func groupView(_ group: ShortcutGroup) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(group.title)
                .font(.headline)
                .padding(.bottom, 8)
            ForEach(group.items) { item in
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.title)
                        if let note = item.note {
                            Text(note)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 8)
                    KeyCaps(keys: item.caps)
                }
                .padding(.vertical, 6)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("shortcut-\(item.id)")
                if item.id != group.items.last?.id {
                    Divider().opacity(0.6)
                }
            }
        }
    }
}
