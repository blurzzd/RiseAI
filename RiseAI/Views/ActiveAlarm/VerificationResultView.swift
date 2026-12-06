import SwiftUI

struct VerificationResultView: View {
    let outcome: VerificationOutcome
    let completionToken: MissionCompletionToken?
    let mission: MissionConfiguration
    var providerName: String = AIProvider.gemini.displayName
    let attemptsCount: Int
    let onRetry: () -> Void
    let onDismissAlarm: (MissionCompletionToken) -> Void
    let onOpenAPIKeySetup: () -> Void

    var body: some View {
        ZStack {
            RiseTheme.activeAlarmGradient.ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer()

                statusIcon

                VStack(spacing: 10) {
                    Text(headlineText)
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)

                    Text(detailText)
                        .font(.body)
                        .foregroundStyle(.white.opacity(0.86))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)
                }

                if let confidence = confidenceScore {
                    confidenceCard(confidence: confidence)
                }

                if !outcome.isApproved {
                    HStack(spacing: 8) {
                        Image(systemName: "lock.fill")
                            .foregroundStyle(RiseTheme.sunriseEnd)
                        Text("Alarm stays active until verification succeeds.")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.9))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(.white.opacity(0.12)))
                }

                Spacer()

                actionButtons
            }
            .padding(24)
        }
    }

    @ViewBuilder
    private var statusIcon: some View {
        switch outcome {
        case .approved:
            ZStack {
                Circle()
                    .fill(RiseTheme.verifiedGreen.opacity(0.2))
                    .frame(width: 118, height: 118)
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 62))
                    .foregroundStyle(RiseTheme.verifiedGreen)
            }
        case .rejected:
            ZStack {
                Circle()
                    .fill(RiseTheme.alertRed.opacity(0.2))
                    .frame(width: 118, height: 118)
                Image(systemName: "xmark.octagon.fill")
                    .font(.system(size: 60))
                    .foregroundStyle(RiseTheme.alertRed)
            }
        case .networkError, .missingAPIKey, .antiReplayRejected:
            ZStack {
                Circle()
                    .fill(RiseTheme.sunriseEnd.opacity(0.2))
                    .frame(width: 118, height: 118)
                Image(systemName: "wifi.exclamationmark")
                    .font(.system(size: 56))
                    .foregroundStyle(RiseTheme.sunriseEnd)
            }
        }
    }

    private var headlineText: String {
        switch outcome {
        case .approved:
            return L10n.tr("Mission Verified!")
        case .rejected:
            return L10n.tr("Not Verified Yet")
        case .networkError:
            return L10n.tr("Connection Interrupted")
        case .missingAPIKey:
            return L10n.tr("AI API Key Missing")
        case .antiReplayRejected:
            return L10n.tr("Fresh Live Photo Needed")
        }
    }

    private var detailText: String {
        switch outcome {
        case .approved(_, let reason):
            return reason
        case .rejected(_, let reason):
            return reason
        case .networkError(let message):
            return message
        case .missingAPIKey:
            return L10n.fmt("No %@ API key is stored in Keychain. Configure your API key to verify this photo mission.", providerName)
        case .antiReplayRejected(let reason):
            return reason
        }
    }

    private var confidenceScore: Double? {
        switch outcome {
        case .approved(let confidence, _), .rejected(let confidence, _):
            return confidence
        case .networkError, .missingAPIKey, .antiReplayRejected:
            return nil
        }
    }

    private func confidenceCard(confidence: Double) -> some View {
        VStack(spacing: 10) {
            HStack {
                Text("AI Confidence")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.75))
                Spacer()
                Text("\(Int((confidence * 100).rounded()))%")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(outcome.isApproved ? RiseTheme.verifiedGreen : RiseTheme.sunriseEnd)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.white.opacity(0.15))
                    Capsule()
                        .fill(outcome.isApproved ? RiseTheme.verifiedGreen : RiseTheme.alertRed)
                        .frame(width: max(6, geo.size.width * CGFloat(max(0, min(1, confidence)))))
                }
            }
            .frame(height: 10)

            HStack {
                Text("Required (\(mission.difficulty.title)): \(Int((mission.difficulty.minimumConfidence * 100).rounded()))%")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.7))
                Spacer()
                Text("Attempt #\(attemptsCount)")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(.white.opacity(0.10))
        )
    }

    @ViewBuilder
    private var actionButtons: some View {
        if let token = completionToken, outcome.isApproved {
            Button {
                onDismissAlarm(token)
            } label: {
                Label("Dismiss Alarm & Start Day", systemImage: "sun.max.fill")
            }
            .buttonStyle(PrimarySunriseButtonStyle())
        } else {
            VStack(spacing: 12) {
                Button(action: onRetry) {
                    Label("Retake Live Photo", systemImage: "camera.fill")
                }
                .buttonStyle(PrimarySunriseButtonStyle())

                if case .missingAPIKey = outcome {
                    Button(action: onOpenAPIKeySetup) {
                        Label("Configure AI Provider Key", systemImage: "key.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white.opacity(0.16)))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
