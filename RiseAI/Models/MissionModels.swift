import Foundation

enum MissionCategory: String, CaseIterable, Codable, Identifiable, Sendable {
    case outdoor = "Outdoor"
    case object = "Object"
    case physical = "Physical"
    case routine = "Routine"
    case visual = "Visual Challenge"

    var id: String { rawValue }

    var title: String {
        L10n.tr(rawValue)
    }

    var systemImage: String {
        switch self {
        case .outdoor: return "sun.horizon.fill"
        case .object: return "viewfinder.circle.fill"
        case .physical: return "figure.run"
        case .routine: return "checklist"
        case .visual: return "sparkles.rectangle.stack.fill"
        }
    }
}

enum MissionType: String, CaseIterable, Codable, Identifiable, Sendable {
    case outdoorSky
    case outdoorScene
    case naturalSurroundings
    case householdObject
    case anotherRoomObject
    case physicalActivity
    case morningRoutine
    case visualChallenge

    var id: String { rawValue }

    var category: MissionCategory {
        switch self {
        case .outdoorSky, .outdoorScene, .naturalSurroundings:
            return .outdoor
        case .householdObject, .anotherRoomObject:
            return .object
        case .physicalActivity:
            return .physical
        case .morningRoutine:
            return .routine
        case .visualChallenge:
            return .visual
        }
    }

    var title: String {
        switch self {
        case .outdoorSky:
            return L10n.tr("Outdoor Sky")
        case .outdoorScene:
            return L10n.tr("Outdoor Scene")
        case .naturalSurroundings:
            return L10n.tr("Nature Snapshot")
        case .householdObject:
            return L10n.tr("Household Object")
        case .anotherRoomObject:
            return L10n.tr("Another Room")
        case .physicalActivity:
            return L10n.tr("Physical Reps")
        case .morningRoutine:
            return L10n.tr("Morning Routine")
        case .visualChallenge:
            return L10n.tr("Visual Challenge")
        }
    }

    var shortDescription: String {
        switch self {
        case .outdoorSky:
            return L10n.tr("Step outside or to an open doorway and capture the real sky.")
        case .outdoorScene:
            return L10n.tr("Photograph a full outdoor street, yard, or horizon view.")
        case .naturalSurroundings:
            return L10n.tr("Capture real outdoor trees, plants, grass, or natural light.")
        case .householdObject:
            return L10n.tr("Walk over and photograph a specific everyday object.")
        case .anotherRoomObject:
            return L10n.tr("Leave your bedroom and photograph an item in another room.")
        case .physicalActivity:
            return L10n.tr("Complete sensor-tracked repetitions using device motion.")
        case .morningRoutine:
            return L10n.tr("Finish a timed sequence of intentional morning habits.")
        case .visualChallenge:
            return L10n.tr("Complete a live AI-verified visual prompt to prove you are awake.")
        }
    }

    var systemImage: String {
        switch self {
        case .outdoorSky: return "cloud.sun.fill"
        case .outdoorScene: return "building.2.crop.circle.fill"
        case .naturalSurroundings: return "leaf.fill"
        case .householdObject: return "cup.and.saucer.fill"
        case .anotherRoomObject: return "door.left.hand.open"
        case .physicalActivity: return "figure.strengthtraining.traditional"
        case .morningRoutine: return "list.bullet.clipboard.fill"
        case .visualChallenge: return "eye.circle.fill"
        }
    }

    var requiresGeminiPhoto: Bool {
        switch self {
        case .outdoorSky, .outdoorScene, .naturalSurroundings,
             .householdObject, .anotherRoomObject, .visualChallenge:
            return true
        case .physicalActivity, .morningRoutine:
            return false
        }
    }
}

enum MissionDifficulty: String, CaseIterable, Codable, Identifiable, Sendable {
    case easy
    case medium
    case hard

    var id: String { rawValue }

    var title: String {
        switch self {
        case .easy: return L10n.tr("Gentle")
        case .medium: return L10n.tr("Standard")
        case .hard: return L10n.tr("Strict")
        }
    }

    var minimumConfidence: Double {
        switch self {
        case .easy: return 0.70
        case .medium: return 0.82
        case .hard: return 0.90
        }
    }

