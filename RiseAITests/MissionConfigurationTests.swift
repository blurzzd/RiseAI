import Foundation
import XCTest
@testable import RiseAI

final class MissionConfigurationTests: XCTestCase {
    func testDifferentAlarmsSupportDistinctMissions() {
        let skyAlarm = AlarmItem(
            hour: 6,
            minute: 30,
            label: "Sky Alarm",
            missionConfiguration: MissionConfiguration(type: .outdoorSky, difficulty: .hard)
        )
        let objectAlarm = AlarmItem(
            hour: 7,
            minute: 15,
            label: "Coffee Alarm",
            missionConfiguration: MissionConfiguration(type: .householdObject, difficulty: .medium, targetObject: "Espresso Machine")
        )
        let squatsAlarm = AlarmItem(
            hour: 8,
            minute: 0,
            label: "Workout Alarm",
            missionConfiguration: MissionConfiguration(type: .physicalActivity, difficulty: .easy, exerciseType: .squats, targetRepetitions: 20)
        )

        XCTAssertTrue(skyAlarm.missionConfiguration.requiresGeminiAI)
        XCTAssertTrue(objectAlarm.missionConfiguration.requiresGeminiAI)
        XCTAssertFalse(squatsAlarm.missionConfiguration.requiresGeminiAI)
        XCTAssertEqual(objectAlarm.missionConfiguration.targetObject, "Espresso Machine")
        XCTAssertEqual(squatsAlarm.missionConfiguration.targetRepetitions, 20)
    }

    func testPromptBuilderIncludesAntiSpoofAndMissionCriteria() {
        let skyMission = MissionConfiguration(type: .outdoorSky, difficulty: .hard)
        let skyPrompt = GeminiPromptBuilder.buildPrompt(for: skyMission)
        XCTAssertTrue(skyPrompt.contains("outdoor environment with visible sky"))
        XCTAssertTrue(skyPrompt.contains("television"))
        XCTAssertTrue(skyPrompt.contains("approved"))

        let roomMission = MissionConfiguration(
            type: .anotherRoomObject,
            difficulty: .medium,
            targetObject: "Toothbrush",
            targetRoom: "Bathroom"
        )
        let roomPrompt = GeminiPromptBuilder.buildPrompt(for: roomMission)
        XCTAssertTrue(roomPrompt.contains("Toothbrush"))
        XCTAssertTrue(roomPrompt.contains("Bathroom"))
    }

    func testPhysicalMissionVerifierEnforcesTargetReps() {
        let alarmID = UUID()
        let mission = MissionConfiguration(type: .physicalActivity, difficulty: .medium, exerciseType: .squats, targetRepetitions: 15)

        XCTAssertNil(PhysicalMissionVerifier.verify(completedReps: 14, alarmID: alarmID, mission: mission))
        let token = PhysicalMissionVerifier.verify(completedReps: 15, alarmID: alarmID, mission: mission)
        XCTAssertNotNil(token)
        XCTAssertEqual(token?.alarmID, alarmID)
        XCTAssertEqual(token?.missionType, .physicalActivity)
    }

    func testRoutineMissionVerifierRequiresAllSteps() {
        let alarmID = UUID()
        let steps = [
            RoutineStep(title: "Water", detail: "Drink water", durationSeconds: 10),
            RoutineStep(title: "Stretch", detail: "Stretch arms", durationSeconds: 15)
        ]
        let mission = MissionConfiguration(type: .morningRoutine, routineSteps: steps)

        XCTAssertNil(RoutineMissionVerifier.verify(completedStepIDs: [steps[0].id], alarmID: alarmID, mission: mission))
        let token = RoutineMissionVerifier.verify(completedStepIDs: Set(steps.map(\.id)), alarmID: alarmID, mission: mission)
        XCTAssertNotNil(token)
        XCTAssertEqual(token?.missionType, .morningRoutine)
    }

    @MainActor
    func testMotionActivityTrackerCountsDistinctReps() {
        let tracker = MotionActivityTracker()
        tracker.startTracking(exercise: .activeShakes, difficulty: .easy, targetReps: 3, hapticsEnabled: false)

        // Feed 3 clear peaks separated by valley and minimum debounce interval.
        tracker.processAccelerationSample(x: 0.9, y: 0.2, z: 0.1, timestamp: 1.0)
        tracker.processAccelerationSample(x: 0.05, y: 0.05, z: 0.05, timestamp: 1.1)
        tracker.processAccelerationSample(x: 0.85, y: 0.3, z: 0.1, timestamp: 1.5)
        tracker.processAccelerationSample(x: 0.02, y: 0.02, z: 0.02, timestamp: 1.6)
        tracker.processAccelerationSample(x: 0.95, y: 0.2, z: 0.1, timestamp: 2.0)

        XCTAssertEqual(tracker.completedReps, 3)
        XCTAssertTrue(tracker.isGoalReached)
    }
}
