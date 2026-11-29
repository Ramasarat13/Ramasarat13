import AppKit
import SwiftUI

@main
struct StrataMacApp: App {
    @State private var store: CalendarStore
    @State private var model: MacAppModel

    init() {
        // `-demoData` runs the app on sample events, for previews, screenshots and UI tests.
        let useDemo = ProcessInfo.processInfo.arguments.contains("-demoData")
        let store = useDemo ? CalendarStore.demo() : CalendarStore.live()
        _store = State(initialValue: store)
        _model = State(initialValue: MacAppModel(store: store))
        // One window, no tabs: ⌘T is Today here, not New Tab.
        NSWindow.allowsAutomaticWindowTabbing = false
    }

    var body: some Scene {
        // A window group, rather than a single `Window` scene, so the window always opens at launch.
        // "New Window" is replaced by New Event in the menus, so there is only ever one.
        WindowGroup("Strata", id: "main") {
            MacRootView()
                .environment(store)
                .environment(model)
                .frame(minWidth: 900, minHeight: 580)
        }
        .defaultSize(width: 1240, height: 820)
        .commands {
            StrataCommands(model: model)
        }
    }
}
