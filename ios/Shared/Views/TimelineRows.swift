import SwiftUI

/// What rows can ask the screen to do. Each app decides what these mean: on the
/// iPhone `open` shows a sheet, on the Mac it selects the row.
struct TimelineActions {
    var open: (TimelineEntry) -> Void
    var edit: (TimelineEntry) -> Void
    var delete: (TimelineEntry) -> Void
    var toggleReminder: (ReminderItem) -> Void
    /// The day's heading was tapped: show that day hour by hour.
    var openDay: (Date) -> Void
    /// Make a new event or reminder on the given day.
    var create: (NewItemKind, Date) -> Void
    /// A double-click on the Mac.
    var activate: ((TimelineEntry) -> Void)? = nil
}

enum EventPhase {
    case past, current, upcoming
}

/// One day of the timeline: its date, then its events and reminders as lines of
/// text that say more the further the timeline is zoomed.
struct DayRowView: View {
    let day: TimelineDay
    let metrics: TimelineMetrics
    let now: Date
    let today: Date
    let calendars: [String: CalendarInfo]
    let actions: TimelineActions
    var selectedID: String? = nil

    private var isToday: Bool { day.date == today }
    private var isPast: Bool { day.date < today }
    private var isoDay: String { day.date.formatted(.iso8601.year().month().day()) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                header
                entries
            }
            .padding(.vertical, metrics.dayPadding)
            .frame(maxWidth: .infinity, alignment: .leading)

            Divider()
                .opacity(0.55)
        }
        .padding(.horizontal, 16)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(isToday ? "day-today" : "day-\(isoDay)")
    }

    // MARK: Heading

    private var header: some View {
        Button {
            actions.openDay(day.date)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                Text(dateText)
                    .font(.system(size: metrics.headerSize, weight: .medium))
                    .foregroundStyle(isPast ? Color.secondary : Color.primary)
                Text(verbatim: "·")
                    .font(.system(size: metrics.headerSize, weight: .medium))
                    .foregroundStyle(.quaternary)
                Text(isToday ? "Today" : day.date.formatted(.dateTime.weekday(.wide)))
                    .font(.system(size: metrics.headerSize))
                    .foregroundStyle(isToday ? Color.live : Color.secondary.opacity(0.65))
                Image(systemName: "chevron.right")
                    .font(.system(size: metrics.headerSize * 0.6, weight: .semibold))
                    .foregroundStyle(.quaternary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(headerAccessibilityLabel)
        .accessibilityHint("Shows the day hour by hour")
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier(isToday ? "heading-today" : "heading-\(isoDay)")
        .help("Open this day hour by hour")
        .contextMenu {
            Button {
                actions.create(.event, day.date)
            } label: {
                Label("New Event", systemImage: "calendar.badge.plus")
            }
            Button {
                actions.create(.reminder, day.date)
            } label: {
                Label("New Reminder", systemImage: "checklist")
            }
            Divider()
            Button {
                actions.openDay(day.date)
            } label: {
                Label("Open Day", systemImage: "calendar.day.timeline.left")
            }
        }
    }

    /// "22 September", with the year added once the timeline leaves the current one.
    private var dateText: String {
        let sameYear = Calendar.current.isDate(day.date, equalTo: today, toGranularity: .year)
        let style = Date.FormatStyle.dateTime.day().month(.wide)
        return day.date.formatted(sameYear ? style : style.year())
    }

    private var headerAccessibilityLabel: String {
        let date = day.date.formatted(.dateTime.weekday(.wide).day().month(.wide))
        return isToday ? "Today, \(date)" : date
    }

    // MARK: Entries

    private var entries: some View {
        // The live marker joins the list once start times are showing.
        let upcomingIndex: Int? = isToday ? day.nowIndex(at: now) : nil
        let markerIndex: Int? = metrics.level >= .times ? upcomingIndex : nil
        return VStack(alignment: .leading, spacing: metrics.rowSpacing) {
            ForEach(Array(day.entries.enumerated()), id: \.element.id) { index, entry in
                if index == markerIndex {
                    NowMarker(now: now, metrics: metrics)
                }
                row(for: entry, isNext: index == upcomingIndex)
                    .id(entry.id)
            }
            if markerIndex == day.entries.count, !day.entries.isEmpty {
                NowMarker(now: now, metrics: metrics)
            }
            if day.entries.isEmpty {
                Text("Nothing planned")
                    .font(.system(size: metrics.titleSize, weight: .light))
                    .foregroundStyle(.tertiary)
            }
        }
    }

    @ViewBuilder
    private func row(for entry: TimelineEntry, isNext: Bool) -> some View {
        switch entry {
        case .event(let event):
            EventRowView(
                event: event,
                placement: day.placement(of: event),
                metrics: metrics,
                calendar: calendars[event.calendarID],
                phase: phase(of: event),
                isNext: isNext,
                actions: actions,
                isSelected: selectedID == entry.id
            )
        case .reminder(let reminder):
            ReminderRowView(
                reminder: reminder,
                day: day,
                metrics: metrics,
                list: calendars[reminder.listID],
                now: now,
                isNext: isNext,
                actions: actions,
                isSelected: selectedID == entry.id
            )
        }
    }

    private func phase(of event: CalendarEvent) -> EventPhase {
        if isPast { return .past }
        guard isToday else { return .upcoming }
        if day.placement(of: event) == .allDay { return .upcoming }
        if event.end <= now { return .past }
        return event.start <= now ? .current : .upcoming
    }
}

/// The current time, drawn between what has started and what is still to come.
struct NowMarker: View {
    let now: Date
    let metrics: TimelineMetrics

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(Color.live)
                .frame(width: 6, height: 6)
            Text(Formatting.time(now))
                .font(.system(size: metrics.timeSize, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(Color.live)
            Rectangle()
                .fill(Color.live.opacity(0.3))
                .frame(height: 1)
        }
        .opacity(metrics.timeReveal)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Now, \(Formatting.time(now))")
    }
}

/// The soft highlight behind a selected row on the Mac.
private struct SelectionHighlight: View {
    let isSelected: Bool

    var body: some View {
        if isSelected {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.accentColor.opacity(0.13))
                .padding(.horizontal, -10)
                .padding(.vertical, -6)
        }
    }
}

