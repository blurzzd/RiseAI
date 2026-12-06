import Combine
import Foundation
import SwiftData
import SwiftUI

enum RiseTab: Hashable {
    case home
    case alarms
    case stats
    case settings
}

struct ActiveAlarmSession: Identifiable, Equatable, Sendable {
    let id: UUID
    let alarmID: UUID
    let alarmLabel: String
    let formattedTime: String
    let sound: AlarmSound
    let missionConfiguration: MissionConfiguration
    let snoozeEnabled: Bool
    let snoozeDurationMinutes: Int
    let maxSnoozeCount: Int
    var snoozesUsed: Int
    let startedAt: Date
    let isTestPreview: Bool

    var canSnooze: Bool {
        snoozeEnabled && snoozesUsed < maxSnoozeCount
    }

    var remainingSnoozes: Int {
        max(0, maxSnoozeCount - snoozesUsed)
    }
}

@MainActor
final class AppState: ObservableObject {
    @Published var selectedTab: RiseTab = .home
    @Published var activeAlarmSession: ActiveAlarmSession?
    @Published var isShowingOnboarding: Bool
    @Published var isAIConnected: Bool
    @Published var availableModelsByProvider: [AIProvider: [AIModelInfo]] = [:]
    @Published var pendingAlarmIDFromNotification: UUID?

    let preferences: UserPreferencesStore
    let keychain: KeychainManaging
    let geminiClient: GeminiClientProtocol
    let aiClient: AIVerificationClientProtocol
    let alarmCoordinator: AlarmCoordinator

    private var lastTriggeredMinuteKey: String?

    var isGeminiConnected: Bool {
        isProviderConnected(.gemini)
    }

    var availableGeminiModels: [GeminiModelInfo] {
        (availableModelsByProvider[.gemini] ?? []).map {
            GeminiModelInfo(
                name: "models/\($0.modelID)",
                displayName: $0.displayName,
                description: nil,
                supportedGenerationMethods: ["generateContent"]
            )
        }
    }

    init(
        preferences: UserPreferencesStore = UserPreferencesStore(),
        keychain: KeychainManaging = KeychainService(),
        geminiClient: GeminiClientProtocol? = nil,
        aiClient: AIVerificationClientProtocol? = nil,
        alarmCoordinator: AlarmCoordinator? = nil
    ) {
        self.preferences = preferences
        self.keychain = keychain
        let resolvedGemini = geminiClient ?? GeminiAPIService(keychain: keychain)
        self.geminiClient = resolvedGemini
        self.aiClient = aiClient ?? MultiProviderAIService(keychain: keychain, geminiService: resolvedGemini)
        self.alarmCoordinator = alarmCoordinator ?? AlarmCoordinator()

        self.isAIConnected = Self.checkConnection(
            provider: preferences.selectedAIProvider,
            customBaseURL: preferences.customProviderBaseURL,
            keychain: keychain
        )
        self.isShowingOnboarding = !preferences.hasCompletedOnboarding
    }

    func isProviderConnected(_ provider: AIProvider) -> Bool {
        Self.checkConnection(
            provider: provider,
            customBaseURL: preferences.customProviderBaseURL,
            keychain: keychain
        )
    }

    func refreshAIConnectionStatus() {
        isAIConnected = isProviderConnected(preferences.selectedAIProvider)
    }

    func refreshGeminiConnectionStatus() {
        refreshAIConnectionStatus()
    }

    func completeOnboarding() {
        preferences.hasCompletedOnboarding = true
        isShowingOnboarding = false
        refreshAIConnectionStatus()
    }

    func triggerAlarm(_ alarm: AlarmItem, isTestPreview: Bool = false) {
        guard activeAlarmSession == nil else { return }
        let session = ActiveAlarmSession(
            id: UUID(),
            alarmID: alarm.id,
            alarmLabel: alarm.label,
            formattedTime: alarm.formattedTime,
            sound: alarm.sound,
            missionConfiguration: alarm.missionConfiguration,
            snoozeEnabled: alarm.snoozeEnabled,
            snoozeDurationMinutes: alarm.snoozeDurationMinutes,
            maxSnoozeCount: alarm.maxSnoozeCount,
            snoozesUsed: 0,
            startedAt: Date(),
            isTestPreview: isTestPreview
        )
        activeAlarmSession = session
        alarmCoordinator.audioEngine.startAlarmPlayback(
            sound: alarm.sound,
            hapticsEnabled: preferences.hapticsEnabled
        )
    }

