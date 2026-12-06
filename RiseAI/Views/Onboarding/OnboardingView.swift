import AVFoundation
import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var preferences: UserPreferencesStore
    @EnvironmentObject private var alarmCoordinator: AlarmCoordinator

    @State private var currentStep: Int = 0
    @State private var cameraPermissionGranted: Bool = false
    @State private var alarmPermissionGranted: Bool = false

    private let totalSteps = 4

    var body: some View {
        ZStack {
            RiseTheme.background.ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    HStack(spacing: 6) {
                        ForEach(0..<totalSteps, id: \.self) { index in
                            Capsule()
                                .fill(index <= currentStep ? AnyShapeStyle(RiseTheme.sunriseGradient) : AnyShapeStyle(Color.secondary.opacity(0.22)))
                                .frame(width: index == currentStep ? 28 : 10, height: 6)
                                .animation(.spring(response: 0.3), value: currentStep)
                        }
                    }
                    Spacer()
                    Menu {
                        ForEach(AppLanguage.allCases) { lang in
                            Button {
                                preferences.languagePreference = lang
                            } label: {
                                if preferences.languagePreference == lang {
                                    Label(lang.displayName, systemImage: "checkmark")
                                } else {
                                    Text(lang.displayName)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "globe")
                            Text(preferences.languagePreference == .system ? L10n.tr("Language") : preferences.languagePreference.displayName)
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(RiseTheme.surface))
                    }
                    .accessibilityIdentifier("onboarding_language_menu")

                    if currentStep > 0 {
                        Button("Back") {
                            withAnimation(.spring(response: 0.3)) {
                                currentStep -= 1
                            }
                        }
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 16)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 24) {
                        switch currentStep {
                        case 0:
                            welcomeStep
                        case 1:
                            privacyDisclosureStep
                        case 2:
                            permissionsStep
                        default:
                            aiProviderStep
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 24)
                }

                footerControls
                    .padding(.horizontal, 24)
                    .padding(.bottom, 20)
            }
        }
        .task {
            refreshPermissionFlags()
        }
    }

    private var welcomeStep: some View {
        VStack(spacing: 22) {
            ZStack {
                Circle()
                    .fill(RiseTheme.sunriseGradient)
                    .opacity(0.18)
                    .frame(width: 132, height: 132)
                Circle()
                    .fill(RiseTheme.sunriseGradient)
                    .frame(width: 88, height: 88)
                    .shadow(color: RiseTheme.sunriseStart.opacity(0.4), radius: 20, y: 10)
                Image(systemName: "sun.horizon.fill")
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .padding(.top, 20)

            VStack(spacing: 10) {
                Text("Welcome to RiseAI")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("onboarding_welcome_title")

                Text("Alarms that only turn off when you prove you're actually up and moving.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            VStack(spacing: 14) {
                featureRow(
                    icon: "camera.viewfinder",
                    title: L10n.tr("AI Photo Verification"),
                    detail: L10n.tr("Capture the outdoor sky, a household item, or another room. Your chosen AI provider verifies the live photo before dismissal.")
                )
                featureRow(
                    icon: "figure.strengthtraining.traditional",
                    title: L10n.tr("Motion & Routine Missions"),
                    detail: L10n.tr("Wake up with sensor-tracked squats, jumping jacks, or a timed morning habit checklist.")
                )
                featureRow(
                    icon: "lock.shield.fill",
                    title: L10n.tr("Local-First & Private"),
                    detail: L10n.tr("No developer account or backend server. Your alarms stay on-device and your API key stays in Apple Keychain.")
                )
            }
            .riseCard()
        }
    }

    private var privacyDisclosureStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                Label("AI Verification & Privacy", systemImage: "hand.raised.fill")
                    .font(.title2.bold())
                Text("Before setting up your AI provider, here is exactly how RiseAI handles your camera captures and privacy.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 14) {
                disclosureItem(
                    icon: "arrow.up.circle.fill",
                    color: RiseTheme.skyBlue,
                    title: L10n.tr("Direct Transmission to Your AI Provider"),
                    body: L10n.tr("When you complete a photo mission, your live-captured JPEG photograph is transmitted directly from your iPhone to the AI provider you select (Google Gemini, OpenAI, Anthropic, DeepSeek, or your custom endpoint) using your own API key.")
                )
                disclosureItem(
                    icon: "eye.slash.fill",
                    color: RiseTheme.verifiedGreen,
                    title: L10n.tr("Zero RiseAI Servers or Tracking"),
                    body: L10n.tr("RiseAI operates completely locally with no analytics, no telemetry, and no third-party relay server. Photos are discarded immediately after verification unless you explicitly enable local photo history in Settings.")
                )
                disclosureItem(
                    icon: "exclamationmark.bubble.fill",
                    color: RiseTheme.sunriseEnd,
                    title: L10n.tr("Honest AI Limitations"),
                    body: L10n.tr("RiseAI enforces live camera capture (no gallery picks), capture freshness, and duplicate-frame checks, plus anti-screen prompting. However, AI vision cannot cryptographically guarantee physical outdoor presence — it is designed as a smart accountability partner.")
                )
            }
            .riseCard()
        }
    }

    private var permissionsStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                Label("Device Permissions", systemImage: "bell.badge.fill")
                    .font(.title2.bold())
                Text("Grant alarm and camera permissions so RiseAI can wake you reliably and verify your live missions.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 14) {
                permissionCard(
                    icon: "alarm.fill",
                    title: L10n.tr("Alarms & Notifications"),
                    subtitle: alarmCoordinator.engineMode.limitationSummary,
                    isGranted: alarmPermissionGranted,
                    buttonTitle: L10n.tr("Enable Alarms")
                ) {
                    Task {
                        let status = await alarmCoordinator.requestPermissions()
                        alarmPermissionGranted = (status == .authorized)
                    }
                }

                permissionCard(
                    icon: "camera.fill",
                    title: L10n.tr("Live Camera Access"),
                    subtitle: L10n.tr("Required for AI-verified outdoor, object, and visual wake-up missions."),
                    isGranted: cameraPermissionGranted,
                    buttonTitle: L10n.tr("Enable Camera")
                ) {
                    Task {
                        let granted = await AVCaptureDevice.requestAccess(for: .video)
                        await MainActor.run {
                            cameraPermissionGranted = granted
                        }
                    }
                }
            }
        }
    }

    private var aiProviderStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Label("Connect Your AI Provider", systemImage: "key.fill")
                    .font(.title2.bold())
                Text("Choose Google Gemini, OpenAI, Anthropic, DeepSeek, or your own OpenAI-compatible URL and API key.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            GeminiSetupCard {
                // Validated and stored in Keychain
            }

            if !appState.isAIConnected {
                Text("Tip: You can also finish onboarding now and add your AI key later in Settings if you want to explore physical or routine missions first.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var footerControls: some View {
        VStack(spacing: 10) {
            if currentStep < totalSteps - 1 {
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        currentStep += 1
                    }
                } label: {
                    Text(currentStep == 0 ? L10n.tr("Get Started") : L10n.tr("Continue"))
                }
                .buttonStyle(PrimarySunriseButtonStyle())
                .accessibilityIdentifier("onboarding_continue_button")
            } else {
                Button {
                    appState.completeOnboarding()
                } label: {
                    Text(appState.isAIConnected ? L10n.tr("Start Using RiseAI") : L10n.tr("Continue Without AI Key"))
                }
                .buttonStyle(PrimarySunriseButtonStyle())
                .accessibilityIdentifier("onboarding_finish_button")
            }
        }
    }

    private func featureRow(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(RiseTheme.sunriseStart)
                .frame(width: 34, height: 34)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(RiseTheme.sunriseStart.opacity(0.14)))
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func disclosureItem(icon: String, color: Color, title: String, body: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(color)
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(body)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func permissionCard(
        icon: String,
        title: String,
        subtitle: String,
        isGranted: Bool,
        buttonTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(title, systemImage: icon)
                    .font(.headline)
                Spacer()
                if isGranted {
                    Label("Enabled", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(RiseTheme.verifiedGreen)
                }
            }
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)

            if !isGranted {
                Button(buttonTitle, action: action)
                    .buttonStyle(SecondaryGlassButtonStyle())
            }
        }
        .riseCard()
    }

    private func refreshPermissionFlags() {
        cameraPermissionGranted = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
        Task {
            await alarmCoordinator.refreshAuthorizationStatus()
            alarmPermissionGranted = (alarmCoordinator.authorizationStatus == .authorized)
        }
    }
}
