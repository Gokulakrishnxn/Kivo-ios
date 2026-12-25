import BackgroundTasks
import KivoCore
import SwiftUI

@main
struct KivoApp: App {
    @State private var container = AppContainer()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: KivoConstants.retentionTaskID,
            using: nil
        ) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            let store = EncryptedLocalStore()
            _ = store.purgeExpiredItems()
            Self.scheduleDailyRetentionPurge()
            refreshTask.setTaskCompleted(success: true)
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(container)
                .tint(KivoTheme.ink)
                .onOpenURL { url in
                    container.handleDeepLink(url)
                }
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active {
                        container.performRetentionPurge()
                        container.speech.refreshPermissions()
                        Task { await container.subscriptions.refreshEntitlements() }
                    } else if newPhase == .background {
                        Self.scheduleDailyRetentionPurge()
                    }
                }
        }
    }

    static func scheduleDailyRetentionPurge() {
        let request = BGAppRefreshTaskRequest(identifier: KivoConstants.retentionTaskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 12 * 60 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }
}

struct RootView: View {
    @Environment(AppContainer.self) private var container

    var body: some View {
        ZStack(alignment: .top) {
            if container.preferences.hasCompletedOnboarding {
                MainTabView()
            } else {
                OnboardingFlowView()
            }

            if let toast = container.toastMessage {
                Text(toast)
                    .font(KivoTheme.text(13, weight: .medium))
                    .foregroundStyle(KivoTheme.inverseInk)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(KivoTheme.ink, in: Capsule())
                    .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
                    .padding(.top, 12)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(99)
            }
        }
        .sheet(isPresented: Binding(
            get: { container.showPaywall },
            set: { container.showPaywall = $0 }
        )) {
            PaywallView()
                .environment(container)
        }
        .sheet(isPresented: Binding(
            get: { container.showPrivacyLedger },
            set: { container.showPrivacyLedger = $0 }
        )) {
            PrivacyLedgerSheet()
                .environment(container)
        }
        .sheet(isPresented: Binding(
            get: { container.showLocalSyncSheet },
            set: { container.showLocalSyncSheet = $0 }
        )) {
            LocalSyncSheet()
                .environment(container)
        }
        .sheet(isPresented: Binding(
            get: { container.showKeyboardTestPad },
            set: { container.showKeyboardTestPad = $0 }
        )) {
            FlowKeyboardTestPadSheet()
                .environment(container)
        }
    }
}

struct MainTabView: View {
    @Environment(AppContainer.self) private var container

    var body: some View {
        TabView(selection: Binding(
            get: { container.selectedTab },
            set: { container.selectedTab = $0 }
        )) {
            DictateView()
                .tabItem {
                    Label(KivoTab.dictate.title, systemImage: KivoTab.dictate.icon)
                }
                .tag(KivoTab.dictate)

            MeetingsView()
                .tabItem {
                    Label(KivoTab.meetings.title, systemImage: KivoTab.meetings.icon)
                }
                .tag(KivoTab.meetings)

            HistoryAndWordsView()
                .tabItem {
                    Label(KivoTab.library.title, systemImage: KivoTab.library.icon)
                }
                .tag(KivoTab.library)

            SettingsView()
                .tabItem {
                    Label(KivoTab.settings.title, systemImage: KivoTab.settings.icon)
                }
                .tag(KivoTab.settings)
        }
        .tint(KivoTheme.ink)
    }
}
