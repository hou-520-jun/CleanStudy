import SwiftUI
import CleanStudyCore

@main
struct CleanStudyApp: App {
    @State private var appState = AppState()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(appState)
                .task {
                    await appState.consumePendingInboxIfNeeded()
                }
                .onOpenURL { url in
                    Task {
                        await appState.handleIncomingURL(url)
                    }
                }
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active {
                        Task {
                            await appState.consumePendingInboxIfNeeded()
                        }
                    }
                }
        }
    }
}