    func snoozeActiveAlarm(modelContext: ModelContext) async {
        guard var session = activeAlarmSession, session.canSnooze else { return }
        session.snoozesUsed += 1
        alarmCoordinator.audioEngine.stopAlarmPlayback()

        let store = AlarmStore(modelContext: modelContext)
        if let alarm = try? store.fetchAlarm(by: session.alarmID) {
            await alarmCoordinator.scheduleSnooze(for: alarm)
        }

        // Dismiss the active ringing view while snooze timer runs; notification/AlarmKit will re-fire.
        activeAlarmSession = nil
    }

    /// Dismisses the active alarm ONLY when supplied with a valid MissionCompletionToken matching the active alarm.
    @discardableResult
    func dismissActiveAlarm(with token: MissionCompletionToken, modelContext: ModelContext) async -> Bool {
        guard let session = activeAlarmSession,
              token.alarmID == session.alarmID else {
            return false
        }

        alarmCoordinator.audioEngine.stopAlarmPlayback()
        await alarmCoordinator.stopSystemAlarm(id: session.alarmID)

        let store = AlarmStore(modelContext: modelContext)
        if let alarm = try? store.fetchAlarm(by: session.alarmID) {
            let duration = max(1, Int(Date().timeIntervalSince(session.startedAt)))
            _ = try? store.recordCompletion(
                alarm: alarm,
                token: token,
                durationSeconds: duration,
                retainThumbnail: preferences.savePhotoHistory
            )
            // Disable one-time alarms after verified completion (unless this was a test preview).
            if !session.isTestPreview && alarm.repeatDays.isEmpty {
                try? store.setEnabled(alarm, isEnabled: false)
                await alarmCoordinator.cancelAlarm(id: alarm.id)
            }
        }

        activeAlarmSession = nil
        return true
    }

    /// Checks whether any enabled alarm matches the current minute while the app is open in foreground.
    func checkForegroundAlarms(alarms: [AlarmItem], now: Date = Date(), calendar: Calendar = .current) {
        guard activeAlarmSession == nil else { return }
        let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute, .weekday], from: now)
        guard let hour = comps.hour, let minute = comps.minute, let weekdayRaw = comps.weekday else { return }

        let minuteKey = "\(comps.year ?? 0)-\(comps.month ?? 0)-\(comps.day ?? 0)-\(hour)-\(minute)"
        guard minuteKey != lastTriggeredMinuteKey else { return }

        for alarm in alarms where alarm.isEnabled && alarm.hour == hour && alarm.minute == minute {
            if let weekday = Weekday(rawValue: weekdayRaw) {
                if alarm.repeatDays.isEmpty || alarm.repeatDays.contains(weekday) {
                    lastTriggeredMinuteKey = minuteKey
                    triggerAlarm(alarm, isTestPreview: false)
                    break
                }
            }
        }
    }

    func handlePendingNotificationAlarm(modelContext: ModelContext) {
        guard let alarmID = pendingAlarmIDFromNotification else { return }
        pendingAlarmIDFromNotification = nil
        let store = AlarmStore(modelContext: modelContext)
        if let alarm = try? store.fetchAlarm(by: alarmID) {
            triggerAlarm(alarm, isTestPreview: false)
        }
    }

    func fetchModelsIfConnected() async {
        let provider = preferences.selectedAIProvider
        guard isProviderConnected(provider) else { return }
        if let models = try? await aiClient.fetchAvailableModels(
            for: provider,
            customBaseURL: preferences.customProviderBaseURL
        ), !models.isEmpty {
            availableModelsByProvider[provider] = models
        }
    }

    private static func checkConnection(
        provider: AIProvider,
        customBaseURL: String,
        keychain: KeychainManaging
    ) -> Bool {
        guard keychain.hasAPIKey(for: provider) else { return false }
        if provider == .custom {
            return !customBaseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return true
    }
}
