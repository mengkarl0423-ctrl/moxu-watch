import SwiftUI

@main
struct MoxuWatchApp: App {
    @StateObject private var manager = WatchFocusManager()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            WatchContentView(manager: manager)
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        manager.reconcile()
                    }
                }
        }
    }
}
