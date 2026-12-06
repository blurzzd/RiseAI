import Foundation

enum AIProvider: String, CaseIterable, Codable, Identifiable, Hashable, Sendable {
    case gemini
    case openai
    case anthropic
    case deepseek
    case custom

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .gemini:
            return "Google Gemini"
        case .openai:
            return "OpenAI"
        case .anthropic:
            return "Anthropic"
        case .deepseek:
            return "DeepSeek"
        case .custom:
            return L10n.tr("Custom Provider")
        }
    }

    var shortName: String {
        switch self {
        case .gemini: return "Gemini"
        case .openai: return "OpenAI"
        case .anthropic: return "Anthropic"
        case .deepseek: return "DeepSeek"
        case .custom: return L10n.tr("Custom")
        }
    }

    var systemImage: String {
        switch self {
        case .gemini: return "sparkles"
        case .openai: return "brain.head.profile"
        case .anthropic: return "waveform.circle.fill"
        case .deepseek: return "magnifyingglass.circle.fill"
        case .custom: return "server.rack"
        }
    }

    /// Keychain account identifier. `.gemini` keeps the exact v1.0.0 key name for seamless upgrades.
    var keychainAccount: String {
        switch self {
        case .gemini: return "gemini_api_key"
        case .openai: return "openai_api_key"
        case .anthropic: return "anthropic_api_key"
        case .deepseek: return "deepseek_api_key"
        case .custom: return "custom_api_key"
        }
    }

    var defaultBaseURL: String {
        switch self {
        case .gemini:
            return "https://generativelanguage.googleapis.com/v1beta"
        case .openai:
            return "https://api.openai.com/v1"
        case .anthropic:
            return "https://api.anthropic.com/v1"
        case .deepseek:
            return "https://api.deepseek.com/v1"
        case .custom:
            return ""
        }
    }

    var defaultModelID: String {
        switch self {
        case .gemini:
            return "gemini-2.5-flash"
        case .openai:
            return "gpt-4o-mini"
        case .anthropic:
            return "claude-sonnet-4-20250514"
        case .deepseek:
            return "deepseek-chat"
        case .custom:
            return "gpt-4o-mini"
        }
    }

    var fallbackModelOptions: [String] {
        switch self {
        case .gemini:
            return [
                "gemini-2.5-flash",
                "gemini-2.5-pro",
                "gemini-2.5-flash-lite",
                "gemini-2.0-flash"
            ]
        case .openai:
            return [
                "gpt-4o-mini",
                "gpt-4o",
                "gpt-4.1-mini",
                "gpt-4.1",
                "o4-mini"
            ]
        case .anthropic:
            return [
                "claude-sonnet-4-20250514",
                "claude-3-7-sonnet-latest",
                "claude-3-5-sonnet-latest",
                "claude-3-5-haiku-latest"
            ]
        case .deepseek:
            return [
                "deepseek-chat",
                "deepseek-reasoner"
            ]
        case .custom:
            return [
                "gpt-4o-mini",
                "llama-3.2-11b-vision-instruct",
                "qwen2.5-vl-72b-instruct"
            ]
        }
    }

    var apiKeyPlaceholder: String {
        switch self {
        case .gemini: return "AIza..."
        case .openai: return "sk-..."
        case .anthropic: return "sk-ant-..."
        case .deepseek: return "sk-..."
        case .custom: return "sk-... / token"
        }
    }

    var consoleURL: URL? {
        switch self {
        case .gemini: return URL(string: "https://aistudio.google.com/apikey")
        case .openai: return URL(string: "https://platform.openai.com/api-keys")
        case .anthropic: return URL(string: "https://console.anthropic.com/settings/keys")
        case .deepseek: return URL(string: "https://platform.deepseek.com/api_keys")
        case .custom: return nil
        }
    }

    var consoleLinkTitle: String? {
        switch self {
        case .gemini: return L10n.tr("Get a Gemini API key in Google AI Studio")
        case .openai: return L10n.tr("Get an OpenAI API key")
        case .anthropic: return L10n.tr("Get an Anthropic API key")
        case .deepseek: return L10n.tr("Get a DeepSeek API key")
        case .custom: return nil
        }
    }

    var requiresCustomURL: Bool {
        self == .custom
    }

    var noteText: String? {
        switch self {
        case .deepseek:
            return L10n.tr("Photo missions require a vision-capable model. If your DeepSeek model is text-only, switch to a vision model or another provider for photo verification.")
        case .custom:
            return L10n.tr("Works with any OpenAI-compatible API endpoint (such as OpenRouter, Groq, Together, xAI, or local Ollama/vLLM) supporting vision chat completions.")
        default:
            return nil
        }
    }
}

struct AIModelInfo: Codable, Identifiable, Equatable, Hashable, Sendable {
    let modelID: String
    let displayName: String
    let provider: AIProvider

    var id: String { "\(provider.rawValue):\(modelID)" }

    init(modelID: String, displayName: String? = nil, provider: AIProvider) {
        self.modelID = modelID
        self.displayName = (displayName?.isEmpty == false) ? displayName! : modelID
        self.provider = provider
    }

    init(geminiModel: GeminiModelInfo) {
        self.modelID = geminiModel.modelID
        self.displayName = geminiModel.readableName
        self.provider = .gemini
    }
}

struct AIProviderConfiguration: Equatable, Sendable {
    let provider: AIProvider
    let modelID: String
    let customBaseURL: String

    init(provider: AIProvider = .gemini, modelID: String? = nil, customBaseURL: String = "") {
        self.provider = provider
        let resolvedModel = modelID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.modelID = resolvedModel.isEmpty ? provider.defaultModelID : resolvedModel
        self.customBaseURL = customBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var effectiveBaseURL: String {
        provider == .custom ? customBaseURL : provider.defaultBaseURL
    }
}
