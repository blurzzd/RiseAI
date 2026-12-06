import SwiftUI

struct MissionPickerView: View {
    @Binding var configuration: MissionConfiguration
    @Environment(\.dismiss) private var dismiss

    @State private var newStepTitle: String = ""
    @State private var newStepDetail: String = ""
    @State private var newStepDuration: Int = 20

    var body: some View {
        NavigationStack {
            Form {
                ForEach(MissionCategory.allCases) { category in
                    let types = MissionType.allCases.filter { $0.category == category }
                    Section {
                        ForEach(types) { type in
                            Button {
                                configuration.type = type
                                if type == .physicalActivity {
                                    configuration.targetRepetitions = configuration.difficulty.defaultRepetitions
                                }
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: type.systemImage)
                                        .font(.title3)
                                        .foregroundStyle(configuration.type == type ? RiseTheme.sunriseStart : .secondary)
                                        .frame(width: 30)

                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 6) {
                                            Text(type.title)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(.primary)
                                            if type.requiresGeminiPhoto {
                                                Text("AI Photo")
                                                    .font(.caption2.weight(.bold))
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(Capsule().fill(RiseTheme.sunriseStart.opacity(0.15)))
                                                    .foregroundStyle(RiseTheme.sunriseStart)
                                            }
                                        }
                                        Text(type.shortDescription)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }

                                    Spacer()

                                    if configuration.type == type {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(RiseTheme.sunriseStart)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    } header: {
                        Label(category.title, systemImage: category.systemImage)
                    }
                }

                Section("Verification Difficulty") {
                    Picker("Difficulty", selection: $configuration.difficulty) {
                        ForEach(MissionDifficulty.allCases) { level in
                            Text(level.title).tag(level)
                        }
                    }
                    .pickerStyle(.segmented)

                    HStack {
                        Text(configuration.requiresGeminiAI ? "Minimum AI Confidence" : "Motion Sensitivity")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(configuration.requiresGeminiAI
                             ? "\(Int((configuration.difficulty.minimumConfidence * 100).rounded()))%"
                             : String(format: "%.2f G", configuration.difficulty.motionThresholdG))
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(RiseTheme.sunriseStart)
                    }
                }

                missionCustomizationSection
            }
            .navigationTitle("Select Mission")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }

    @ViewBuilder
    private var missionCustomizationSection: some View {
        switch configuration.type {
        case .outdoorSky, .outdoorScene, .naturalSurroundings:
            Section("AI Verification Criteria") {
                Text("Requires a freshly captured live camera photograph. Your AI provider evaluates genuine outdoor depth, lighting, and context, rejecting ceilings, indoor walls, or screens.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

        case .householdObject:
            Section("Target Object") {
                TextField("Object name (e.g. Coffee Mug)", text: $configuration.targetObject)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(MissionConfiguration.presetObjects, id: \.self) { preset in
                            Button(preset) {
                                configuration.targetObject = preset
                            }
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(configuration.targetObject == preset ? RiseTheme.sunriseStart.opacity(0.2) : RiseTheme.elevatedSurface))
                            .foregroundStyle(configuration.targetObject == preset ? RiseTheme.sunriseStart : .primary)
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

        case .anotherRoomObject:
            Section("Room & Object") {
                TextField("Target Room (e.g. Kitchen)", text: $configuration.targetRoom)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(MissionConfiguration.presetRooms, id: \.self) { room in
                            Button(room) {
                                configuration.targetRoom = room
                            }
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(configuration.targetRoom == room ? RiseTheme.sunriseStart.opacity(0.2) : RiseTheme.elevatedSurface))
                            .foregroundStyle(configuration.targetRoom == room ? RiseTheme.sunriseStart : .primary)
                            .buttonStyle(.plain)
                        }
                    }
                }

                TextField("Target Object (e.g. Sink, Kettle)", text: $configuration.targetObject)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(MissionConfiguration.presetObjects, id: \.self) { preset in
                            Button(preset) {
                                configuration.targetObject = preset
                            }
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(configuration.targetObject == preset ? RiseTheme.sunriseStart.opacity(0.2) : RiseTheme.elevatedSurface))
                            .foregroundStyle(configuration.targetObject == preset ? RiseTheme.sunriseStart : .primary)
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

        case .physicalActivity:
            Section("Physical Activity Settings") {
                Picker("Exercise", selection: $configuration.exerciseType) {
                    ForEach(PhysicalExerciseType.allCases) { exercise in
                        Text(exercise.title).tag(exercise)
                    }
                }

                Stepper(
                    "Target: \(configuration.targetRepetitions) \(configuration.exerciseType.unitLabel)",
                    value: $configuration.targetRepetitions,
                    in: 5...100,
                    step: 5
                )

                Text(configuration.exerciseType.instructions)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

        case .morningRoutine:
            Section("Morning Routine Steps") {
                ForEach(configuration.routineSteps) { step in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(step.title)
                                .font(.subheadline.weight(.semibold))
                            Text(step.detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(step.durationSeconds)s")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .onDelete { offsets in
                    if configuration.routineSteps.count > 1 {
                        configuration.routineSteps.remove(atOffsets: offsets)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    TextField("Add custom step title", text: $newStepTitle)
                    TextField("Short instruction", text: $newStepDetail)
                    HStack {
                        Stepper("Duration: \(newStepDuration)s", value: $newStepDuration, in: 5...180, step: 5)
                        Button("Add") {
                            let title = newStepTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !title.isEmpty else { return }
                            let detail = newStepDetail.trimmingCharacters(in: .whitespacesAndNewlines)
                            configuration.routineSteps.append(
                                RoutineStep(
                                    title: title,
                                    detail: detail.isEmpty ? "Complete this step to move on." : detail,
                                    durationSeconds: newStepDuration
                                )
                            )
                            newStepTitle = ""
                            newStepDetail = ""
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(RiseTheme.sunriseStart)
                    }
                }

                Toggle("Require AI Wake-Up Photo at End", isOn: $configuration.requirePhotoOnRoutineFinish)
                    .tint(RiseTheme.sunriseStart)
            }

        case .visualChallenge:
            Section("Visual Challenge Prompt") {
                TextField("Describe what the camera must verify", text: $configuration.visualChallengePrompt, axis: .vertical)
                    .lineLimit(2...4)

                ForEach(MissionConfiguration.presetVisualChallenges, id: \.self) { preset in
                    Button {
                        configuration.visualChallengePrompt = preset
                    } label: {
                        HStack {
                            Text(preset)
                                .font(.caption)
                                .foregroundStyle(.primary)
                            Spacer()
                            if configuration.visualChallengePrompt == preset {
                                Image(systemName: "checkmark")
                                    .font(.caption.bold())
                                    .foregroundStyle(RiseTheme.sunriseStart)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
