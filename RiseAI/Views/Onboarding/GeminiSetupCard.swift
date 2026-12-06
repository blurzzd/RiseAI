import SwiftUI

struct GeminiSetupCard: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var preferences: UserPreferencesStore

    @State private var apiKeyInput: String = ""
    @State private var isKeyVisible: Bool = false
    @State private var isValidating: Bool = false
    @State private var statusMessage: String?
    @State private var isErrorStatus: Bool = false
    @State private var customModelInput: String = ""

    var onValidatedSuccessfully: (() -> Void)?

    private var selectableModels: [String] {
        let fetched = appState.availableGeminiModels.map(\.modelID)
        let combined = fetched.isEmpty ? UserPreferencesStore.fallbackModelOptions : fetched
        if !combined.contains(preferences.selectedGeminiModel) {
            return [preferences.selectedGeminiModel] + combined
        }
        return combined
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("Google Gemini API", systemImage: "sparkles")
                    .font(.headline)
                Spacer()
                connectionPill
            }

            Text("Enter your personal Google Gemini API key. It is stored exclusively in your iPhone's encrypted Keychain and sent only to Google's official API.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                Group {
                    if isKeyVisible {
                        TextField("AIza...", text: $apiKeyInput)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.system(.subheadline, design: .monospaced))
                    } else {
                        SecureField("AIza...", text: $apiKeyInput)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.system(.subheadline, design: .monospaced))
                    }
                }
                .accessibilityIdentifier("gemini_api_key_field")

                Button {
                    isKeyVisible.toggle()
                } label: {
                    Image(systemName: isKeyVisible ? "eye.slash" : "eye")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isKeyVisible ? "Hide API key" : "Show API key")
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(RiseTheme.elevatedSurface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(RiseTheme.hairlineBorder, lineWidth: 1)
                    )
            )

            HStack(spacing: 10) {
                Button {
                    Task { await validateAndSaveKey() }
                } label: {
                    HStack(spacing: 8) {
                        if isValidating {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Image(systemName: "checkmark.shield.fill")
                        }
                        Text(isValidating ? "Validating..." : "Validate & Save Key")
                    }
                }
                .buttonStyle(PrimarySunriseButtonStyle(isDisabled: isValidating || apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
                .disabled(isValidating || apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier("validate_gemini_key_button")
            }

            if appState.isGeminiConnected {
                HStack(spacing: 10) {
                    Button {
                        Task { await testStoredConnection() }
                    } label: {
                        Label("Test Connection", systemImage: "bolt.horizontal.circle")
                    }
                    .buttonStyle(SecondaryGlassButtonStyle())
                    .disabled(isValidating)

                    Button(role: .destructive) {
                        removeStoredKey()
                    } label: {
                        Label("Remove Key", systemImage: "trash")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(RiseTheme.alertRed)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(RiseTheme.alertRed.opacity(0.10))
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(isValidating)
                }
            }

            if let statusMessage {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: isErrorStatus ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(isErrorStatus ? RiseTheme.alertRed : RiseTheme.verifiedGreen)
                    Text(statusMessage)
                        .font(.footnote)
                        .foregroundStyle(isErrorStatus ? RiseTheme.alertRed : .primary)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill((isErrorStatus ? RiseTheme.alertRed : RiseTheme.verifiedGreen).opacity(0.10))
                )
            }

            Divider()

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Gemini Model")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    if !appState.availableGeminiModels.isEmpty {
                        Text("\(appState.availableGeminiModels.count) models available")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Picker("Gemini Model", selection: $preferences.selectedGeminiModel) {
                    ForEach(selectableModels, id: \.self) { modelID in
                        Text(modelID).tag(modelID)
                    }
                }
                .pickerStyle(.menu)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(RiseTheme.elevatedSurface)
                )

                HStack(spacing: 8) {
                    TextField("Or enter custom model ID (e.g. gemini-2.5-flash)", text: $customModelInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.caption.monospaced())
                        .padding(10)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(RiseTheme.elevatedSurface)
                        )

                    Button("Use") {
                        let trimmed = customModelInput.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty {
                            preferences.selectedGeminiModel = trimmed
                            customModelInput = ""
                        }
                    }
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(RiseTheme.sunriseStart.opacity(0.16)))
                    .foregroundStyle(RiseTheme.sunriseStart)
                }
            }

            Link(destination: URL(string: "https://aistudio.google.com/apikey")!) {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.up.right.square")
                    Text("Get a Gemini API key in Google AI Studio")
                }
                .font(.footnote.weight(.medium))
                .foregroundStyle(RiseTheme.sunriseStart)
            }
        }
        .riseCard()
    }

    private var connectionPill: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(appState.isGeminiConnected ? RiseTheme.verifiedGreen : Color.secondary.opacity(0.5))
                .frame(width: 8, height: 8)
            Text(appState.isGeminiConnected ? "Connected" : "Not Set")
                .font(.caption.weight(.semibold))
                .foregroundStyle(appState.isGeminiConnected ? RiseTheme.verifiedGreen : .secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill((appState.isGeminiConnected ? RiseTheme.verifiedGreen : Color.secondary).opacity(0.12))
        )
    }

    private func validateAndSaveKey() async {
        let trimmed = apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        isValidating = true
        statusMessage = nil
        isErrorStatus = false

        do {
            let models = try await appState.geminiClient.validateAPIKey(trimmed)
            try appState.keychain.saveGeminiAPIKey(trimmed)
            appState.availableGeminiModels = models
            appState.refreshGeminiConnectionStatus()

            if !models.isEmpty && !models.contains(where: { $0.modelID == preferences.selectedGeminiModel }) {
                if let preferred = models.first(where: { $0.modelID.contains("2.5-flash") }) ?? models.first {
                    preferences.selectedGeminiModel = preferred.modelID
                }
            }

            apiKeyInput = ""
            isErrorStatus = false
            statusMessage = "API key verified and stored securely in Keychain. Found \(models.count) Gemini models."
            onValidatedSuccessfully?()
        } catch {
            isErrorStatus = true
            statusMessage = error.localizedDescription
        }

        isValidating = false
    }

    private func testStoredConnection() async {
        isValidating = true
        statusMessage = nil
        isErrorStatus = false

        do {
            let models = try await appState.geminiClient.fetchAvailableModels()
            appState.availableGeminiModels = models
            appState.refreshGeminiConnectionStatus()
            isErrorStatus = false
            statusMessage = "Connection succeeded! \(models.count) compatible Gemini models available."
        } catch {
            isErrorStatus = true
            statusMessage = error.localizedDescription
        }

        isValidating = false
    }

    private func removeStoredKey() {
        do {
            try appState.keychain.deleteGeminiAPIKey()
            appState.availableGeminiModels = []
            appState.refreshGeminiConnectionStatus()
            isErrorStatus = false
            statusMessage = "Gemini API key removed from Keychain."
        } catch {
            isErrorStatus = true
            statusMessage = error.localizedDescription
        }
    }
}
