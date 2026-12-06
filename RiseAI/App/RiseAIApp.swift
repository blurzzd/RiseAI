import SwiftData
import SwiftUI
import UserNotifications

final class NotificationRouterDelegate: NSObject, UNUserNotificationCenterDelegate {
    var onAlarmNotificationActivated: ((UUID) -> Void)?

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        if let idString = notification.request.content.userInfo[NotificationAlarmScheduler.alarmIDUserInfoKey] as? String,
           let uuid = UUID(uuidString: idString) {
            await MainActor.run {
                self.onAlarmNotificationActivated?(uuid)
            }
        }
        return [.banner, .sound, .list]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        if let idString = response.notification.request.content.userInfo[NotificationAlarmScheduler.alarmIDUserInfoKey] as? String,
           let uuid = UUID(uuidString: idString) {
            await MainActor.run {
                self.onAlarmNotificationActivated?(uuid)
            }
        }
    }
}

@main
struct RiseAIApp: App {
    @StateObject private var appState = AppState()
    private let notificationDelegate = NotificationRouterDelegate()
    let modelContainer: ModelContainer

    init() {
        let schema = Schema([AlarmItem.self, MissionHistoryRecord.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        do {
            modelContainer = try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            // Fallback to in-memory container if disk storage cannot be initialized (e.g., strict test sandboxes).
            let fallbackConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            do {
                modelContainer = try ModelContainer(for: schema, configurations: [fallbackConfig])
            } catch {
                fatalError("Unable to initialize SwiftData ModelContainer: \(error)")
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(appState)
                .environmentObject(appState.preferences)
                .environmentObject(appState.alarmCoordinator)
                .onAppear {
                    notificationDelegate.onAlarmNotificationActivated = { [weak appState] alarmID in
                        appState?.pendingAlarmIDFromNotification = alarmID
                    }
                    UNUserNotificationCenter.current().delegate = notificationDelegate
                }
        }
        .modelContainer(modelContainer)
    }
}
