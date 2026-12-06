import Foundation
import SwiftData

@Model
final class MissionHistoryRecord {
    @Attribute(.unique) var id: UUID
    var alarmID: UUID
    var alarmLabel: String
    var missionTypeRaw: String
    var difficultyRaw: String
    var completedAt: Date
    var attemptsCount: Int
    var confidence: Double
    var verificationReason: String
    var durationSeconds: Int
    /// Stored ONLY when the user explicitly opts in to local photo history in Settings.
    /// Never uploaded to any third-party server.
    var thumbnailData: Data?

    init(
        id: UUID = UUID(),
        alarmID: UUID,
        alarmLabel: String,
        missionType: MissionType,
        difficulty: MissionDifficulty,
        completedAt: Date = Date(),
        attemptsCount: Int = 1,
        confidence: Double = 1.0,
        verificationReason: String,
        durationSeconds: Int = 0,
        thumbnailData: Data? = nil
    ) {
        self.id = id
        self.alarmID = alarmID
        self.alarmLabel = alarmLabel
        self.missionTypeRaw = missionType.rawValue
        self.difficultyRaw = difficulty.rawValue
        self.completedAt = completedAt
        self.attemptsCount = max(1, attemptsCount)
        self.confidence = confidence
        self.verificationReason = verificationReason
        self.durationSeconds = max(0, durationSeconds)
        self.thumbnailData = thumbnailData
    }

    var missionType: MissionType {
        MissionType(rawValue: missionTypeRaw) ?? .outdoorSky
    }

    var difficulty: MissionDifficulty {
        MissionDifficulty(rawValue: difficultyRaw) ?? .medium
    }
}
