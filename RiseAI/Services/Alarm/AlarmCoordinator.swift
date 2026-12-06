import AVFoundation
import Combine
import Foundation
import UIKit

@MainActor
final class AlarmAudioEngine: ObservableObject {
    @Published private(set) var isRinging: Bool = false

    private var player: AVAudioPlayer?
    private var previewPlayer: AVAudioPlayer?
    private var hapticTimer: Timer?

    func startAlarmPlayback(sound: AlarmSound, hapticsEnabled: Bool) {
        stopPreview()
        configureAudioSession()

        if let url = sound.bundleURL {
            do {
                let audioPlayer = try AVAudioPlayer(contentsOf: url)
                audioPlayer.numberOfLoops = -1
                audioPlayer.volume = 1.0
                audioPlayer.prepareToPlay()
                audioPlayer.play()
                self.player = audioPlayer
            } catch {
                self.player = nil
            }
        }

        isRinging = true
        if hapticsEnabled {
            startHapticPulse()
        }
    }

    func stopAlarmPlayback() {
        player?.stop()
        player = nil
        hapticTimer?.invalidate()
        hapticTimer = nil
        isRinging = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func previewSound(_ sound: AlarmSound) {
        stopPreview()
        guard let url = sound.bundleURL else { return }
        configureAudioSession()
        do {
            let audioPlayer = try AVAudioPlayer(contentsOf: url)
            audioPlayer.numberOfLoops = 0
            audioPlayer.volume = 0.85
            audioPlayer.prepareToPlay()
            audioPlayer.play()
            self.previewPlayer = audioPlayer
        } catch {
            self.previewPlayer = nil
        }
    }

    func stopPreview() {
        previewPlayer?.stop()
        previewPlayer = nil
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [.duckOthers])
            try session.setActive(true)
        } catch {
            // Audio session configuration can fail on headless simulators; degrade gracefully.
        }
    }

    private func startHapticPulse() {
        hapticTimer?.invalidate()
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(.warning)

        hapticTimer = Timer.scheduledTimer(withTimeInterval: 1.4, repeats: true) { _ in
            Task { @MainActor in
                let feedback = UINotificationFeedbackGenerator()
                feedback.notificationOccurred(.warning)
            }
        }
    }
}

@MainActor
final class AlarmCoordinator: ObservableObject {
    @Published private(set) var engineMode: AlarmEngineMode
    @Published private(set) var authorizationStatus: AlarmAuthorizationStatus = .notDetermined
    @Published private(set) var lastScheduleWarning: String?

    private let notificationScheduler: AlarmScheduling
    private let alarmKitScheduler: AlarmScheduling?
    let audioEngine: AlarmAudioEngine

    init(
        notificationScheduler: AlarmScheduling = NotificationAlarmScheduler(),
        audioEngine: AlarmAudioEngine? = nil
    ) {
        self.notificationScheduler = notificationScheduler
        self.audioEngine = audioEngine ?? AlarmAudioEngine()

        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            self.alarmKitScheduler = AlarmKitScheduler()
            self.engineMode = .alarmKit
        } else {
            self.alarmKitScheduler = nil
            self.engineMode = .localNotificationsFallback
        }
        #else
        self.alarmKitScheduler = nil
        self.engineMode = .localNotificationsFallback
        #endif
    }

    func refreshAuthorizationStatus() async {
        if let alarmKitScheduler {
            let status = await alarmKitScheduler.currentAuthorizationStatus()
            if status == .authorized {
                engineMode = .alarmKit
                authorizationStatus = .authorized
                return
            }
        }
        authorizationStatus = await notificationScheduler.currentAuthorizationStatus()
    }

    func requestPermissions() async -> AlarmAuthorizationStatus {
        // Request local notifications permission first so fallback alerts always work.
        let notifStatus = await notificationScheduler.requestAuthorization()

        if let alarmKitScheduler {
            let alarmKitStatus = await alarmKitScheduler.requestAuthorization()
            if alarmKitStatus == .authorized {
                engineMode = .alarmKit
                authorizationStatus = .authorized
                lastScheduleWarning = nil
                return .authorized
            } else {
                engineMode = .localNotificationsFallback
                authorizationStatus = notifStatus
                return notifStatus
            }
        }

        engineMode = .localNotificationsFallback
        authorizationStatus = notifStatus
        return notifStatus
    }

    func syncSchedule(for alarm: AlarmItem) async {
        let descriptor = AlarmScheduleDescriptor(from: alarm)

        if !alarm.isEnabled {
            await cancelAlarm(id: alarm.id)
            return
        }

        if let alarmKitScheduler {
            do {
                try await alarmKitScheduler.scheduleAlarm(descriptor)
                // Keep notification fallback clear when AlarmKit succeeded to avoid double alerts.
                await notificationScheduler.cancelAlarm(id: alarm.id)
                engineMode = .alarmKit
                lastScheduleWarning = nil
                return
            } catch {
                // On unsigned/sideloaded builds without the AlarmKit entitlement or on Simulator,
                // automatically fall back to local notifications and explain why in Settings.
                engineMode = .localNotificationsFallback
                lastScheduleWarning = "AlarmKit could not register on this device build (\(error.localizedDescription)). Using Time-Sensitive notification fallback."
            }
        }

        do {
            try await notificationScheduler.scheduleAlarm(descriptor)
        } catch {
            lastScheduleWarning = "Unable to schedule local notification: \(error.localizedDescription)"
        }
    }

    func scheduleSnooze(for alarm: AlarmItem) async {
        let descriptor = AlarmScheduleDescriptor(from: alarm)
        if engineMode == .alarmKit, let alarmKitScheduler {
            do {
                try await alarmKitScheduler.scheduleSnooze(for: descriptor, minutes: alarm.snoozeDurationMinutes)
                return
            } catch {
                engineMode = .localNotificationsFallback
            }
        }
        try? await notificationScheduler.scheduleSnooze(for: descriptor, minutes: alarm.snoozeDurationMinutes)
    }

    func cancelAlarm(id: UUID) async {
        if let alarmKitScheduler {
            await alarmKitScheduler.cancelAlarm(id: id)
        }
        await notificationScheduler.cancelAlarm(id: id)
    }

    func stopSystemAlarm(id: UUID) async {
        if let alarmKitScheduler {
            await alarmKitScheduler.stopActiveAlarm(id: id)
        }
        await notificationScheduler.stopActiveAlarm(id: id)
    }
}
