import SwiftUI

struct PhysicalMissionView: View {
    @EnvironmentObject private var preferences: UserPreferencesStore

    let session: ActiveAlarmSession
    let onVerifiedDismiss: (MissionCompletionToken) -> Void
    let onBack: () -> Void

    @StateObject private var tracker = MotionActivityTracker()
    @State private var verifiedToken: MissionCompletionToken?

    private var mission: MissionConfiguration {
        session.missionConfiguration
    }

    var body: some View {
        ZStack {
            RiseTheme.activeAlarmGradient.ignoresSafeArea()

            VStack(spacing: 24) {
                HStack {
                    Button(action: onBack) {
                        Image(systemName: "chevron.left")
                            .font(.headline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(.white.opacity(0.14)))
                    }
                    Spacer()
                    Text(mission.difficulty.title.uppercased())
                        .font(.caption.weight(.bold))
                        .foregroundStyle(RiseTheme.sunriseEnd)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(.white.opacity(0.12)))
                }

                VStack(spacing: 6) {
                    Text(mission.exerciseType.title)
                        .font(.title.bold())
                        .foregroundStyle(.white)
                    Text(mission.exerciseType.instructions)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.8))
                        .multilineTextAlignment(.center)
                }

                Spacer()

                ZStack {
                    Circle()
                        .stroke(.white.opacity(0.14), lineWidth: 16)
                        .frame(width: 230, height: 230)

                    Circle()
                        .trim(from: 0, to: tracker.progress)
                        .stroke(
                            verifiedToken != nil ? AnyShapeStyle(RiseTheme.verifiedGreen) : AnyShapeStyle(RiseTheme.sunriseGradient),
                            style: StrokeStyle(lineWidth: 16, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .frame(width: 230, height: 230)
                        .animation(.spring(response: 0.35), value: tracker.completedReps)

                    VStack(spacing: 6) {
                        Text("\(tracker.completedReps)")
                            .font(.system(size: 64, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                        Text("of \(mission.targetRepetitions) \(mission.exerciseType.unitLabel)")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                }

                VStack(spacing: 8) {
                    HStack {
                        Text("Sensor Motion Level")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.7))
                        Spacer()
                        Text(tracker.isTracking ? "Live CoreMotion" : (verifiedToken != nil ? "Completed" : "Inactive"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(verifiedToken != nil ? RiseTheme.verifiedGreen : RiseTheme.sunriseEnd)
                    }

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.15))
                            Capsule()
                                .fill(RiseTheme.sunriseGradient)
                                .frame(width: max(8, geo.size.width * CGFloat(tracker.liveIntensity)))
                                .animation(.linear(duration: 0.08), value: tracker.liveIntensity)
                        }
                    }
                    .frame(height: 8)
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white.opacity(0.10)))

                if let statusMsg = tracker.sensorStatusMessage {
                    Text(statusMsg)
                        .font(.caption)
                        .foregroundStyle(RiseTheme.sunriseEnd)
                        .multilineTextAlignment(.center)
                }

                Spacer()

                if let token = verifiedToken {
                    Button {
                        onVerifiedDismiss(token)
                    } label: {
                        Label("Dismiss Alarm", systemImage: "checkmark.circle.fill")
                    }
                    .buttonStyle(PrimarySunriseButtonStyle())
                } else {
                    Text("Keep moving — alarm dismiss unlocks automatically at \(mission.targetRepetitions) \(mission.exerciseType.unitLabel).")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.75))
                        .multilineTextAlignment(.center)
                }
            }
            .padding(24)
        }
        .onAppear {
            tracker.startTracking(
                exercise: mission.exerciseType,
                difficulty: mission.difficulty,
                targetReps: mission.targetRepetitions,
                hapticsEnabled: preferences.hapticsEnabled
            )
        }
        .onDisappear {
            tracker.stopTracking()
        }
        .onChange(of: tracker.completedReps) { _, newValue in
            if verifiedToken == nil,
               let token = PhysicalMissionVerifier.verify(
                completedReps: newValue,
                alarmID: session.alarmID,
                mission: mission
               ) {
                verifiedToken = token
            }
        }
    }
}