// MARK: - Events

/// One event, written as a line of text that grows with the zoom: first the title,
/// then its time sliding in beside it, then its place and calendar, then its notes,
/// each arriving word by word.
struct EventRowView: View {
    let event: CalendarEvent
    let placement: TimelineDay.Placement
    let metrics: TimelineMetrics
    let calendar: CalendarInfo?
    let phase: EventPhase
    /// True for the first entry still to come today, which shows how soon it starts.
    let isNext: Bool
    let actions: TimelineActions
    var isSelected: Bool = false

    /// Notes can run long; the timeline shows their opening and the detail view the rest.
    private static let maxNoteWords = 45

    private var calendarColor: Color { (calendar?.color ?? .gray).color }

    var body: some View {
        Button {
            actions.open(.event(event))
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                timeColumn
                Circle()
                    .fill(calendarColor)
                    .frame(width: metrics.dotSize, height: metrics.dotSize)
                    .frame(width: metrics.markerWidth)
                    // A dot has no baseline; sit it at the middle of the title's letters.
                    .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + metrics.titleSize * 0.31 }
                    .padding(.trailing, metrics.markerGap)
                    .accessibilityHidden(true)
                paragraph
                    .font(.system(size: metrics.titleSize, weight: .light))
                    .lineSpacing(5)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        #if os(macOS)
        .simultaneousGesture(TapGesture(count: 2).onEnded { actions.activate?(.event(event)) })
        #endif
        .opacity(phase == .past ? 0.45 : 1)
        .background { SelectionHighlight(isSelected: isSelected) }
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(isSelected ? AccessibilityTraits.isSelected : AccessibilityTraits())
        .accessibilityIdentifier("event-\(event.displayTitle)")
        .contextMenu {
            Button {
                actions.open(.event(event))
            } label: {
                Label("Details", systemImage: "info.circle")
            }
            if event.isEditable {
                Button {
                    actions.edit(.event(event))
                } label: {
                    Label("Edit", systemImage: "pencil")
                }
                Button(role: .destructive) {
                    actions.delete(.event(event))
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
        }
    }

    // MARK: Time

    /// Slides in from nothing between Titles and Times, pushing the text aside.
    private var timeColumn: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(startLabel)
                .foregroundStyle(phase == .current ? Color.live : Color.secondary)
            if let endLabel, metrics.detailReveal > 0 {
                Text(endLabel)
                    .foregroundStyle(.tertiary)
                    .opacity(metrics.detailReveal)
            }
        }
        .font(.system(size: metrics.timeSize))
        .monospacedDigit()
        .lineLimit(1)
        .fixedSize()
        .frame(width: metrics.timeColumnWidth, alignment: .leading)
        .clipped()
        .opacity(metrics.timeReveal)
        .accessibilityHidden(true)
    }

