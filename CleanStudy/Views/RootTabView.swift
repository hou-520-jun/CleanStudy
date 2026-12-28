import SwiftUI
import CleanStudyCore
#if canImport(Translation)
import Translation
#endif

public struct RootTabView: View {
    @Environment(AppState.self) private var appState

    public init() {}

    public var body: some View {
        @Bindable var bindableState = appState
        TabView(selection: $bindableState.selectedTab) {
            StudyWorkspaceView()
                .tabItem {
                    Label("学习", systemImage: "text.viewfinder")
                }
                .tag(AppState.Tab.study)

            HistoryListView()
                .tabItem {
                    Label("记录", systemImage: "clock.arrow.circlepath")
                }
                .tag(AppState.Tab.history)

            SettingsAndGuideView()
                .tabItem {
                    Label("配置", systemImage: "slider.horizontal.3")
                }
                .tag(AppState.Tab.settings)
        }
        .overlay(alignment: .top) {
            if let toast = appState.toastMessage {
                Text(toast)
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .shadow(radius: 6)
                    .padding(.top, 12)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: appState.toastMessage)
        #if canImport(Translation)
        .translationTask(appState.translationConfiguration) { session in
            await appState.performAppleTranslation(using: session)
        }
        #endif
    }
}
