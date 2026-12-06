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

    private var activeProvider: AIProvider {
        preferences.selectedAIProvider
    }

    private var isSelectedProviderConnected: Bool {
        appState.isProviderConnected(activeProvider)
    }

    private var selectableModels: [String] {
        let fetched = (appState.availableModelsByProvider[activeProvider] ?? []).map(\.modelID)
        let combined = fetched.isEmpty ? activeProvider.fallbackModelOptions : fetched
        let current = preferences.selectedModel(for: activeProvider)
        if !combined.contains(current) {
            return [current] + combined
        }
        return combined
    }

    private var selectedModelBinding: Binding<String> {
        Binding(
            get: { preferences.selectedModel(for: activeProvider) },
            set: { preferences.setSelectedModel($0, for: activeProvider) }
        )
    }

    private var canValidateInput: Bool {
        let hasKey = !apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if activeProvider.requiresCustomURL {
            let hasURL = !preferences.customProviderBaseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            return hasKey && hasURL && !isValidating
        }
        return hasKey && !isValidating
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("AI Verification Provider", systemImage: activeProvider.systemImage)
                    .font(.headline)
                Spacer()
                connectionPill
            }

            // Provider Selector Strip
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(AIProvider.allCases) { provider in
                        let isSelected = (provider == activeProvider)
                        let hasSavedKey = appState.isProviderConnected(provider)
                        Button {
                            withAnimation(.spring(response: 0.25)) {
                                preferences.selectedAIProvider = provider
                                appState.refreshAIConnectionStatus()
                                statusMessage = nil
                                isErrorStatus = false
                                apiKeyInput = ""
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: provider.systemImage)
                                    .font(.caption.weight(.semibold))
                                Text(provider.shortName)
                                    .font(.caption.weight(.semibold))
                                if hasSavedKey {
                                    Circle()
                                        .fill(isSelected ? Color.white : RiseTheme.verifiedGreen)
                                        .frame(width: 6, height: 6)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                Capsule()
                                    .fill(isSelected ? AnyShapeStyle(RiseTheme.sunriseGradient) : AnyShapeStyle(RiseTheme.elevatedSurface))
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(isSelected ? Color.clear : RiseTheme.hairlineBorder, lineWidth: 1)
                            )
                            .foregroundStyle(isSelected ? Color.white : Color.primary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("ai_provider_pill_\(provider.rawValue)")
                    }
                }
            }

            Text(L10n.fmt(
                "Enter your personal %@ API key. It is stored exclusively in your iPhone's encrypted Keychain and sent only to your chosen provider.",
                activeProvider.displayName
            ))
            .font(.footnote)
            .foregroundStyle(.secondary)

            if activeProvider.requiresCustomURL {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Provider Base URL")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    TextField("https://openrouter.ai/api/v1", text: $preferences.customProviderBaseURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .font(.system(.subheadline, design: .monospaced))
                        .padding(14)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(RiseTheme.elevatedSurface)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(RiseTheme.hairlineBorder, lineWidth: 1)
                                )
                        )
                        .onChange(of: preferences.customProviderBaseURL) { _, _ in
                            appState.refreshAIConnectionStatus()
                        }
                        .accessibilityIdentifier("custom_provider_url_field")
                }
            }

            HStack(spacing: 10) {
                Group {
                    if isKeyVisible {
                        TextField(activeProvider.apiKeyPlaceholder, text: $apiKeyInput)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.system(.subheadline, design: .monospaced))
                    } else {
                        SecureField(activeProvider.apiKeyPlaceholder, text: $apiKeyInput)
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
                .accessibilityLabel(isKeyVisible ? L10n.tr("Hide API key") : L10n.tr("Show API key"))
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

            if let note = activeProvider.noteText {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(RiseTheme.skyBlue)
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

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
                    Text(isValidating ? L10n.tr("Validating...") : L10n.tr("Validate & Save Key"))
                }
            }
            .buttonStyle(PrimarySunriseButtonStyle(isDisabled: !canValidateInput))
            .disabled(!canValidateInput)
            .accessibilityIdentifier("validate_gemini_key_button")

            if isSelectedProviderConnected {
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
                    Text(L10n.fmt("%@ Model", activeProvider.shortName))
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    let fetchedCount = appState.availableModelsByProvider[activeProvider]?.count ?? 0
                    if fetchedCount > 0 {
                        Text(L10n.fmt("%d models available", fetchedCount))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Picker("AI Model", selection: selectedModelBinding) {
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
                    TextField(L10n.fmt("Or enter custom model ID (e.g. %@)", activeProvider.defaultModelID), text: $customModelInput)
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
                            preferences.setSelectedModel(trimmed, for: activeProvider)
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

            if let consoleURL = activeProvider.consoleURL, let linkTitle = activeProvider.consoleLinkTitle {
                Link(destination: consoleURL) {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.up.right.square")
                        Text(linkTitle)
                    }
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(RiseTheme.sunriseStart)
                }
            }
        }
        .riseCard()
    }

    private var connectionPill: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(isSelectedProviderConnected ? RiseTheme.verifiedGreen : Color.secondary.opacity(0.5))
                .frame(width: 8, height: 8)
            Text(isSelectedProviderConnected ? L10n.tr("Connected") : L10n.tr("Not Set"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(isSelectedProviderConnected ? RiseTheme.verifiedGreen : .secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill((isSelectedProviderConnected ? RiseTheme.verifiedGreen : Color.secondary).opacity(0.12))
        )
    }

    private func validateAndSaveKey() async {
        let trimmed = apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let provider = activeProvider
        let customURL = preferences.customProviderBaseURL

        isValidating = true
        statusMessage = nil
        isErrorStatus = false

        do {
            let models = try await appState.aiClient.validateConnection(
                apiKey: trimmed,
                provider: provider,
                customBaseURL: customURL
            )
            try appState.keychain.saveAPIKey(trimmed, for: provider)
            appState.availableModelsByProvider[provider] = models
            appState.refreshAIConnectionStatus()

            let currentModel = preferences.selectedModel(for: provider)
            if !models.isEmpty && !models.contains(where: { $0.modelID == currentModel }) {
                if provider == .gemini,
                   let preferred = models.first(where: { $0.modelID.contains("2.5-flash") }) ?? models.first {
                    preferences.setSelectedModel(preferred.modelID, for: provider)
                } else if let first = models.first {
                    preferences.setSelectedModel(first.modelID, for: provider)
                }
            }

            apiKeyInput = ""
            isErrorStatus = false
            statusMessage = L10n.fmt(
                "%@ API key verified and stored securely in Keychain. Found %d models.",
                provider.displayName,
                models.count
            )
            onValidatedSuccessfully?()
        } catch {
            isErrorStatus = true
            statusMessage = error.localizedDescription
        }

        isValidating = false
    }

    private func testStoredConnection() async {
        let provider = activeProvider
        isValidating = true
        statusMessage = nil
        isErrorStatus = false

        do {
            let models = try await appState.aiClient.fetchAvailableModels(
                for: provider,
                customBaseURL: preferences.customProviderBaseURL
            )
            appState.availableModelsByProvider[provider] = models
            appState.refreshAIConnectionStatus()
            isErrorStatus = false
            statusMessage = L10n.fmt(
                "Connection succeeded! %d compatible %@ models available.",
                models.count,
                provider.shortName
            )
        } catch {
            isErrorStatus = true
            statusMessage = error.localizedDescription
        }

        isValidating = false
    }

    private func removeStoredKey() {
        let provider = activeProvider
        do {
            try appState.keychain.deleteAPIKey(for: provider)
            appState.availableModelsByProvider[provider] = []
            appState.refreshAIConnectionStatus()
            isErrorStatus = false
            statusMessage = L10n.fmt("%@ API key removed from Keychain.", provider.displayName)
        } catch {
            isErrorStatus = true
            statusMessage = error.localizedDescription
        }
    }
}