    private var startLabel: String {
        switch placement {
        case .allDay: "All day"
        case .within, .startsToday: Formatting.time(event.start)
        case .endsToday: "Until"
        }
    }

    private var endLabel: String? {
        switch placement {
        case .within: event.end > event.start ? Formatting.time(event.end) : nil
        case .endsToday: Formatting.time(event.end)
        case .allDay, .startsToday: nil
        }
    }

    // MARK: Text

    private var paragraph: Text {
        var text = Text(verbatim: event.displayTitle).foregroundStyle(Color.ink)

        if let badge {
            let label = Text(verbatim: badge)
                .font(.system(size: metrics.timeSize, weight: .medium))
                .foregroundStyle(Color.live)
            text = Text("\(text)\u{00A0}\u{00A0}\(label)")
        }

        for piece in WordReveal.pieces(for: detailRuns, fraction: metrics.detailReveal) {
            text = Text("\(text) \(styled(piece))")
        }

        let notes = WordReveal.pieces(for: noteRuns, fraction: metrics.notesReveal)
        for (index, piece) in notes.enumerated() {
            // Notes start on a line of their own.
            text = Text("\(text)\(Text(verbatim: index == 0 ? "\n" : " "))\(styled(piece))")
        }
        return text
    }

    private func styled(_ piece: WordReveal.Piece) -> Text {
        let color: Color = switch piece.role {
        case .secondary: .secondary
        case .calendar: calendarColor
        case .notes: .secondary
        }
        return Text(verbatim: piece.text).foregroundStyle(color.opacity(piece.opacity))
    }

    /// Place and calendar, e.g. "· Studio, Room 2 · Work".
    private var detailRuns: [RevealRun] {
        var runs: [RevealRun] = []
        if let location = event.location {
            runs.append(RevealRun(text: "· \(location)", role: .secondary))
        }
        if event.isRecurring {
            runs.append(RevealRun(text: "· Repeats", role: .secondary))
        }
        if let calendar {
            runs.append(RevealRun(text: "·", role: .secondary))
            runs.append(RevealRun(text: calendar.title, role: .calendar))
        }
        return runs
    }

    private var noteRuns: [RevealRun] {
        RevealRun.notes(event.notes, maxWords: Self.maxNoteWords)
    }

    private var badge: String? {
        switch phase {
        case .current:
            return "Now"
        case .upcoming where isNext && event.start.timeIntervalSinceNow < 12 * 3600:
            return Formatting.relative(event.start)
        default:
            return nil
        }
    }

