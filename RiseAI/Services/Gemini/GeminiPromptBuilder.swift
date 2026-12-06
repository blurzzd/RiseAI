import Foundation

struct GeminiPromptBuilder: Sendable {
    static let verificationSchema = GeminiGenerateContentRequest.ResponseSchema(
        type: "OBJECT",
        properties: [
            "approved": .init(
                type: "BOOLEAN",
                description: "True only when the photograph genuinely satisfies all verification criteria."
            ),
            "confidence": .init(
                type: "NUMBER",
                description: "Confidence score from 0.0 to 1.0."
            ),
            "reason": .init(
                type: "STRING",
                description: "Concise, specific explanation of what is visible and why the photo passed or failed."
            )
        ],
        required: ["approved", "confidence", "reason"]
    )

    static func buildPrompt(for mission: MissionConfiguration, captureDate: Date = Date()) -> String {
        let antiSpoofRules = """
        Anti-spoofing & quality checks:
        - Reject if the photograph appears to be a ceiling, wall, television, computer monitor, smartphone screen, tablet, printed photograph, poster, or artwork instead of a real physical scene.
        - Reject if the image is too dark, pitch black, severely blurry, occluded by a finger, or too ambiguous to verify.
        - Do not automatically approve an image merely because it contains expected colors (such as blue for sky or green for plants).
        - Difficulty directive: \(mission.difficulty.strictnessPromptDirective)
        - If uncertain, set "approved" to false and explain clearly what the user should adjust on retry.
        """

        let missionSpecificPrompt: String
        switch mission.type {
        case .outdoorSky:
            missionSpecificPrompt = """
            You are an image verification system for a wake-up alarm application.
            Determine whether the submitted photograph genuinely appears to show an outdoor environment with visible sky.
            Evaluate:
            - Whether real sky is clearly visible (daylight, dawn, dusk, or overcast outdoor sky).
            - Whether the environment appears genuinely outdoors (or clearly looking out into open outdoor air, not merely a tiny indoor reflection).
            - Whether the image appears to show an actual outdoor scene rather than a screen, ceiling, lamp, or indoor blue surface.
            """

        case .outdoorScene:
            missionSpecificPrompt = """
            You are an image verification system for a wake-up alarm application.
            Determine whether the submitted photograph genuinely appears to show an outdoor scene (such as a street, yard, courtyard, buildings from outside, balcony exterior, or open landscape).
            Evaluate:
            - Whether the camera is clearly capturing a real outdoor setting with natural exterior depth and lighting.
            - Whether the image is truly outside rather than an indoor room or a picture displayed on a screen.
            """

        case .naturalSurroundings:
            missionSpecificPrompt = """
            You are an image verification system for a wake-up alarm application.
            Determine whether the submitted photograph genuinely shows outdoor natural surroundings such as real trees, foliage, grass, gardens, plants in outdoor daylight, or natural landscape features.
            Evaluate:
            - Whether real natural elements are clearly visible in an authentic physical scene.
            - Reject artificial screens, wallpapers, or dark unrecognizable silhouettes.
            """

        case .householdObject:
            let objectName = mission.targetObject.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedObject = objectName.isEmpty ? "Coffee Mug" : objectName
            missionSpecificPrompt = """
            You are an image verification system for a wake-up alarm application.
            Determine whether the submitted photograph genuinely shows the requested real physical household object: "\(resolvedObject)".
            Evaluate:
            - Whether "\(resolvedObject)" is clearly recognizable as a real physical object in the photograph.
            - Whether the photo was taken in an actual room rather than photographing a screen or printed picture of the object.
            """

        case .anotherRoomObject:
            let roomName = mission.targetRoom.trimmingCharacters(in: .whitespacesAndNewlines)
            let objectName = mission.targetObject.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedRoom = roomName.isEmpty ? "Kitchen" : roomName
            let resolvedObject = objectName.isEmpty ? "Coffee Mug" : objectName
            missionSpecificPrompt = """
            You are an image verification system for a wake-up alarm application.
            Determine whether the submitted photograph genuinely shows the requested object "\(resolvedObject)" inside a setting consistent with a "\(resolvedRoom)" (not a dark bedroom bed/pillow).
            Evaluate:
            - Whether "\(resolvedObject)" is clearly visible as a real physical item.
            - Whether the background context reasonably aligns with a "\(resolvedRoom)" and indicates the user got out of bed.
            """

        case .visualChallenge:
            let prompt = mission.visualChallengePrompt.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedChallenge = prompt.isEmpty
                ? "An open physical book or notebook in bright lighting"
                : prompt
            missionSpecificPrompt = """
            You are an image verification system for a wake-up alarm application.
            Determine whether the submitted photograph genuinely satisfies the following real-world visual challenge:
            Challenge: "\(resolvedChallenge)"
            Evaluate:
            - Whether the requested real-world scene, text, or action is clearly visible and authentic.
            - Whether lighting and focus are sufficient to confirm completion with high certainty.
            """

        case .morningRoutine:
            missionSpecificPrompt = """
            You are an image verification system for a wake-up alarm application.
            The user has finished their morning routine and submitted a confirmation photo showing they are awake and active in a well-lit environment (e.g., made bed, bathroom/kitchen, glass of water, or open curtains).
            Evaluate:
            - Whether the photo clearly shows a well-lit, real morning environment proving the user is up and out of bed.
            """

        case .physicalActivity:
            missionSpecificPrompt = """
            You are an image verification system for a wake-up alarm application.
            Verify whether the submitted photograph shows a real, well-lit wake-up environment.
            """
        }

        let isoDate = ISO8601DateFormatter().string(from: captureDate)
        return """
        \(missionSpecificPrompt)

        \(antiSpoofRules)

        Capture timestamp (UTC): \(isoDate)

        Return ONLY valid JSON matching this exact structure:
        {
          "approved": true,
          "confidence": 0.95,
          "reason": "Concise explanation of visual evidence"
        }
        """
    }
}
