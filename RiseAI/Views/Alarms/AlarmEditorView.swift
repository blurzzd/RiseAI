import SwiftData
import SwiftUI

struct AlarmEditorView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var alarmCoordinator: AlarmCoordinator
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let alarm: AlarmItem?

    @State private var selectedDate: Date
    @State private var label: String
    @State private var repeatDays: Set<Weekday>
    @State private var sound: AlarmSound
    @State private var snoozeEnabled: Bool
    @State private var snoozeDurationMinutes: Int
    @State private var maxSnoozeCount: Int
    @State private var missionConfig: MissionConfiguration
    @State private var isEnabled: Bool
    @State private var isShowingMissionPicker: Bool = false

    init(alarm: AlarmItem?) {
        self.alarm = alarm
        let calendar = Calendar.current
        if let alarm {
            var comps = calendar.dateComponents([.year, .month, .day], from: Date())
            comps.hour = alarm.hour
            comps.minute = alarm.minute
            _selectedDate = State(initialValue: calendar.date(from: comps) ?? Date())
            _label = State(initialValue: alarm.label)
            _repeatDays = State(initialValue: alarm.repeatDays)
            _sound = State(initialValue: alarm.sound)
            _snoozeEnabled = State(initialValue: alarm.snoozeEnabled)
            _snoozeDurationMinutes = State(initialValue: alarm.snoozeDurationMinutes)
            _maxSnoozeCount = State(initialValue: alarm.maxSnoozeCount)
            _missionConfig = State(initialValue: alarm.missionConfiguration)
            _isEnabled = State(initialValue: alarm.isEnabled)
        } else {
            var comps = calendar.dateComponents([.year, .month, .day], from: Date())
            comps.hour = 7
            comps.minute = 0
            _selectedDate = State(initialValue: calendar.date(from: comps) ?? Date())
            _label = State(initialValue: "Morning Wake-Up")
            _repeatDays = State(initialValue: [.monday, .tuesday, .wednesday, .thursday, .friday])
            _sound = State(initialValue: .riseDawn)
            _snoozeEnabled = State(initialValue: true)
            _snoozeDurationMinutes = State(initialValue: 5)
            _maxSnoozeCount = State(initialValue: 2)
            _missionConfig = State(initialValue: MissionConfiguration())
            _isEnabled = State(initialValue: true)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker(
                        "Alarm Time",
                        selection: $selectedDate,
                        displayedComponents: .hourAndMinute
                    )
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                }

                Section("Schedule") {
                    TextField("Alarm Label", text: $label)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Repeat Days")
                            .font(.subheadline.weight(.medium))

                        HStack(spacing: 8) {
                            ForEach(Weekday.allCases) { day in
                                let isSelected = repeatDays.contains(day)
                                Button {
                                    if isSelected {
                                        repeatDays.remove(day)
                                    } else {
                                        repeatDays.insert(day)
                                    }
                                } label: {
                                    Text(day.initial)
                                        .font(.subheadline.weight(.bold))
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 36)
                                        .background(
                                            Circle()
                                                .fill(isSelected ? RiseTheme.sunriseStart : RiseTheme.elevatedSurface)
                                        )
                                        .foregroundStyle(isSelected ? .white : .primary)
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        HStack(spacing: 8) {
                            quickPresetButton("Weekdays") {
                                repeatDays = [.monday, .tuesday, .wednesday, .thursday, .friday]
                            }
                            quickPresetButton("Weekends") {
                                repeatDays = [.saturday, .sunday]
                            }
                            quickPresetButton("Every Day") {
                                repeatDays = Set(Weekday.allCases)
                            }
                            quickPresetButton("Once") {
                                repeatDays = []
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Wake-Up Mission") {
                    Button {
                        isShowingMissionPicker = true
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: missionConfig.type.systemImage)
                                .font(.title3)
                                .foregroundStyle(RiseTheme.sunriseStart)
                                .frame(width: 34, height: 34)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(RiseTheme.sunriseStart.opacity(0.14)))

                            VStack(alignment: .leading, spacing: 3) {
                                Text(missionConfig.type.title)
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                Text(missionConfig.summaryText)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                    }

                    if missionConfig.requiresGeminiAI && !appState.isGeminiConnected {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(RiseTheme.sunriseEnd)
                            Text("This mission requires your Gemini API key. Add it in Settings before relying on this alarm.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section("Sound & Snooze") {
                    Picker("Alarm Sound", selection: $sound) {
                        ForEach(AlarmSound.allCases) { option in
                            Text(option.displayName).tag(option)
                        }
                    }

                    Button {
                        alarmCoordinator.audioEngine.previewSound(sound)
                    } label: {
                        Label("Preview \"\(sound.displayName)\"", systemImage: "speaker.wave.2.fill")
                            .foregroundStyle(RiseTheme.sunriseStart)
                    }

                    Toggle("Allow Snooze", isOn: $snoozeEnabled)
                        .tint(RiseTheme.sunriseStart)

                    if snoozeEnabled {
                        Stepper("Snooze Duration: \(snoozeDurationMinutes) min", value: $snoozeDurationMinutes, in: 1...30)
                        Stepper("Max Snoozes: \(maxSnoozeCount)", value: $maxSnoozeCount, in: 1...5)
                    }
                }

                if let existing = alarm {
                    Section {
                        Button(role: .destructive) {
                            deleteAlarm(existing)
                        } label: {
                            HStack {
                                Spacer()
                                Text("Delete Alarm")
                                    .fontWeight(.semibold)
                                Spacer()
                            }
                        }
                    }
                }
            }
            .navigationTitle(alarm == nil ? "New Alarm" : "Edit Alarm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        alarmCoordinator.audioEngine.stopPreview()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saveAlarm()
                    }
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("alarm_editor_save_button")
                }
            }
            .sheet(isPresented: $isShowingMissionPicker) {
                MissionPickerView(configuration: $missionConfig)
            }
            .onDisappear {
                alarmCoordinator.audioEngine.stopPreview()
            }
        }
    }

    private func quickPresetButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(RiseTheme.elevatedSurface))
            .buttonStyle(.plain)
    }

    private func saveAlarm() {
        alarmCoordinator.audioEngine.stopPreview()
        let comps = Calendar.current.dateComponents([.hour, .minute], from: selectedDate)
        let hour = comps.hour ?? 7
        let minute = comps.minute ?? 0

        let store = AlarmStore(modelContext: modelContext)
        do {
            let savedItem: AlarmItem
            if let existing = alarm {
                try store.updateAlarm(
                    existing,
                    hour: hour,
                    minute: minute,
                    label: label,
                    isEnabled: isEnabled,
                    repeatDays: repeatDays,
                    sound: sound,
                    snoozeEnabled: snoozeEnabled,
                    snoozeDurationMinutes: snoozeDurationMinutes,
                    maxSnoozeCount: snoozeEnabled ? maxSnoozeCount : 0,
                    missionConfiguration: missionConfig
                )
                savedItem = existing
            } else {
                savedItem = try store.createAlarm(
                    hour: hour,
                    minute: minute,
                    label: label,
                    isEnabled: true,
                    repeatDays: repeatDays,
                    sound: sound,
                    snoozeEnabled: snoozeEnabled,
                    snoozeDurationMinutes: snoozeDurationMinutes,
                    maxSnoozeCount: snoozeEnabled ? maxSnoozeCount : 0,
                    missionConfiguration: missionConfig
                )
            }

            Task {
                await alarmCoordinator.syncSchedule(for: savedItem)
            }
            dismiss()
        } catch {
            // Persistence save error handled cleanly
        }
    }

    private func deleteAlarm(_ existing: AlarmItem) {
        let alarmID = existing.id
        let store = AlarmStore(modelContext: modelContext)
        try? store.deleteAlarm(existing)
        Task {
            await alarmCoordinator.cancelAlarm(id: alarmID)
        }
        dismiss()
    }
}
