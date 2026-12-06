import SwiftUI
import UIKit

struct PhotoMissionView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var preferences: UserPreferencesStore

    let session: ActiveAlarmSession
    let onVerifiedDismiss: (MissionCompletionToken) -> Void
    let onBack: () -> Void

    private enum Phase {
        case capturing
        case verifying
        case result(PhotoVerificationResult)
    }

    @State private var phase: Phase = .capturing
    @State private var attemptsCount: Int = 0
    @State private var isShowingKeySheet: Bool = false
    @State private var verifier: PhotoMissionVerifier?

    var body: some View {
        Group {
            switch phase {
            case .capturing:
                LiveCameraCaptureView(
                    mission: session.missionConfiguration,
                    providerName: preferences.selectedAIProvider.displayName,
                    onCaptured: { image in
                        Task { await processAndVerify(image: image) }
                    },
                    onBack: onBack
                )

            case .verifying:
                verifyingOverlay

            case .result(let result):
                VerificationResultView(
                    outcome: result.outcome,
                    completionToken: result.completionToken,
                    mission: session.missionConfiguration,
                    providerName: preferences.selectedAIProvider.displayName,
                    attemptsCount: attemptsCount,
                    onRetry: {
                        phase = .capturing
                    },
                    onDismissAlarm: onVerifiedDismiss,
                    onOpenAPIKeySetup: {
                        isShowingKeySheet = true
                    }
                )
            }
        }
        .sheet(isPresented: $isShowingKeySheet) {
            NavigationStack {
                ScrollView {
                    GeminiSetupCard()
                        .padding(20)
                }
                .background(RiseTheme.background.ignoresSafeArea())
                .navigationTitle("AI Provider Setup")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { isShowingKeySheet = false }
                    }
                }
            }
        }
        .onAppear {
            if verifier == nil {
                verifier = PhotoMissionVerifier(aiClient: appState.aiClient)
            }
        }
    }

    private var verifyingOverlay: some View {
        let config = preferences.activeAIConfiguration
        return ZStack {
            RiseTheme.activeAlarmGradient.ignoresSafeArea()
            VStack(spacing: 22) {
                ProgressView()
                    .scaleEffect(1.5)
                    .tint(RiseTheme.sunriseEnd)

                Text(L10n.fmt("Verifying with %@...", config.provider.displayName))
                    .font(.title3.bold())
                    .foregroundStyle(.white)

                Text(L10n.fmt(
                    "Analyzing your live photograph against \"%@\" using %@.",
                    session.missionConfiguration.instructionHeadline,
                    config.modelID
                ))
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.8))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            }
        }
    }

    private func processAndVerify(image: UIImage) async {
        attemptsCount += 1
        phase = .verifying

        let activeVerifier = verifier ?? PhotoMissionVerifier(aiClient: appState.aiClient)
        verifier = activeVerifier

        do {
            let capture = try ImageProcessor.processCapturedImage(
                image,
                sessionID: session.id,
                capturedAt: Date(),
                generateThumbnail: preferences.savePhotoHistory
            )

            let result = await activeVerifier.verify(
                capture: capture,
                alarmID: session.alarmID,
                mission: session.missionConfiguration,
                configuration: preferences.activeAIConfiguration,
                sessionID: session.id,
                sessionStartedAt: session.startedAt,
                attemptsCount: attemptsCount
            )
            phase = .result(result)
        } catch {
            let failed = PhotoVerificationResult(
                outcome: .networkError(message: error.localizedDescription),
                completionToken: nil
            )
            phase = .result(failed)
        }
    }
}
