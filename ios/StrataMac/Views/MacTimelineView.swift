import SwiftUI

/// The timeline on the Mac: the same text-first rows as the iPhone, in a readable
/// column. ↑ ↓ move the selection, ↩ edits, Space ticks a reminder, ⌫ deletes,
/// and pinching the trackpad or ⌘= / ⌘- changes how much every event says.
struct MacTimelineView: View {
    @Environment(CalendarStore.self) private var store
    @Environment(MacAppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @FocusState private var focused: Bool
    @State private var pinchBase: Double?
    @State private var pinchVelocity: Double = 0
    @GestureState private var isPinching = false

    private static let heroID = "hero"
    /// Mac text runs a little smaller than the iPhone's.
    private static let typeScale: CGFloat = 0.9

    var body: some View {
        ZoomDriven(zoom: model.zoom) { zoom in
            SwiftUI.TimelineView(.everyMinute) { context in
                content(zoom: zoom, now: context.date)
            }
        }
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(.upArrow) {
            model.selectPrevious()
            return .handled
        }
        .onKeyPress(.downArrow) {
            model.selectNext()
            return .handled
        }
        .onKeyPress(.return) {
            guard model.selectedEntry != nil else { return .ignored }
            model.editSelection()
            return .handled
        }
        .onKeyPress(.space) {
            guard model.selectedEntry != nil else { return .ignored }
            model.spaceAction()
            return .handled
        }
        .onKeyPress(.delete) {
            guard model.selectedEntry != nil else { return .ignored }
            model.deleteSelection()
            return .handled
        }
        .onKeyPress(.escape) {
            guard model.selectedID != nil else { return .ignored }
            model.clearSelection()
            return .handled
        }
        .simultaneousGesture(magnifyGesture)
        .onChange(of: isPinching) { _, pinching in
            if !pinching { finishPinch() }
        }
        .onChange(of: model.selectedID) { _, _ in focused = true }
        .task {
            // Take the keyboard once the window is up, so the arrows work straight away.
            try? await Task.sleep(for: .milliseconds(150))
            focused = true
        }
    }

    private func content(zoom: Double, now: Date) -> some View {
        let metrics = TimelineMetrics(zoom: zoom, typeScale: Self.typeScale)
        let actions = TimelineActions(
            open: { model.select($0) },
            edit: { model.edit($0) },
            delete: { model.requestDelete($0) },
            toggleReminder: { model.toggle($0) },
            openDay: { model.openDay($0) },
            create: { kind, day in model.create(kind, at: day, hasTime: false) },
            activate: { model.edit($0) }
        )
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    Button {
                        model.loadEarlier()
                    } label: {
                        Label("Earlier events", systemImage: "chevron.up")
                            .font(.callout.weight(.medium))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 16)

                    HeroCard(
                        now: now,
                        week: week(from: now),
                        level: model.level,
                        height: 210,
                        cornerRadius: 22,
                        showsOptions: false,
                        onSelectDay: { model.openDay($0) },
                        onLevel: { model.setLevel($0) },
                        onEarlier: { model.loadEarlier() }
                    )
                    .padding(.bottom, 8)
                    .id(Self.heroID)

                    ForEach(store.days) { day in
                        DayRowView(
                            day: day,
                            metrics: metrics,
                            now: now,
                            today: store.today,
                            calendars: store.calendarsByID,
                            actions: actions,
                            selectedID: model.selectedID
                        )
                    }
                }
                .frame(maxWidth: 760)
                .padding(.horizontal, 28)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity)
                // Lines pushed down by arriving words glide instead of jumping.
                .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: metrics.step)
            }
            .accessibilityIdentifier("timeline")
            .accessibilityValue(model.level.label)
            .onChange(of: model.selectedID) { _, id in
                guard let id else { return }
                withAnimation(.snappy(duration: 0.2)) {
                    proxy.scrollTo(id)
                }
            }
            .onChange(of: model.todayRequests) { _, _ in
                withAnimation(.snappy) {
                    proxy.scrollTo(Self.heroID, anchor: .top)
                }
            }
        }
    }

    /// Today and the six days after it, for the hero card's strip.
    private func week(from now: Date) -> [HeroDay] {
        let start = store.calendar.startOfDay(for: now)
        return (0..<7).compactMap { offset in
            guard let date = store.calendar.date(byAdding: .day, value: offset, to: start) else { return nil }
            return HeroDay(date: date, hasEvents: store.daysWithEvents.contains(date))
        }
    }

    // MARK: Pinch

    private var magnifyGesture: some Gesture {
        MagnifyGesture(minimumScaleDelta: 0.01)
            .updating($isPinching) { _, state, _ in
                state = true
            }
            .onChanged { value in
                if pinchBase == nil {
                    pinchBase = model.zoom
                }
                pinchVelocity = Double(value.velocity)
                model.zoom = TimelineZoom.value(base: pinchBase ?? model.zoom, magnification: Double(value.magnification))
            }
    }

    private func finishPinch() {
        guard pinchBase != nil else { return }
        pinchBase = nil
        model.setLevel(TimelineZoom.settledLevel(for: model.zoom, velocity: pinchVelocity))
    }
}