    var defaultRepetitions: Int {
        switch self {
        case .easy: return 10
        case .medium: return 20
        case .hard: return 35
        }
    }

    var motionThresholdG: Double {
        switch self {
        case .easy: return 0.45
        case .medium: return 0.65
        case .hard: return 0.85
        }
    }

    var strictnessPromptDirective: String {
        switch self {
        case .easy:
            return "Use standard judgment, still rejecting indoor ceilings, screens, posters, or dark/unrecognizable photos."
        case .medium:
            return "Be strict and require clear visual evidence. Reject ambiguous, heavily cropped, dark, or blurry photos."
        case .hard:
            return "Apply maximum scrutiny. Require unmistakable, sharp, well-lit real-world evidence with rich context and zero ambiguity."
        }
    }
}

enum PhysicalExerciseType: String, CaseIterable, Codable, Identifiable, Sendable {
    case squats
    case jumpingJacks
    case briskWalk
    case activeShakes

    var id: String { rawValue }

    var title: String {
        switch self {
        case .squats: return L10n.tr("Bodyweight Squats")
        case .jumpingJacks: return L10n.tr("Jumping Jacks")
        case .briskWalk: return L10n.tr("Morning Steps")
        case .activeShakes: return L10n.tr("Energizing Shakes")
        }
    }

    var instructions: String {
        switch self {
        case .squats:
            return L10n.tr("Hold your phone firmly at chest height and perform full squats until the counter completes.")
        case .jumpingJacks:
            return L10n.tr("Hold your phone safely in one hand and perform steady jumping jacks.")
        case .briskWalk:
            return L10n.tr("Stand up and walk briskly around your home while holding your phone.")
        case .activeShakes:
            return L10n.tr("Stand up and vigorously shake your phone in rhythmic motions.")
        }
    }

    var unitLabel: String {
        switch self {
        case .squats: return L10n.tr("squats")
        case .jumpingJacks: return L10n.tr("jacks")
        case .briskWalk: return L10n.tr("steps")
        case .activeShakes: return L10n.tr("shakes")
        }
    }

    var minimumIntervalSeconds: TimeInterval {
        switch self {
        case .squats: return 0.85
        case .jumpingJacks: return 0.55
        case .briskWalk: return 0.42
        case .activeShakes: return 0.28
        }
    }
}

struct RoutineStep: Codable, Equatable, Hashable, Identifiable, Sendable {
    var id: UUID
    var title: String
    var detail: String
    var durationSeconds: Int

    init(id: UUID = UUID(), title: String, detail: String, durationSeconds: Int = 20) {
        self.id = id
        self.title = title
        self.detail = detail
        self.durationSeconds = max(5, durationSeconds)
    }

    static var defaultMorningSteps: [RoutineStep] {
        [
            RoutineStep(title: "Hydrate", detail: "Drink a full glass of water.", durationSeconds: 15),
            RoutineStep(title: "Make Your Bed", detail: "Straighten sheets and pillows.", durationSeconds: 25),
            RoutineStep(title: "Morning Stretch", detail: "Reach overhead and loosen your shoulders.", durationSeconds: 20),
            RoutineStep(title: "Fresh Air or Wash Face", detail: "Splash cool water or open the curtains.", durationSeconds: 20)
        ]
    }
}

struct MissionConfiguration: Codable, Equatable, Hashable, Sendable {
    var type: MissionType
    var difficulty: MissionDifficulty
    var targetObject: String
    var targetRoom: String
    var exerciseType: PhysicalExerciseType
    var targetRepetitions: Int
    var routineSteps: [RoutineStep]
    var visualChallengePrompt: String
    var requirePhotoOnRoutineFinish: Bool

    init(
        type: MissionType = .outdoorSky,
        difficulty: MissionDifficulty = .medium,
        targetObject: String = "Coffee Mug",
        targetRoom: String = "Kitchen",
        exerciseType: PhysicalExerciseType = .squats,
        targetRepetitions: Int = 15,
        routineSteps: [RoutineStep] = RoutineStep.defaultMorningSteps,
        visualChallengePrompt: String = "Open a physical book or notebook in bright morning light",
        requirePhotoOnRoutineFinish: Bool = false
    ) {
        self.type = type
        self.difficulty = difficulty
        self.targetObject = targetObject
        self.targetRoom = targetRoom
        self.exerciseType = exerciseType
        self.targetRepetitions = max(5, targetRepetitions)
        self.routineSteps = routineSteps.isEmpty ? RoutineStep.defaultMorningSteps : routineSteps
        self.visualChallengePrompt = visualChallengePrompt
        self.requirePhotoOnRoutineFinish = requirePhotoOnRoutineFinish
    }