    /// What VoiceOver reads: everything the row currently shows, in order.
    private var accessibilityText: String {
        var parts: [String] = [event.displayTitle]
        if let badge { parts.append(badge) }
        if metrics.level >= .times {
            parts.append(placement == .allDay ? "All day" : Formatting.time(event.start))
        }
        if metrics.level >= .details {
            if let endLabel { parts.append("until \(endLabel)") }
            if let location = event.location { parts.append(location) }
            if let calendar { parts.append("\(calendar.title) calendar") }
        }
        if metrics.level >= .notes, let notes = event.notes {
            parts.append(notes)
        }
        return parts.joined(separator: ", ")
    }
}

// MARK: - Reminders

/// One reminder on the timeline. It reads like an event row, with a checkbox in
/// place of the calendar dot: the list's colour, filled once it's done.
struct ReminderRowView: View {
    let reminder: ReminderItem
    let day: TimelineDay
    let metrics: TimelineMetrics
    let list: CalendarInfo?
    let now: Date
    /// True for the first entry still to come today, which shows how soon it's due.
    let isNext: Bool
    let actions: TimelineActions
    var isSelected: Bool = false

    private static let maxNoteWords = 45

    private var listColor: Color { (list?.color ?? .gray).color }
    private var isOverdue: Bool { day.isOverdue(reminder, now: now) }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            timeColumn
            ReminderCheckbox(isCompleted: reminder.isCompleted, color: listColor, size: metrics.checkboxSize) {
                actions.toggleReminder(reminder)
            }
            .frame(width: metrics.markerWidth)
            .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + metrics.titleSize * 0.31 }
            .padding(.trailing, metrics.markerGap)

            Button {
                actions.open(.reminder(reminder))
            } label: {
                paragraph
                    .font(.system(size: metrics.titleSize, weight: .light))
                    .lineSpacing(5)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            #if os(macOS)
            .simultaneousGesture(TapGesture(count: 2).onEnded { actions.activate?(.reminder(reminder)) })
            #endif
            .accessibilityLabel(accessibilityText)
            .accessibilityAddTraits(isSelected ? AccessibilityTraits.isSelected : AccessibilityTraits())
            .accessibilityIdentifier("reminder-\(reminder.displayTitle)")
        }
        .opacity(reminder.isCompleted ? 0.45 : 1)
        .background { SelectionHighlight(isSelected: isSelected) }
        .contextMenu {
            Button {
                actions.toggleReminder(reminder)
            } label: {
                Label(
                    reminder.isCompleted ? "Mark as Not Completed" : "Mark as Completed",
                    systemImage: reminder.isCompleted ? "circle" : "checkmark.circle"
                )
            }
            if reminder.isEditable {
                Button {
                    actions.edit(.reminder(reminder))
                } label: {
                    Label("Edit", systemImage: "pencil")
                }
                Button(role: .destructive) {
                    actions.delete(.reminder(reminder))
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
        }
    }

    // MARK: Time

    private var timeColumn: some View {
        Text(timeLabel)
            .foregroundStyle(isOverdue ? Color.live : Color.secondary)
            .font(.system(size: metrics.timeSize))
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
            .frame(width: metrics.timeColumnWidth, alignment: .leading)
            .clipped()
            .opacity(metrics.timeReveal)
            .accessibilityHidden(true)
    }

    private var timeLabel: String {
        guard let due = reminder.due else { return "Anytime" }
        // Carried over from an earlier day: say which day it was due.
        if due < day.date { return due.formatted(.dateTime.day().month(.abbreviated)) }
        return reminder.hasTime ? Formatting.time(due) : "Anytime"
    }

    // MARK: Text

    private var paragraph: Text {
        var text = Text(verbatim: reminder.displayTitle)
            .foregroundStyle(reminder.isCompleted ? Color.secondary : Color.ink)
            .strikethrough(reminder.isCompleted)

        if let badge {
            let label = Text(verbatim: badge)
                .font(.system(size: metrics.timeSize, weight: .medium))
                .foregroundStyle(Color.live)
            text = Text("\(text)\u{00A0}\u{00A0}\(label)")
        }

        for piece in WordReveal.pieces(for: detailRuns, fraction: metrics.detailReveal) {
            text = Text("\(text) \(styled(piece))")
        }

        let notes = WordReveal.pieces(for: RevealRun.notes(reminder.notes, maxWords: Self.maxNoteWords),
                                      fraction: metrics.notesReveal)
        for (index, piece) in notes.enumerated() {
            text = Text("\(text)\(Text(verbatim: index == 0 ? "\n" : " "))\(styled(piece))")
        }
        return text
    }

    private func styled(_ piece: WordReveal.Piece) -> Text {
        let color: Color = switch piece.role {
        case .secondary, .notes: .secondary
        case .calendar: listColor
        }
        return Text(verbatim: piece.text).foregroundStyle(color.opacity(piece.opacity))
    }

    /// List and priority, e.g. "· Reminders · !!! High".
    private var detailRuns: [RevealRun] {
        var runs: [RevealRun] = []
        if let list {
            runs.append(RevealRun(text: "·", role: .secondary))
            runs.append(RevealRun(text: list.title, role: .calendar))
        }
        if reminder.priority != .none {
            runs.append(RevealRun(text: "· \(reminder.priority.marks) \(reminder.priority.label)", role: .secondary))
        }
        return runs
    }

    private var badge: String? {
        if reminder.isCompleted { return nil }
        if isOverdue { return "Overdue" }
        if isNext, day.isTimed(reminder), let due = reminder.due, due.timeIntervalSince(now) < 12 * 3600 {
            return Formatting.relative(due)
        }
        return nil
    }

    private var accessibilityText: String {
        var parts: [String] = ["Reminder", reminder.displayTitle]
        if reminder.isCompleted { parts.append("completed") }
        if let badge { parts.append(badge) }
        if metrics.level >= .times { parts.append(timeLabel) }
        if metrics.level >= .details, let list { parts.append("\(list.title) list") }
        if metrics.level >= .notes, let notes = reminder.notes { parts.append(notes) }
        return parts.joined(separator: ", ")
    }
}

