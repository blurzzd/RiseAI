import Foundation

struct PhotoVerificationResult: Equatable, Sendable {
    let outcome: VerificationOutcome
    let completionToken: MissionCompletionToken?
}

/// Adapter so existing `GeminiClientProtocol` instances work seamlessly with `PhotoMissionVerifier`.
private final class GeminiClientAdapter: AIVerificationClientProtocol, @unchecked Sendable {
    private let geminiClient: GeminiClientProtocol

    init(geminiClient: GeminiClientProtocol) {
        self.geminiClient = geminiClient
    }

    func validateConnection(apiKey: String, provider: AIProvider, customBaseURL: String) async throws -> [AIModelInfo] {
        let models = try await geminiClient.validateAPIKey(apiKey)
        return models.map(AIModelInfo.init(geminiModel:))
    }

    func fetchAvailableModels(for provider: AIProvider, customBaseURL: String) async throws -> [AIModelInfo] {
        let models = try await geminiClient.fetchAvailableModels()
        return models.map(AIModelInfo.init(geminiModel:))
    }

    func verifyMissionPhoto(
        jpegData: Data,
        mission: MissionConfiguration,
        configuration: AIProviderConfiguration,
        captureDate: Date
    ) async throws -> GeminiVerificationPayload {
        try await geminiClient.verifyMissionPhoto(
            jpegData: jpegData,
            mission: mission,
            modelID: configuration.modelID,
            captureDate: captureDate
        )
    }
}

/// Independent verifier for AI photo-based missions using any configured AI provider + Anti-Replay Guard.
final class PhotoMissionVerifier: Sendable {
    private let aiClient: AIVerificationClientProtocol
    private let antiReplayGuard: AntiReplayGuard

    init(
        aiClient: AIVerificationClientProtocol,
        antiReplayGuard: AntiReplayGuard = AntiReplayGuard()
    ) {
        self.aiClient = aiClient
        self.antiReplayGuard = antiReplayGuard
    }

    convenience init(
        geminiClient: GeminiClientProtocol,
        antiReplayGuard: AntiReplayGuard = AntiReplayGuard()
    ) {
        self.init(
            aiClient: GeminiClientAdapter(geminiClient: geminiClient),
            antiReplayGuard: antiReplayGuard
        )
    }