    var requiresGeminiAI: Bool {
        type.requiresGeminiPhoto || (type == .morningRoutine && requirePhotoOnRoutineFinish)
    }

    var summaryText: String {
        switch type {
        case .outdoorSky:
            return "Outdoor Sky Photo • \(difficulty.title)"
        case .outdoorScene:
            return "Outdoor Scene Photo • \(difficulty.title)"
        case .naturalSurroundings:
            return "Nature Photo • \(difficulty.title)"
        case .householdObject:
            return "Find \(targetObject) • \(difficulty.title)"
        case .anotherRoomObject:
            return "\(targetRoom): \(targetObject) • \(difficulty.title)"
        case .physicalActivity:
            return "\(targetRepetitions) \(exerciseType.unitLabel.capitalized) • \(difficulty.title)"
        case .morningRoutine:
            let suffix = requirePhotoOnRoutineFinish ? " + AI Photo" : ""
            return "\(routineSteps.count)-Step Routine\(suffix)"
        case .visualChallenge:
            return "Visual Challenge • \(difficulty.title)"
        }
    }

    var instructionHeadline: String {
        switch type {
        case .outdoorSky:
            return "Capture the live outdoor sky"
        case .outdoorScene:
            return "Photograph an outdoor environment"
        case .naturalSurroundings:
            return "Capture real natural surroundings"
        case .householdObject:
            return "Photograph: \(targetObject)"
        case .anotherRoomObject:
            return "Go to the \(targetRoom) & photograph \(targetObject)"
        case .physicalActivity:
            return "Complete \(targetRepetitions) \(exerciseType.title.lowercased())"
        case .morningRoutine:
            return "Complete your \(routineSteps.count)-step morning routine"
        case .visualChallenge:
            return visualChallengePrompt
        }
    }

    static let presetObjects: [String] = [
        "Coffee Mug",
        "Toothbrush",
        "Kitchen Sink",
        "House Keys",
        "Running Shoes",
        "Water Bottle",
        "Kettle",
        "Front Door"
    ]

    static let presetRooms: [String] = [
        "Kitchen",
        "Bathroom",
        "Living Room",
        "Hallway",
        "Balcony",
        "Home Office"
    ]

    static let presetVisualChallenges: [String] = [
        "Open a physical book or notebook in bright light",
        "Hold a handwritten note showing today's day of the week",
        "Show a freshly poured glass of water next to a window",
        "Show your neatly made bed in a well-lit room"
    ]
}

/// Token issued exclusively by a verified mission engine upon genuine completion.
/// ActiveAlarmView refuses to dismiss an active alarm without this verified token.
struct MissionCompletionToken: Equatable, Sendable {
    let id: UUID
    let alarmID: UUID
    let missionType: MissionType
    let verifiedAt: Date
    let confidence: Double
    let reason: String
    let attemptsCount: Int
    let optionalThumbnailData: Data?

    init(
        id: UUID = UUID(),
        alarmID: UUID,
        missionType: MissionType,
        verifiedAt: Date = Date(),
        confidence: Double,
        reason: String,
        attemptsCount: Int,
        optionalThumbnailData: Data? = nil
    ) {
        self.id = id
        self.alarmID = alarmID
        self.missionType = missionType
        self.verifiedAt = verifiedAt
        self.confidence = confidence
        self.reason = reason
        self.attemptsCount = attemptsCount
        self.optionalThumbnailData = optionalThumbnailData
    }
}

enum VerificationOutcome: Equatable, Sendable {
    case approved(confidence: Double, reason: String)
    case rejected(confidence: Double, reason: String)
    case networkError(message: String)
    case missingAPIKey
    case antiReplayRejected(reason: String)

    var isApproved: Bool {
        if case .approved = self { return true }
        return false
    }
}
