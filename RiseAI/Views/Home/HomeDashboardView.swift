import Combine
import SwiftData
import SwiftUI

struct HomeDashboardView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var preferences: UserPreferencesStore
    @EnvironmentObject private var alarmCoordinator: AlarmCoordinator
    @Environment(\.modelContext) private var modelContext

    @Query(sort: [SortDescriptor(\AlarmItem.hour), SortDescriptor(\AlarmItem.minute)])
    private var alarms: [AlarmItem]

    @Query(sort: [SortDescriptor(\MissionHistoryRecord.completedAt, order: .reverse)])
    private var history: [MissionHistoryRecord]

    @State private var currentTime: Date = Date()
    @State private var isPresentingQuickCreate: Bool = false
    @State private var editingAlarm: AlarmItem?

    private let clockTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var nextScheduled: (alarm: AlarmItem, fireDate: Date)? {
        AlarmStore.nextScheduledAlarm(from: alarms, after: currentTime)
    }

    private var stats: AlarmStatisticsSnapshot {
        AlarmStore.computeStatistics(from: history, referenceDate: currentTime)
    }

    private var activeAlarms: [AlarmItem] {
        alarms.filter(\.isEnabled)
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    liveClockHeader
                    nextAlarmHeroCard
                    metricsRow
                    activeAlarmsSection
                    recentHistorySection
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .background(RiseTheme.background.ignoresSafeArea())
            .navigationTitle("RiseAI")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isPresentingQuickCreate = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                            .foregroundStyle(RiseTheme.sunriseStart)
                    }
                    .accessibilityLabel("Create Alarm")
                    .accessibilityIdentifier("home_quick_create_alarm_button")
                }
            }
            .sheet(isPresented: $isPresentingQuickCreate) {
                AlarmEditorView(alarm: nil)
            }
            .sheet(item: $editingAlarm) { alarm in
                AlarmEditorView(alarm: alarm)
            }
            .onReceive(clockTimer) { now in
                currentTime = now
            }
        }
    }

    private var liveClockHeader: some View {
        HStack(alignment: .lastTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text(currentTime.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                Text(currentTime.formatted(date: .omitted, time: .shortened))
                    .font(.system(size: 46, weight: .bold, design: .rounded))
                    .monospacedDigit()
            }
            Spacer()
            geminiStatusChip
        }
        .padding(.top, 4)
    }

    private var geminiStatusChip: some View {
        Button {
            appState.selectedTab = .settings
        } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(appState.isAIConnected ? RiseTheme.verifiedGreen : RiseTheme.sunriseEnd)
                    .frame(width: 8, height: 8)
                Text(appState.isAIConnected
                     ? L10n.fmt("%@ Ready", preferences.selectedAIProvider.shortName)
                     : L10n.tr("Set API Key"))
                    .font(.caption.weight(.semibold))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                Capsule()
                    .fill(RiseTheme.surface)
                    .overlay(Capsule().strokeBorder(RiseTheme.hairlineBorder, lineWidth: 1))
            )
        }
        .buttonStyle(.plain)
    }

    private var nextAlarmHeroCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let next = nextScheduled {
                HStack {
                    Label("Next Wake-Up", systemImage: "sunrise.fill")
                        .font(.caption.weight(.bold))
                        .textCase(.uppercase)
                        .foregroundStyle(.white.opacity(0.9))
                    Spacer()
                    Text(countdownText(until: next.fireDate))
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(.white.opacity(0.2)))
                        .foregroundStyle(.white)
                }

                HStack(alignment: .firstTextBaseline) {
                    Text(next.alarm.formattedTime)
                        .font(.system(size: 42, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .monospacedDigit()
                    Spacer()
                    Text(next.alarm.repeatSummary)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white.opacity(0.88))
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(next.alarm.label)
                        .font(.headline)
                        .foregroundStyle(.white)
                    Label(next.alarm.missionConfiguration.summaryText, systemImage: next.alarm.missionConfiguration.type.systemImage)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.9))
                }

                HStack(spacing: 10) {
                    Button {
                        appState.triggerAlarm(next.alarm, isTestPreview: true)
                    } label: {
                        Label("Test Mission Now", systemImage: "play.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(RiseTheme.sunriseStart)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
                    }
                    .buttonStyle(.plain)

                    Button {
                        editingAlarm = next.alarm
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.2)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Edit Next Alarm")
                }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Label("No Active Alarms", systemImage: "moon.stars.fill")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text("Create your first AI-verified wake-up alarm and build an unstoppable morning streak.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.9))
                    Button {
                        isPresentingQuickCreate = true
                    } label: {
                        Label("Create Wake-Up Alarm", systemImage: "plus")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(RiseTheme.sunriseStart)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(RiseTheme.sunriseGradient)
                .shadow(color: RiseTheme.sunriseStart.opacity(0.32), radius: 18, y: 10)
        )
    }

    private var metricsRow: some View {
        HStack(spacing: 12) {
            metricTile(
                icon: "flame.fill",
                tint: RiseTheme.sunriseStart,
                value: "\(stats.currentStreakDays)",
                label: "Day Streak"
            )
            metricTile(
                icon: "checkmark.seal.fill",
                tint: RiseTheme.verifiedGreen,
                value: "\(stats.totalMissionsCompleted)",
                label: "Verified"
            )
            metricTile(
                icon: "alarm.fill",
                tint: RiseTheme.skyBlue,
                value: "\(activeAlarms.count)",
                label: "Active"
            )
        }
    }

    private func metricTile(icon: String, tint: Color, value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.headline)
                .foregroundStyle(tint)
            Text(value)
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .monospacedDigit()
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .riseCard(padding: 14)
    }

    private var activeAlarmsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Active Alarms")
                    .font(.headline)
                Spacer()
                Button("See All") {
                    appState.selectedTab = .alarms
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(RiseTheme.sunriseStart)
            }

            if activeAlarms.isEmpty {
                HStack {
                    Text("No active alarms enabled.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Add") {
                        isPresentingQuickCreate = true
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(RiseTheme.sunriseStart)
                }
                .riseCard(padding: 16)
            } else {
                ForEach(activeAlarms.prefix(3)) { alarm in
                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(alarm.formattedTime)
                                    .font(.system(size: 24, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                Text(alarm.label)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            MissionBadgeView(mission: alarm.missionConfiguration)
                        }
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { alarm.isEnabled },
                            set: { newValue in
                                let store = AlarmStore(modelContext: modelContext)
                                try? store.setEnabled(alarm, isEnabled: newValue)
                                Task { await alarmCoordinator.syncSchedule(for: alarm) }
                            }
                        ))
                        .labelsHidden()
                        .tint(RiseTheme.sunriseStart)
                    }
                    .riseCard(padding: 16)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        editingAlarm = alarm
                    }
                }
            }
        }
    }

    private var recentHistorySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Recent Missions")
                    .font(.headline)
                Spacer()
                Button("Stats") {
                    appState.selectedTab = .stats
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(RiseTheme.sunriseStart)
            }

            if history.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("No verified wake-ups yet")
                        .font(.subheadline.weight(.semibold))
                    Text("Complete your first mission when an alarm fires — or tap Test Mission Now — to begin tracking your streak.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .riseCard(padding: 16)
            } else {
                ForEach(history.prefix(4)) { item in
                    HStack(spacing: 12) {
                        Image(systemName: item.missionType.systemImage)
                            .font(.headline)
                            .foregroundStyle(RiseTheme.verifiedGreen)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(RiseTheme.verifiedGreen.opacity(0.14)))

                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.alarmLabel)
                                .font(.subheadline.weight(.semibold))
                            Text(item.verificationReason)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }

                        Spacer()

                        VStack(alignment: .trailing, spacing: 2) {
                            Text(item.completedAt.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Text("\(Int((item.confidence * 100).rounded()))%")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(RiseTheme.verifiedGreen)
                        }
                    }
                    .riseCard(padding: 14)
                }
            }
        }
    }

    private func countdownText(until date: Date) -> String {
        let interval = max(0, Int(date.timeIntervalSince(currentTime)))
        let hours = interval / 3600
        let minutes = (interval % 3600) / 60
        if hours > 0 {
            return L10n.fmt("in %dh %dm", hours, minutes)
        }
        return L10n.fmt("in %dm", max(1, minutes))
    }
}
