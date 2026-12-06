import Combine
import CoreMotion
import Foundation
import UIKit

@MainActor
final class MotionActivityTracker: ObservableObject {
    @Published private(set) var completedReps: Int = 0
    @Published private(set) var liveIntensity: Double = 0
    @Published private(set) var isTracking: Bool = false
    @Published private(set) var sensorStatusMessage: String?

    private let motionManager = CMMotionManager()
    private var lastRepTimestamp: TimeInterval = 0
    private var isAwaitingValley: Bool = false
    private var exerciseType: PhysicalExerciseType = .squats
    private var difficulty: MissionDifficulty = .medium
    private var targetReps: Int = 15
    private var hapticsEnabled: Bool = true

    var progress: Double {
        guard targetReps > 0 else { return 0 }
        return min(1.0, Double(completedReps) / Double(targetReps))
    }

    var isGoalReached: Bool {
        completedReps >= targetReps
    }

    func startTracking(
        exercise: PhysicalExerciseType,
        difficulty: MissionDifficulty,
        targetReps: Int,
        hapticsEnabled: Bool
    ) {
        stopTracking()
        self.exerciseType = exercise
        self.difficulty = difficulty
        self.targetReps = max(1, targetReps)
        self.hapticsEnabled = hapticsEnabled
        self.completedReps = 0
        self.liveIntensity = 0
        self.lastRepTimestamp = 0
        self.isAwaitingValley = false

        guard motionManager.isDeviceMotionAvailable else {
            isTracking = false
            sensorStatusMessage = "Motion sensors are unavailable on this device (such as the iOS Simulator). Use a physical iPhone to track live repetitions."
            return
        }

        sensorStatusMessage = nil
        motionManager.deviceMotionUpdateInterval = 1.0 / 50.0
        isTracking = true

        motionManager.startDeviceMotionUpdates(to: .main) { [weak self] motion, error in
            guard let self else { return }
            if let error {
                self.sensorStatusMessage = "Motion sensor error: \(error.localizedDescription)"
                return
            }
            guard let acc = motion?.userAcceleration else { return }
            self.processAccelerationSample(
                x: acc.x,
                y: acc.y,
                z: acc.z,
                timestamp: motion?.timestamp ?? Date().timeIntervalSinceReferenceDate
            )
        }
    }

    func stopTracking() {
        motionManager.stopDeviceMotionUpdates()
        isTracking = false
    }

    /// Processes a single user-acceleration sample in G-units. Exposed internally for deterministic unit testing.
    func processAccelerationSample(x: Double, y: Double, z: Double, timestamp: TimeInterval) {
        guard !isGoalReached else { return }

        let magnitude: Double
        switch exerciseType {
        case .squats:
            // Emphasize vertical axis movement while still accounting for phone orientation.
            magnitude = sqrt((x * x * 0.4) + (y * y * 1.15) + (z * z * 0.65))
        case .jumpingJacks, .activeShakes, .briskWalk:
            magnitude = sqrt(x * x + y * y + z * z)
        }

        let threshold = difficulty.motionThresholdG
        liveIntensity = min(1.0, magnitude / max(0.2, threshold * 1.4))

        if isAwaitingValley {
            if magnitude < threshold * 0.45 {
                isAwaitingValley = false
            }
            return
        }

        if magnitude >= threshold {
            let elapsed = timestamp - lastRepTimestamp
            if lastRepTimestamp == 0 || elapsed >= exerciseType.minimumIntervalSeconds {
                completedReps += 1
                lastRepTimestamp = timestamp
                isAwaitingValley = true

                if hapticsEnabled {
                    let feedback = UIImpactFeedbackGenerator(style: .medium)
                    feedback.impactOccurred()
                }

                if isGoalReached {
                    stopTracking()
                }
            }
        }
    }
}
