import SwiftData
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var preferences: UserPreferencesStore
    @EnvironmentObject private var alarmCoordinator: AlarmCoordinator
    @Environment(\.modelContext) private var modelContext

    @State private var isConfirmingPurgeHistory: Bool = false

    private var appVersionString: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.2.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "3"
        return "v\(version) (\(build))"
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    GeminiSetupCard()
                    alarmEngineCard
                    privacyAndDataCard
                    preferencesCard
                    aboutCard
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .background(RiseTheme.background.ignoresSafeArea())
            .navigationTitle("Settings")
            .confirmationDialog(
                "Delete all local mission history and saved thumbnails?",
                isPresented: $isConfirmingPurgeHistory,
                titleVisibility: .visible
            ) {
                Button("Delete All History", role: .destructive) {
                    let store = AlarmStore(modelContext: modelContext)
                    try? store.clearHistory()
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    private var alarmEngineCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Alarm Engine", systemImage: "bell.badge.waveform.fill")
                    .font(.headline)
                Spacer()
                Text(alarmCoordinator.engineMode == .alarmKit ? "AlarmKit" : "Fallback")
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill((alarmCoordinator.engineMode == .alarmKit ? RiseTheme.verifiedGreen : RiseTheme.sunriseEnd).opacity(0.16)))
                    .foregroundStyle(alarmCoordinator.engineMode == .alarmKit ? RiseTheme.verifiedGreen : RiseTheme.sunriseEnd)
            }

            Text(alarmCoordinator.engineMode.title)
                .font(.subheadline.weight(.semibold))

            Text(alarmCoordinator.engineMode.limitationSummary)
                .font(.caption)
                .foregroundStyle(.secondary)

            if let warning = alarmCoordinator.lastScheduleWarning {
                Text(warning)
                    .font(.caption)
                    .foregroundStyle(RiseTheme.sunriseStart)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(RiseTheme.sunriseStart.opacity(0.10)))
            }

            Button {
                Task { _ = await alarmCoordinator.requestPermissions() }
            } label: {
                Label("Check / Request Alarm Permissions", systemImage: "checkmark.shield")
            }
            .buttonStyle(SecondaryGlassButtonStyle())
        }
        .riseCard()
    }

    private var privacyAndDataCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Privacy & Data Controls", systemImage: "hand.raised.fill")
                .font(.headline)

            Text("Mission photographs are transmitted directly to your selected AI provider (Google Gemini, OpenAI, Anthropic, DeepSeek, or your custom endpoint) using your own API key. RiseAI has no developer backend, no analytics, and no tracking. You are responsible for any API usage charges under your own provider account.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Text("Verification Transparency: AI vision plus live-camera & anti-replay guards strongly deter accidental dismissal, but no image classifier can cryptographically prove physical outdoor presence.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Divider()

            Toggle(isOn: $preferences.savePhotoHistory) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Retain Local Photo Thumbnails")
                        .font(.subheadline.weight(.medium))
                    Text("Off by default. Photos are discarded immediately after AI verification unless enabled.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .tint(RiseTheme.sunriseStart)

            Button(role: .destructive) {
                isConfirmingPurgeHistory = true
            } label: {
                Label("Delete Local Mission History", systemImage: "trash")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(RiseTheme.alertRed)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RiseTheme.alertRed.opacity(0.10)))
            }
            .buttonStyle(.plain)
        }
        .riseCard()
    }

    private var preferencesCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Experience", systemImage: "paintbrush.fill")
                .font(.headline)

            Picker("Appearance", selection: $preferences.appearancePreference) {
                ForEach(AppearancePreference.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label("Language", systemImage: "globe")
                        .font(.subheadline.weight(.medium))
                    Spacer()
                    Picker("Language", selection: $preferences.languagePreference) {
                        ForEach(AppLanguage.allCases) { lang in
                            Text(lang.displayName).tag(lang)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(RiseTheme.sunriseStart)
                    .accessibilityIdentifier("settings_language_picker")
                }

                Text("Choose the app language here or follow your iPhone's system language.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Toggle("Tactile Haptics", isOn: $preferences.hapticsEnabled)
                .tint(RiseTheme.sunriseStart)

            Button {
                appState.isShowingOnboarding = true
            } label: {
                Label("Review Onboarding & Privacy Guide", systemImage: "book.pages")
            }
            .buttonStyle(SecondaryGlassButtonStyle())
        }
        .riseCard()
    }

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("RiseAI \(appVersionString)")
                .font(.subheadline.weight(.semibold))
            Text("Independent local-first AI wake-up alarm built with SwiftUI, SwiftData, AlarmKit, CoreMotion, and multi-provider AI verification.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .riseCard()
    }
}
