import SwiftData
import SwiftUI

struct AlarmListView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var alarmCoordinator: AlarmCoordinator
    @Environment(\.modelContext) private var modelContext

    @Query(sort: [SortDescriptor(\AlarmItem.hour), SortDescriptor(\AlarmItem.minute)])
    private var alarms: [AlarmItem]

    @State private var isCreatingAlarm: Bool = false
    @State private var editingAlarm: AlarmItem?

    var body: some View {
        NavigationStack {
            Group {
                if alarms.isEmpty {
                    emptyState
                } else {
                    List {
                        ForEach(alarms) { alarm in
                            alarmRow(alarm)
                                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button(role: .destructive) {
                                        deleteAlarm(alarm)
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                                .swipeActions(edge: .leading, allowsFullSwipe: false) {
                                    Button {
                                        appState.triggerAlarm(alarm, isTestPreview: true)
                                    } label: {
                                        Label("Test", systemImage: "play.fill")
                                    }
                                    .tint(RiseTheme.sunriseStart)
                                }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
            .background(RiseTheme.background.ignoresSafeArea())
            .navigationTitle("Alarms")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isCreatingAlarm = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                            .foregroundStyle(RiseTheme.sunriseStart)
                    }
                    .accessibilityLabel("New Alarm")
                    .accessibilityIdentifier("alarms_add_button")
                }
            }
            .sheet(isPresented: $isCreatingAlarm) {
                AlarmEditorView(alarm: nil)
            }
            .sheet(item: $editingAlarm) { alarm in
                AlarmEditorView(alarm: alarm)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "alarm.waves.left.and.right.fill")
                .font(.system(size: 54))
                .foregroundStyle(RiseTheme.sunriseGradient)
            Text("No Alarms Yet")
                .font(.title2.bold())
            Text("Add an alarm with an AI sky photo, household object, physical reps, or morning routine mission.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 36)

            Button {
                isCreatingAlarm = true
            } label: {
                Label("Create Your First Alarm", systemImage: "plus")
            }
            .buttonStyle(PrimarySunriseButtonStyle())
            .padding(.horizontal, 36)
            .padding(.top, 8)
            Spacer()
        }
    }

    private func alarmRow(_ alarm: AlarmItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(alarm.formattedTime)
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(alarm.isEnabled ? .primary : .secondary)

                    Text(alarm.label)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(alarm.isEnabled ? .primary : .secondary)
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

            HStack(spacing: 8) {
                MissionBadgeView(mission: alarm.missionConfiguration)

                Spacer()

                Label(alarm.sound.displayName, systemImage: "speaker.wave.2.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 6) {
                ForEach(Weekday.allCases) { day in
                    let selected = alarm.repeatDays.contains(day)
                    Text(day.initial)
                        .font(.caption2.weight(.bold))
                        .frame(width: 24, height: 24)
                        .background(
                            Circle()
                                .fill(selected ? RiseTheme.sunriseStart.opacity(alarm.isEnabled ? 0.20 : 0.10) : RiseTheme.elevatedSurface)
                        )
                        .foregroundStyle(selected ? (alarm.isEnabled ? RiseTheme.sunriseStart : .secondary) : .secondary.opacity(0.6))
                }

                Spacer()

                Button {
                    appState.triggerAlarm(alarm, isTestPreview: true)
                } label: {
                    Label("Test", systemImage: "play.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(RiseTheme.sunriseStart)
                }
                .buttonStyle(.plain)
            }
        }
        .riseCard(padding: 16)
        .opacity(alarm.isEnabled ? 1.0 : 0.78)
        .contentShape(Rectangle())
        .onTapGesture {
            editingAlarm = alarm
        }
    }

    private func deleteAlarm(_ alarm: AlarmItem) {
        let alarmID = alarm.id
        let store = AlarmStore(modelContext: modelContext)
        try? store.deleteAlarm(alarm)
        Task {
            await alarmCoordinator.cancelAlarm(id: alarmID)
        }
    }
}
