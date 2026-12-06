import Combine
import SwiftData
import SwiftUI

struct RootView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: [SortDescriptor(\AlarmItem.hour), SortDescriptor(\AlarmItem.minute)])
    private var alarms: [AlarmItem]

    private let foregroundClock = Timer.publish(every: 10, on: .main, in: .common).autoconnect()

    var body: some View {
        Group {
            if appState.isShowingOnboarding {
                OnboardingView()
            } else {
                MainTabView()
            }
        }
        .preferredColorScheme(appState.preferences.appearancePreference.colorScheme)
        .fullScreenCover(item: $appState.activeAlarmSession) { session in
            ActiveAlarmView(session: session)
                .interactiveDismissDisabled(true)
        }
        .onReceive(foregroundClock) { now in
            guard !appState.isShowingOnboarding else { return }
            appState.checkForegroundAlarms(alarms: alarms, now: now)
        }
        .onChange(of: appState.pendingAlarmIDFromNotification) { _, _ in
            appState.handlePendingNotificationAlarm(modelContext: modelContext)
        }
        .task {
            await appState.alarmCoordinator.refreshAuthorizationStatus()
            appState.handlePendingNotificationAlarm(modelContext: modelContext)
            await appState.fetchModelsIfConnected()
        }
    }
}

struct MainTabView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        TabView(selection: $appState.selectedTab) {
            HomeDashboardView()
                .tabItem {
                    Label("Home", systemImage: "sun.horizon.fill")
                }
                .tag(RiseTab.home)

            AlarmListView()
                .tabItem {
                    Label("Alarms", systemImage: "alarm.fill")
                }
                .tag(RiseTab.alarms)

            StatisticsView()
                .tabItem {
                    Label("Streaks", systemImage: "flame.fill")
                }
                .tag(RiseTab.stats)

            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gearshape.fill")
                }
                .tag(RiseTab.settings)
        }
        .tint(RiseTheme.sunriseStart)
    }
}