/// The round checkbox of a reminder, in its list's colour.
struct ReminderCheckbox: View {
    let isCompleted: Bool
    let color: Color
    var size: CGFloat = 15
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .strokeBorder(isCompleted ? color : Color.secondary.opacity(0.55), lineWidth: 1.3)
                if isCompleted {
                    Circle()
                        .fill(color)
                        .padding(size * 0.22)
                }
            }
            .frame(width: size, height: size)
            // A finger-sized target around a small mark, without changing the layout.
            .padding(10)
            .contentShape(Rectangle())
            .padding(-10)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isCompleted ? "Completed" : "Not completed")
        .accessibilityHint(isCompleted ? "Marks the reminder as not completed" : "Marks the reminder as completed")
        .help(isCompleted ? "Mark as Not Completed" : "Mark as Completed")
    }
}

extension RevealRun {
    /// The opening of a note, as one run.
    static func notes(_ notes: String?, maxWords: Int) -> [RevealRun] {
        guard let notes else { return [] }
        let words = notes.split(whereSeparator: \.isWhitespace)
        guard words.count > maxWords else {
            return [RevealRun(text: words.joined(separator: " "), role: .notes)]
        }
        return [RevealRun(text: words.prefix(maxWords).joined(separator: " ") + "…", role: .notes)]
    }
}

/// Re-renders its content on every frame of a zoom animation, so words arrive and
/// leave gradually on the way to the settled level instead of all at once.
struct ZoomDriven<Content: View>: View, Animatable {
    var zoom: Double
    let content: (Double) -> Content

    init(zoom: Double, @ViewBuilder content: @escaping (Double) -> Content) {
        self.zoom = zoom
        self.content = content
    }

    var animatableData: Double {
        get { zoom }
        set { zoom = newValue }
    }

    var body: some View {
        content(zoom)
    }
}
