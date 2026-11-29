import Combine
import SwiftUI

/// The window: sidebar, the current view, and an inspector with the selected item's details.
struct MacMainView: View {
    @Environment(CalendarStore.self) private var store
    @Environment(MacAppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            MacSidebar()
                .navigationSplitViewColumnWidth(min: 210, ideal: 240, max: 320)
        } detail: {
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.surface)
                .inspector(isPresented: Binding(get: { model.showInspector }, set: { model.setInspector($0) })) {
                    MacInspector()
                        .inspectorColumnWidth(min: 260, ideal: 300, max: 400)
                }
                .toolbar { toolbar }
                .navigationTitle(title)
                .navigationSubtitle(subtitle)
        }
        .sheet(item: $model.sheet) { sheet in
            switch sheet {
            case .eventEditor(let draft): MacEventEditor(draft: draft)
            case .reminderEditor(let draft): MacReminderEditor(draft: draft)
            case .shortcuts: ShortcutsView()
            }
        }
        .deleteEntryDialog($model.pendingDelete) { entry, span in
            model.confirmDelete(entry, span: span)
        }
        .errorAlert($model.errorMessage)
        .task { await store.reload() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await store.reload() }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            Task { @MainActor in await store.reload() }
        }
    }

    @ViewBuilder
    private var detail: some View {
        if !store.hasLoaded {
            ProgressView()
        } else {
            switch model.section {
            case .timeline: MacTimelineView()
            case .day: MacDayView()
            case .reminders: MacRemindersView()
            }
        }
    }

    private var title: String {
        switch model.section {
        case .timeline: "Timeline"
        case .day: model.focusedDay.formatted(.dateTime.weekday(.wide))
        case .reminders: "Reminders"
        }
    }

    private var subtitle: String {
        switch model.section {
        case .timeline:
            return store.today.formatted(.dateTime.weekday(.wide).day().month(.wide))
        case .day:
            let date = model.focusedDay.formatted(.dateTime.day().month(.wide).year())
            return store.calendar.isDate(model.focusedDay, inSameDayAs: .now) ? "Today, \(date)" : date
        case .reminders:
            let open = store.visibleReminders.filter { !$0.isCompleted }.count
            return open == 1 ? "1 open" : "\(open) open"
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            if model.section == .day {
                ControlGroup {
                    Button {
                        model.previousDay()
                    } label: {
                        Label("Previous Day", systemImage: "chevron.left")
                    }
                    .help(Shortcuts.previousDay.hint)
                    Button {
                        model.nextDay()
                    } label: {
                        Label("Next Day", systemImage: "chevron.right")
                    }
                    .help(Shortcuts.nextDay.hint)
                }
            }
            Button("Today") { model.goToToday() }
                .help(Shortcuts.today.hint)
        }

        ToolbarItemGroup(placement: .primaryAction) {
            if model.section == .timeline {
                Picker("Detail", selection: Binding(get: { model.level }, set: { model.setLevel($0) })) {
                    ForEach(ZoomLevel.allCases, id: \.self) { level in
                        Text(level.label).tag(level)
                    }
                }
                .pickerStyle(.segmented)
                .help("Detail: \(Shortcuts.moreDetail.caps.joined()) more, \(Shortcuts.lessDetail.caps.joined()) less")
                .accessibilityIdentifier("detailPicker")
            }

            Menu {
                Button {
                    model.newEvent()
                } label: {
                    Label("New Event", systemImage: "calendar.badge.plus")
                }
                Button {
                    model.newReminder()
                } label: {
                    Label("New Reminder", systemImage: "checklist")
                }
            } label: {
                Label("New", systemImage: "plus")
            }
            .help("New Event \(Shortcuts.newEvent.caps.joined()) · New Reminder \(Shortcuts.newReminder.caps.joined())")
            .accessibilityIdentifier("newMenu")

            Button {
                model.toggleInspector()
            } label: {
                Label("Details", systemImage: "sidebar.trailing")
            }
            .help(Shortcuts.toggleInspector.hint)
        }
    }
}

/// Views, then calendars and reminder lists to show or hide, and the way into the
/// shortcuts panel at the bottom.
struct MacSidebar: View {
    @Environment(CalendarStore.self) private var store
    @Environment(MacAppModel.self) private var model

    var body: some View {
        List(selection: Binding<MacSection?>(get: { model.section }, set: { if let section = $0 { model.show(section) } })) {
            Section {
                ForEach(MacSection.allCases) { section in
                    HStack {
                        Label(section.title, systemImage: section.icon)
                        Spacer()
                        Text(section.shortcut.caps.joined())
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    .tag(section)
                    .accessibilityIdentifier("sidebar-\(section.rawValue)")
                }
            }

            ForEach(store.calendarGroups) { group in
                Section(group.name) {
                    ForEach(group.calendars) { calendar in
                        visibilityRow(calendar, icon: "square")
                    }
                }
            }

            if !store.reminderLists.isEmpty {
                Section("Reminder Lists") {
                    ForEach(store.reminderLists) { list in
                        visibilityRow(list, icon: "circle")
                    }
                }
            } else if store.reminderAccess == .notDetermined {
                Section("Reminders") {
                    Button {
                        Task { await store.requestReminderAccess() }
                    } label: {
                        Label("Show Reminders", systemImage: "checklist")
                    }
                    .buttonStyle(.plain)
                }
            }

            if store.isDemo {
                Section {
                    Button {
                        store.useAppleCalendar()
                    } label: {
                        Label("Connect Apple Calendar", systemImage: "calendar.badge.checkmark")
                            .foregroundStyle(Color.accentColor)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            shortcutsButton
        }
    }

    /// A checkbox in the calendar's colour; square for calendars, round for reminder lists.
    private func visibilityRow(_ calendar: CalendarInfo, icon: String) -> some View {
        let visible = store.isVisible(calendar.id)
        return Button {
            store.setVisible(!visible, calendarID: calendar.id)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: visible ? "checkmark.\(icon).fill" : icon)
                    .foregroundStyle(calendar.color.color)
                    .font(.system(size: 13, weight: .medium))
                Text(calendar.title)
                    .foregroundStyle(visible ? Color.primary : Color.secondary)
                    .lineLimit(1)
                Spacer()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(visible ? "Shown" : "Hidden")
    }

    private var shortcutsButton: some View {
        Button {
            model.toggleShortcuts()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "keyboard")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                Text("Keyboard Shortcuts")
                Spacer(minLength: 4)
                KeyCaps(keys: Shortcuts.showShortcuts.caps)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
        .help(Shortcuts.showShortcuts.hint)
        .accessibilityIdentifier("shortcutsButton")
    }
}
