import Combine
import SwiftUI

struct RoutineMissionView: View {
    let session: ActiveAlarmSession
    let onVerifiedDismiss: (MissionCompletionToken) -> Void
    let onBack: () -> Void

    @State private var currentStepIndex: Int = 0
    @State private var remainingSeconds: Int = 15
    @State private var completedStepIDs: Set<UUID> = []
    @State private var isShowingFinalPhotoStep: Bool = false
    @State private var verifiedToken: MissionCompletionToken?

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var steps: [RoutineStep] {
        session.missionConfiguration.routineSteps
    }

    private var currentStep: RoutineStep? {
        guard currentStepIndex >= 0, currentStepIndex < steps.count else { return nil }
        return steps[currentStepIndex]
    }

    var body: some View {
        Group {
            if isShowingFinalPhotoStep {
                PhotoMissionView(
                    session: session,
                    onVerifiedDismiss: onVerifiedDismiss,
                    onBack: { isShowingFinalPhotoStep = false }
                )
            } else {
                routineChecklistContent
            }
        }
        .onAppear {
            if let first = steps.first {
                remainingSeconds = first.durationSeconds
            }
        }
        .onReceive(timer) { _ in
            guard !isShowingFinalPhotoStep, verifiedToken == nil else { return }
            if remainingSeconds > 0 {
                remainingSeconds -= 1
            }
        }
    }

    private var routineChecklistContent: some View {
        ZStack {
            RiseTheme.activeAlarmGradient.ignoresSafeArea()

            VStack(spacing: 20) {
                HStack {
                    Button(action: onBack) {
                        Image(systemName: "chevron.left")
                            .font(.headline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(.white.opacity(0.14)))
                    }
                    Spacer()
                    Text("Step \(min(currentStepIndex + 1, steps.count)) of \(steps.count)")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(RiseTheme.sunriseEnd)
                }

                ProgressView(value: Double(completedStepIDs.count), total: Double(max(1, steps.count)))
                    .tint(RiseTheme.sunriseEnd)

                if let token = verifiedToken {
                    Spacer()
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 64))
                        .foregroundStyle(RiseTheme.verifiedGreen)
                    Text("Morning Routine Complete!")
                        .font(.title2.bold())
                        .foregroundStyle(.white)
                    Text(token.reason)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.8))
                        .multilineTextAlignment(.center)
                    Spacer()
                    Button {
                        onVerifiedDismiss(token)
                    } label: {
                        Label("Dismiss Alarm", systemImage: "sun.max.fill")
                    }
                    .buttonStyle(PrimarySunriseButtonStyle())
                } else if let step = currentStep {
                    VStack(spacing: 14) {
                        Text(step.title)
                            .font(.system(size: 30, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)

                        Text(step.detail)
                            .font(.body)
                            .foregroundStyle(.white.opacity(0.82))
                            .multilineTextAlignment(.center)

                        ZStack {
                            Circle()
                                .stroke(.white.opacity(0.14), lineWidth: 10)
                                .frame(width: 136, height: 136)
                            Text("\(remainingSeconds)s")
                                .font(.system(size: 38, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(remainingSeconds == 0 ? RiseTheme.verifiedGreen : .white)
                        }
                        .padding(.vertical, 8)
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(.white.opacity(0.10)))

                    ScrollView {
                        VStack(spacing: 8) {
                            ForEach(Array(steps.enumerated()), id: \.element.id) { idx, item in
                                let isDone = completedStepIDs.contains(item.id)
                                let isActive = idx == currentStepIndex
                                HStack(spacing: 12) {
                                    Image(systemName: isDone ? "checkmark.circle.fill" : (isActive ? "circle.inset.filled" : "circle"))
                                        .foregroundStyle(isDone ? RiseTheme.verifiedGreen : (isActive ? RiseTheme.sunriseEnd : .white.opacity(0.4)))
                                    Text(item.title)
                                        .font(.subheadline.weight(isActive ? .semibold : .regular))
                                        .foregroundStyle(isDone ? .white.opacity(0.6) : .white)
                                    Spacer()
                                    Text("\(item.durationSeconds)s")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.white.opacity(0.6))
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(isActive ? 0.14 : 0.05)))
                            }
                        }
                    }

                    Button {
                        completeCurrentStep(step)
                    } label: {
                        Text(remainingSeconds > 0
                             ? "Complete Step in \(remainingSeconds)s"
                             : (currentStepIndex == steps.count - 1
                                ? (session.missionConfiguration.requirePhotoOnRoutineFinish ? "Continue to AI Wake-Up Photo" : "Finish Routine")
                                : "Complete Step & Next"))
                    }
                    .buttonStyle(PrimarySunriseButtonStyle(isDisabled: remainingSeconds > 0))
                    .disabled(remainingSeconds > 0)
                }
            }
            .padding(24)
        }
    }

    private func completeCurrentStep(_ step: RoutineStep) {
        completedStepIDs.insert(step.id)

        if currentStepIndex + 1 < steps.count {
            currentStepIndex += 1
            remainingSeconds = steps[currentStepIndex].durationSeconds
        } else {
            if session.missionConfiguration.requirePhotoOnRoutineFinish {
                isShowingFinalPhotoStep = true
            } else {
                verifiedToken = RoutineMissionVerifier.verify(
                    completedStepIDs: completedStepIDs,
                    alarmID: session.alarmID,
                    mission: session.missionConfiguration
                )
            }
        }
    }
}
