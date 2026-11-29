import SwiftUI

/// One day hour by hour. Events sit at their times, reminders with a time as small
/// chips, and everything without a time in a strip along the top. Tapping or
/// clicking an empty slot asks whether to add an event or a reminder there.
struct DayGridView: View {
    let day: TimelineDay
    let calendars: [String: CalendarInfo]
    let now: Date
    var selectedID: String? = nil
    var hourHeight: CGFloat = 56
    var onOpen: (TimelineEntry) -> Void
    /// A double-click on the Mac.
    var onActivate: (TimelineEntry) -> Void = { _ in }
    var onToggleReminder: (ReminderItem) -> Void
    /// Called with the chosen kind, the slot's time, and whether the time matters.
    var onCreate: (NewItemKind, Date, Bool) -> Void

    /// The slot waiting for a choice between event and reminder.
    @State private var pendingSlot: Date?
    /// The slot the chooser describes; it outlives `pendingSlot` while the popover closes.
    @State private var chooserDate = Date.now
    @State private var hoverMinute: Int?

    private var gutter: CGFloat { 58 }
    private var calendar: Calendar { .current }
    private var isToday: Bool { calendar.isDate(day.date, inSameDayAs: now) }
    private var items: [DayLayoutItem] { DayLayout.items(for: day, calendar: calendar) }
    private var untimed: [TimelineEntry] { day.entries.filter { !day.isTimed($0) } }

    var body: some View {
        VStack(spacing: 0) {
            if !untimed.isEmpty {
                allDayStrip
                Divider()
            }
            ScrollViewReader { proxy in
                ScrollView {
                    grid
                        .padding(.top, 12)
                        .padding(.bottom, 40)
                }
                .accessibilityIdentifier("dayScroll")
                .onAppear { scrollToStart(proxy, animated: false) }
                .onChange(of: day.date) { _, _ in
                    pendingSlot = nil
                    scrollToStart(proxy, animated: true)
                }
            }
        }
    }

    // MARK: Grid

    private var grid: some View {
        VStack(spacing: 0) {
            ForEach(0..<24, id: \.self) { hour in
                hourRow(hour)
                    .frame(height: hourHeight)
                    .id(hour)
            }
        }
        .overlay(alignment: .topLeading) {
            GeometryReader { proxy in
                canvas(width: proxy.size.width)
            }
        }
    }

    private func canvas(width total: CGFloat) -> some View {
        let laneWidth = max(total - gutter - 6, 40)
        return ZStack(alignment: .topLeading) {
            slotSurface(width: laneWidth)
                .padding(.leading, gutter)

            if let hoverMinute, pendingSlot == nil {
                hoverHint(minute: hoverMinute, width: laneWidth)
                    .offset(x: gutter, y: y(for: hoverMinute))
                    .allowsHitTesting(false)
            }

            ForEach(items) { item in
                block(for: item, laneWidth: laneWidth)
            }

            if let pendingSlot {
                placeholder(for: pendingSlot, width: laneWidth)
                    .offset(x: gutter, y: y(for: minuteOfDay(pendingSlot)))
                    .allowsHitTesting(false)
            }

            if isToday {
                nowLine(width: total)
            }
        }
        .frame(width: total, height: hourHeight * 24, alignment: .topLeading)
    }

    private func hourRow(_ hour: Int) -> some View {
        let label = date(atMinute: hour * 60).formatted(.dateTime.hour())
        return HStack(alignment: .top, spacing: 8) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .fixedSize()
                .frame(width: gutter - 8, alignment: .trailing)
                .offset(y: -7)
                .opacity(hour == 0 ? 0 : 1)
            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(height: 1)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        // Each hour is also a button for VoiceOver and Voice Control.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityHint("Adds an event or reminder at this time")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { openChooser(atMinute: hour * 60) }
        .accessibilityIdentifier("slot-\(hour)")
    }