    func verify(
        capture: LivePhotoCapture,
        alarmID: UUID,
        mission: MissionConfiguration,
        configuration: AIProviderConfiguration,
        sessionID: UUID,
        sessionStartedAt: Date,
        attemptsCount: Int,
        now: Date = Date()
    ) async -> PhotoVerificationResult {
        if let replayError = await antiReplayGuard.validateFreshSubmission(
            capture,
            expectedSessionID: sessionID,
            sessionStartedAt: sessionStartedAt,
            now: now
        ) {
            return PhotoVerificationResult(
                outcome: .antiReplayRejected(reason: replayError),
                completionToken: nil
            )
        }

        do {
            let payload = try await aiClient.verifyMissionPhoto(
                jpegData: capture.jpegData,
                mission: mission,
                configuration: configuration,
                captureDate: capture.capturedAt
            )

            let minConfidence = mission.difficulty.minimumConfidence
            if payload.approved && payload.confidence >= minConfidence {
                let token = MissionCompletionToken(
                    alarmID: alarmID,
                    missionType: mission.type,
                    verifiedAt: now,
                    confidence: payload.confidence,
                    reason: payload.reason,
                    attemptsCount: max(1, attemptsCount),
                    optionalThumbnailData: capture.thumbnailData
                )
                return PhotoVerificationResult(
                    outcome: .approved(confidence: payload.confidence, reason: payload.reason),
                    completionToken: token
                )
            } else {
                let rejectionReason: String
                if payload.approved && payload.confidence < minConfidence {
                    let pct = Int((payload.confidence * 100).rounded())
                    let req = Int((minConfidence * 100).rounded())
                    rejectionReason = L10n.fmt(
                        "Confidence (%d%%) was below your %@ difficulty requirement (%d%%). %@",
                        pct,
                        mission.difficulty.title,
                        req,
                        payload.reason
                    )
                } else {
                    rejectionReason = payload.reason
                }
                return PhotoVerificationResult(
                    outcome: .rejected(confidence: payload.confidence, reason: rejectionReason),
                    completionToken: nil
                )
            }
        } catch let apiError as GeminiAPIError {
            let providerName = configuration.provider.displayName
            switch apiError {
            case .missingAPIKey:
                return PhotoVerificationResult(outcome: .missingAPIKey, completionToken: nil)
            case .invalidAPIKey(let msg):
                return PhotoVerificationResult(
                    outcome: .networkError(message: L10n.fmt("API key rejected by %@: %@", providerName, msg)),
                    completionToken: nil
                )
            case .rateLimited(let msg):
                return PhotoVerificationResult(
                    outcome: .networkError(message: L10n.fmt("%@ rate limit reached: %@", providerName, msg)),
                    completionToken: nil
                )
            case .modelUnavailable(let msg):
                return PhotoVerificationResult(
                    outcome: .networkError(message: L10n.fmt("Configured model unavailable: %@", msg)),
                    completionToken: nil
                )
            case .timedOut:
                return PhotoVerificationResult(
                    outcome: .networkError(message: L10n.tr("Verification timed out. Your alarm remains active — check your internet connection and retry.")),
                    completionToken: nil
                )
            case .networkFailure(let msg):
                return PhotoVerificationResult(
                    outcome: .networkError(message: L10n.fmt("Network error: %@. Your alarm remains active — please retry.", msg)),
                    completionToken: nil
                )
            case .httpError(let code, let msg):
                return PhotoVerificationResult(
                    outcome: .networkError(message: L10n.fmt("%@ server error (HTTP %d): %@", providerName, code, msg)),
                    completionToken: nil
                )
            case .emptyResponse, .malformedVerificationJSON:
                return PhotoVerificationResult(
                    outcome: .networkError(message: apiError.localizedDescription),
                    completionToken: nil
                )
            }
        } catch {
            return PhotoVerificationResult(
                outcome: .networkError(message: error.localizedDescription),
                completionToken: nil
            )
        }
    }

    /// Backward-compatible overload targeting Google Gemini with a specific model ID.
    func verify(
        capture: LivePhotoCapture,
        alarmID: UUID,
        mission: MissionConfiguration,
        modelID: String,
        sessionID: UUID,
        sessionStartedAt: Date,
        attemptsCount: Int,
        now: Date = Date()
    ) async -> PhotoVerificationResult {
        await verify(
            capture: capture,
            alarmID: alarmID,
            mission: mission,
            configuration: AIProviderConfiguration(provider: .gemini, modelID: modelID),
            sessionID: sessionID,
            sessionStartedAt: sessionStartedAt,
            attemptsCount: attemptsCount,
            now: now
        )
    }
}

/// Independent verifier for physical motion missions.
struct PhysicalMissionVerifier: Sendable {
    static func verify(
        completedReps: Int,
        alarmID: UUID,
        mission: MissionConfiguration,
        now: Date = Date()
    ) -> MissionCompletionToken? {
        guard completedReps >= mission.targetRepetitions else {
            return nil
        }
        return MissionCompletionToken(
            alarmID: alarmID,
            missionType: .physicalActivity,
            verifiedAt: now,
            confidence: 1.0,
            reason: L10n.fmt("Completed %d %@ via device motion sensors.", completedReps, mission.exerciseType.unitLabel),
            attemptsCount: 1,
            optionalThumbnailData: nil
        )
    }
}

/// Independent verifier for multi-step morning routine missions.
struct RoutineMissionVerifier: Sendable {
    static func verify(
        completedStepIDs: Set<UUID>,
        alarmID: UUID,
        mission: MissionConfiguration,
        now: Date = Date()
    ) -> MissionCompletionToken? {
        let requiredIDs = Set(mission.routineSteps.map(\.id))
        guard !requiredIDs.isEmpty, requiredIDs.isSubset(of: completedStepIDs) else {
            return nil
        }
        return MissionCompletionToken(
            alarmID: alarmID,
            missionType: .morningRoutine,
            verifiedAt: now,
            confidence: 1.0,
            reason: L10n.fmt("Completed all %d morning routine steps.", mission.routineSteps.count),
            attemptsCount: 1,
            optionalThumbnailData: nil
        )
    }
}
