import Combine
import SwiftData
import SwiftUI

struct ActiveAlarmView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext

    let session: ActiveAlarmSession

    @State private var isExecutingMission: Bool = false
    @State private var pulseScale: CGFloat = 1.0
    @State private var now: Date = Date()

    private let clockTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Group {
            if isExecutingMission {
                missionRunnerView
            } else {
                ringingLandingView
            }
        }
        .onReceive(clockTimer) { date in
            now = date
        }
    }

    private var ringingLandingView: some View {
        ZStack {
            RiseTheme.activeAlarmGradient.ignoresSafeArea()

            VStack(spacing: 24) {
                HStack {
                    if session.isTestPreview {
                        Button("End Test Preview") {
                            appState.alarmCoordinator.audioEngine.stopAlarmPlayback()
                            appState.activeAlarmSession = nil
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(.white.opacity(0.16)))
                    } else {
                        Label("MISSION LOCKED", systemImage: "lock.fill")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(RiseTheme.sunriseEnd)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(.white.opacity(0.14)))
                    }
                    Spacer()
                }

                Spacer()

                ZStack {
                    Circle()
                        .fill(RiseTheme.sunriseStart.opacity(0.18))
                        .frame(width: 210, height: 210)
                        .scaleEffect(pulseScale)
                    Circle()
                        .fill(RiseTheme.sunriseStart.opacity(0.28))
                        .frame(width: 148, height: 148)
                        .scaleEffect(pulseScale * 0.96)
                    Image(systemName: session.missionConfiguration.type.systemImage)
                        .font(.system(size: 54, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .onAppear {
                    withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) {
                        pulseScale = 1.16
                    }
                }

                VStack(spacing: 8) {
                    Text(now.formatted(date: .omitted, time: .shortened))
                        .font(.system(size: 62, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)

                    Text(session.alarmLabel)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.95))

                    Text(session.missionConfiguration.instructionHeadline)
                        .font(.subheadline)
                        .foregroundStyle(RiseTheme.sunriseEnd)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                }

                Spacer()

                VStack(spacing: 12) {
                    Button {
                        isExecutingMission = true
                    } label: {
                        Label("Begin Wake-Up Mission", systemImage: "arrow.right.circle.fill")
                    }
                    .buttonStyle(PrimarySunriseButtonStyle())
                    .accessibilityIdentifier("begin_mission_button")

                    if session.canSnooze {
                        Button {
                            Task {
                                await appState.snoozeActiveAlarm(modelContext: modelContext)
                            }
                        } label: {
                            Text("Snooze \(session.snoozeDurationMinutes) min (\(session.remainingSnoozes) left)")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.85))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white.opacity(0.12)))
                        }
                        .buttonStyle(.plain)
                    } else {
                        Text("Snooze disabled — complete your mission to turn off the alarm.")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.68))
                            .multilineTextAlignment(.center)
                    }
                }
            }
            .padding(24)
        }
    }

    @ViewBuilder
    private var missionRunnerView: some View {
        switch session.missionConfiguration.type {
        case .outdoorSky, .outdoorScene, .naturalSurroundings,
             .householdObject, .anotherRoomObject, .visualChallenge:
            PhotoMissionView(
                session: session,
                onVerifiedDismiss: { token in
                    Task {
                        _ = await appState.dismissActiveAlarm(with: token, modelContext: modelContext)
                    }
                },
                onBack: { isExecutingMission = false }
            )

        case .physicalActivity:
            PhysicalMissionView(
                session: session,
                onVerifiedDismiss: { token in
                    Task {
                        _ = await appState.dismissActiveAlarm(with: token, modelContext: modelContext)
                    }
                },
                onBack: { isExecutingMission = false }
            )

        case .morningRoutine:
            RoutineMissionView(
                session: session,
                onVerifiedDismiss: { token in
                    Task {
                        _ = await appState.dismissActiveAlarm(with: token, modelContext: modelContext)
                    }
                },
                onBack: { isExecutingMission = false }
            )
        }
    }
}