    /// The empty space behind the entries: taps here become new events or reminders.
    private func slotSurface(width: CGFloat) -> some View {
        Color.clear
            .frame(width: width, height: hourHeight * 24)
            .contentShape(Rectangle())
            .gesture(
                SpatialTapGesture()
                    .onEnded { value in
                        openChooser(atMinute: snappedMinute(atY: value.location.y))
                    }
            )
            #if os(macOS)
            .onContinuousHover { phase in
                switch phase {
                case .active(let location):
                    hoverMinute = snappedMinute(atY: location.y)
                case .ended:
                    hoverMinute = nil
                }
            }
            #endif
            .popover(
                isPresented: chooserBinding,
                attachmentAnchor: .rect(.rect(chooserAnchor(width: width))),
                arrowEdge: Self.chooserArrowEdge
            ) {
                NewItemChooser(date: chooserDate, hasTime: true) { kind in
                    let slot = chooserDate
                    pendingSlot = nil
                    // Let the popover close before a sheet opens in its place.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        onCreate(kind, slot, true)
                    }
                }
                #if os(iOS)
                .presentationCompactAdaptation(.popover)
                #endif
            }
    }

    private var chooserBinding: Binding<Bool> {
        Binding(
            get: { pendingSlot != nil },
            set: { if !$0 { pendingSlot = nil } }
        )
    }

    /// On the Mac the chooser opens beside the slot; on the iPhone, below it, across the full width.
    private func chooserAnchor(width: CGFloat) -> CGRect {
        let minute = pendingSlot.map(minuteOfDay) ?? 0
        #if os(macOS)
        return CGRect(x: 0, y: y(for: minute), width: min(width, 220), height: hourHeight)
        #else
        return CGRect(x: 0, y: y(for: minute), width: width, height: hourHeight)
        #endif
    }

    #if os(macOS)
    private static let chooserArrowEdge: Edge = .trailing
    #else
    private static let chooserArrowEdge: Edge = .top
    #endif

    private func openChooser(atMinute minute: Int) {
        chooserDate = date(atMinute: minute)
        pendingSlot = chooserDate
    }

    // MARK: Entries

    @ViewBuilder
    private func block(for item: DayLayoutItem, laneWidth: CGFloat) -> some View {
        let columnWidth = laneWidth / CGFloat(max(item.columns, 1))
        let x = gutter + columnWidth * CGFloat(item.column)
        let top = y(for: item.startMinute)
        let height = max(y(for: item.endMinute) - top, 18)
        switch item.entry {
        case .event(let event):
            eventBlock(event, height: height - 2)
                .frame(width: max(columnWidth - 3, 20), height: height - 2)
                .offset(x: x, y: top + 1)
        case .reminder(let reminder):
            reminderChip(reminder)
                .frame(width: max(columnWidth - 3, 20), height: min(height - 2, 26))
                .offset(x: x, y: top + 1)
        }
    }

    private func color(for calendarID: String) -> Color {
        (calendars[calendarID]?.color ?? .gray).color
    }

    private func eventBlock(_ event: CalendarEvent, height: CGFloat) -> some View {
        let tint = color(for: event.calendarID)
        let selected = selectedID == event.id
        return Button {
            onOpen(.event(event))
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(event.displayTitle)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.ink)
                    .lineLimit(height > 44 ? 2 : 1)
                if height >= 34 {
                    Text(Formatting.span(of: event, calendar: calendar))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if height >= 62, let location = event.location {
                    Text(location)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.leading, 11)
            .padding(.trailing, 4)
            .padding(.vertical, 3)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(tint.opacity(0.16))
            .background(Color.surface)
            .overlay(alignment: .leading) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(tint)
                    .frame(width: 3)
                    .padding(.vertical, 3)
                    .padding(.leading, 3)
            }
            .overlay {
                if selected {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(Color.accentColor, lineWidth: 2)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        #if os(macOS)
        .simultaneousGesture(TapGesture(count: 2).onEnded { onActivate(.event(event)) })
        #endif
        .opacity(event.end <= now ? 0.55 : 1)
        .accessibilityLabel("\(event.displayTitle), \(Formatting.span(of: event, calendar: calendar))")
        .accessibilityIdentifier("event-\(event.displayTitle)")
        .help(event.displayTitle)
    }

    private func reminderChip(_ reminder: ReminderItem) -> some View {
        let tint = color(for: reminder.listID)
        let selected = selectedID == reminder.id
        return HStack(spacing: 6) {
            ReminderCheckbox(isCompleted: reminder.isCompleted, color: tint, size: 12) {
                onToggleReminder(reminder)
            }
            Button {
                onOpen(.reminder(reminder))
            } label: {
                HStack(spacing: 6) {
                    Text(reminder.displayTitle)
                        .font(.system(size: 12, weight: .medium))
                        .strikethrough(reminder.isCompleted)
                        .foregroundStyle(reminder.isCompleted ? Color.secondary : Color.ink)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if let due = reminder.due {
                        Text(Formatting.time(due))
                            .font(.system(size: 11))
                            .monospacedDigit()
                            .foregroundStyle(day.isOverdue(reminder, now: now) ? Color.live : Color.secondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            #if os(macOS)
            .simultaneousGesture(TapGesture(count: 2).onEnded { onActivate(.reminder(reminder)) })
            #endif
            .accessibilityLabel("Reminder, \(reminder.displayTitle)")
            .accessibilityIdentifier("reminder-\(reminder.displayTitle)")
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Capsule().fill(Color.surface))
        .overlay(
            Capsule().strokeBorder(selected ? Color.accentColor : tint.opacity(0.55), lineWidth: selected ? 2 : 1)
        )
        .opacity(reminder.isCompleted ? 0.6 : 1)
    }

    // MARK: All-day strip

    private var allDayStrip: some View {
        HStack(alignment: .center, spacing: 0) {
            Text("all-day")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.tertiary)
                .frame(width: gutter - 8, alignment: .trailing)
                .padding(.trailing, 8)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(untimed) { entry in
                        chip(for: entry)
                    }
                }
                .padding(.vertical, 8)
                .padding(.trailing, 12)
            }
        }
    }

    @ViewBuilder
    private func chip(for entry: TimelineEntry) -> some View {
        switch entry {
        case .event(let event):
            Button {
                onOpen(entry)
            } label: {
                HStack(spacing: 6) {
                    Circle()
                        .fill(color(for: event.calendarID))
                        .frame(width: 6, height: 6)
                    Text(event.displayTitle)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.ink)
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(Capsule().fill(color(for: event.calendarID).opacity(0.14)))
                .overlay(Capsule().strokeBorder(selectedID == entry.id ? Color.accentColor : Color.clear, lineWidth: 2))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            #if os(macOS)
            .simultaneousGesture(TapGesture(count: 2).onEnded { onActivate(entry) })
            #endif
        case .reminder(let reminder):
            HStack(spacing: 6) {
                ReminderCheckbox(isCompleted: reminder.isCompleted, color: color(for: reminder.listID), size: 12) {
                    onToggleReminder(reminder)
                }
                Button {
                    onOpen(entry)
                } label: {
                    HStack(spacing: 6) {
                        Text(reminder.displayTitle)
                            .font(.system(size: 12, weight: .medium))
                            .strikethrough(reminder.isCompleted)
                            .foregroundStyle(reminder.isCompleted ? Color.secondary : Color.ink)
                            .lineLimit(1)
                        if day.isOverdue(reminder, now: now) {
                            Text("Overdue")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Color.live)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                #if os(macOS)
                .simultaneousGesture(TapGesture(count: 2).onEnded { onActivate(entry) })
                #endif
            }
            .padding(.horizontal, 10)
            .frame(height: 26)
            .overlay(
                Capsule().strokeBorder(
                    selectedID == entry.id ? Color.accentColor : color(for: reminder.listID).opacity(0.55),
                    lineWidth: selectedID == entry.id ? 2 : 1
                )
            )
        }
    }

    // MARK: Decorations

    private func placeholder(for slot: Date, width: CGFloat) -> some View {
        Text("New · \(Formatting.time(slot))")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Color.accentColor)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .frame(width: max(width - 3, 20), height: hourHeight - 2, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.accentColor.opacity(0.10))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 1.5, dash: [5, 3]))
            )
    }

    private func hoverHint(minute: Int, width: CGFloat) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "plus")
            Text(Formatting.time(date(atMinute: minute)))
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 8)
        .frame(width: max(width - 3, 20), height: hourHeight / 2 - 2, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.primary.opacity(0.05)))
    }

    private func nowLine(width: CGFloat) -> some View {
        HStack(spacing: 0) {
            Text(Formatting.time(now))
                .font(.system(size: 10, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Color.live)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 2)
                .background(Color.surface)
                .frame(width: gutter - 6, alignment: .trailing)
            Circle()
                .fill(Color.live)
                .frame(width: 7, height: 7)
            Rectangle()
                .fill(Color.live)
                .frame(height: 1.5)
        }
        .frame(width: width, height: 12)
        .offset(y: y(for: minuteOfDay(now)) - 6)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Geometry

    private func y(for minute: Int) -> CGFloat {
        CGFloat(minute) / 60 * hourHeight
    }

    /// The half hour under a point, as minutes after midnight.
    private func snappedMinute(atY y: CGFloat) -> Int {
        let raw = Int((y / hourHeight * 60).rounded(.down))
        return min(max((raw / 30) * 30, 0), 23 * 60 + 30)
    }

    private func date(atMinute minute: Int) -> Date {
        calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: day.date) ?? day.date
    }

    private func minuteOfDay(_ date: Date) -> Int {
        DayLayout.minute(of: date, in: day, calendar: calendar)
    }

    private func scrollToStart(_ proxy: ScrollViewProxy, animated: Bool) {
        let hour: Int
        if isToday {
            hour = calendar.component(.hour, from: now) - 2
        } else if let first = items.map(\.startMinute).min() {
            hour = first / 60 - 1
        } else {
            hour = 8
        }
        let target = min(max(hour, 0), 16)
        DispatchQueue.main.async {
            if animated {
                withAnimation(.snappy) { proxy.scrollTo(target, anchor: .top) }
            } else {
                proxy.scrollTo(target, anchor: .top)
            }
        }
    }
}

/// Asks what to make in a time slot: an event or a reminder.
struct NewItemChooser: View {
    let date: Date
    var hasTime = true
    var onPick: (NewItemKind) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(heading)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            HStack(spacing: 10) {
                option(.event, title: "Event", icon: "calendar", key: "E")
                option(.reminder, title: "Reminder", icon: "checklist", key: "R")
            }
        }
        .padding(16)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("newItemChooser")
    }

    private var heading: String {
        hasTime
            ? date.formatted(.dateTime.weekday(.wide).hour().minute())
            : date.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }

    private func option(_ kind: NewItemKind, title: String, icon: String, key: String) -> some View {
        Button {
            onPick(kind)
        } label: {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 22))
                    .foregroundStyle(Color.accentColor)
                Text(title)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(Color.ink)
                #if os(macOS)
                KeyCap(key)
                #endif
            }
            .padding(.vertical, 14)
            .frame(width: 112)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.06)))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        #if os(macOS)
        .keyboardShortcut(KeyEquivalent(Character(key.lowercased())), modifiers: [])
        #endif
        .accessibilityLabel("New \(title)")
        .accessibilityIdentifier("choose-\(kind.rawValue)")
    }
}
