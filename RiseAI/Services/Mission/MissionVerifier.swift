import Foundation

struct PhotoVerificationResult: Equatable, Sendable {
    let outcome: VerificationOutcome
    let completionToken: MissionCompletionToken?
}

/// Independent verifier for AI photo-based missions using Gemini API + Anti-Replay Guard.
final class PhotoMissionVerifier: Sendable {
    private let geminiClient: GeminiClientProtocol
    private let antiReplayGuard: AntiReplayGuard

    init(
        geminiClient: GeminiClientProtocol,
        antiReplayGuard: AntiReplayGuard = AntiReplayGuard()
    ) {
        self.geminiClient = geminiClient
        self.antiReplayGuard = antiReplayGuard
    }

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
            let payload = try await geminiClient.verifyMissionPhoto(
                jpegData: capture.jpegData,
                mission: mission,
                modelID: modelID,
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
                    rejectionReason = "Confidence (\(pct)%) was below your \(mission.difficulty.title) difficulty requirement (\(req)%). \(payload.reason)"
                } else {
                    rejectionReason = payload.reason
                }
                return PhotoVerificationResult(
                    outcome: .rejected(confidence: payload.confidence, reason: rejectionReason),
                    completionToken: nil
                )
            }
        } catch let apiError as GeminiAPIError {
            switch apiError {
            case .missingAPIKey:
                return PhotoVerificationResult(outcome: .missingAPIKey, completionToken: nil)
            case .invalidAPIKey(let msg):
                return PhotoVerificationResult(
                    outcome: .networkError(message: "API key rejected by Gemini: \(msg)"),
                    completionToken: nil
                )
            case .rateLimited(let msg):
                return PhotoVerificationResult(
                    outcome: .networkError(message: "Gemini rate limit reached: \(msg)"),
                    completionToken: nil
                )
            case .modelUnavailable(let msg):
                return PhotoVerificationResult(
                    outcome: .networkError(message: "Configured model unavailable: \(msg)"),
                    completionToken: nil
                )
            case .timedOut:
                return PhotoVerificationResult(
                    outcome: .networkError(message: "Verification timed out. Your alarm remains active — check your internet connection and retry."),
                    completionToken: nil
                )
            case .networkFailure(let msg):
                return PhotoVerificationResult(
                    outcome: .networkError(message: "Network error: \(msg). Your alarm remains active — please retry."),
                    completionToken: nil
                )
            case .httpError(let code, let msg):
                return PhotoVerificationResult(
                    outcome: .networkError(message: "Gemini server error (HTTP \(code)): \(msg)"),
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
            reason: "Completed \(completedReps) \(mission.exerciseType.unitLabel) via device motion sensors.",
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
            reason: "Completed all \(mission.routineSteps.count) morning routine steps.",
            attemptsCount: 1,
            optionalThumbnailData: nil
        )
    }
}
