import AppKit
import SwiftUI

struct MacRootView: View {
    @Environment(CalendarStore.self) private var store

    var body: some View {
        Group {
            if store.access == .granted {
                MacMainView()
            } else {
                MacAccessView()
            }
        }
        .animation(.default, value: store.access)
    }
}

/// Shown until the app may read calendars. Explains why, and offers a way to look
/// around with sample data first.
struct MacAccessView: View {
    @Environment(CalendarStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase

    private var canAsk: Bool { store.access == .notDetermined }

    var body: some View {
        HStack(spacing: 0) {
            SkyArtwork(date: .now)
                .frame(width: 360)
                .overlay(alignment: .bottomLeading) {
                    Text(Date.now, format: .dateTime.weekday(.abbreviated).day())
                        .font(.system(size: 40, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(28)
                }

            VStack(alignment: .leading, spacing: 0) {
                Spacer()
                Text("Your calendar, at any depth")
                    .font(.system(size: 30, weight: .semibold))
                    .padding(.bottom, 12)
                Text(message)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 440, alignment: .leading)
                    .padding(.bottom, 28)

                HStack(spacing: 12) {
                    Button {
                        if canAsk {
                            Task { await store.requestAccess() }
                        } else {
                            openPrivacySettings()
                        }
                    } label: {
                        Text(canAsk ? "Connect Calendar and Reminders" : "Open System Settings")
                            .padding(.horizontal, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)

                    Button("Try with Sample Events") {
                        store.useSampleData()
                    }
                    .controlSize(.large)
                }

                Text("Press ⌘/ any time to see every keyboard shortcut.")
                    .font(.callout)
                    .foregroundStyle(.tertiary)
                    .padding(.top, 22)
                Spacer()
            }
            .padding(.horizontal, 48)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onChange(of: scenePhase) { _, phase in
            // Coming back from System Settings: pick up a permission just granted.
            if phase == .active {
                Task { await store.reload() }
            }
        }
    }

    private var message: String {
        switch store.access {
        case .notDetermined, .granted:
            "Strata draws your events and reminders as one continuous timeline. Pinch the trackpad, or press ⌘= and ⌘-, to choose how much every event says. Everything stays on this Mac."
        case .writeOnly:
            "Strata can add events but can't read them yet. To show your timeline, allow full access in System Settings, under Privacy & Security, Calendars."
        case .denied, .restricted:
            "Strata doesn't have access to your calendars. To show your timeline, allow full access in System Settings, under Privacy & Security, Calendars."
        }
    }

    private func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
            NSWorkspace.shared.open(url)
        }
    }
}
