//
//  TapEngine.swift
//  Thump
//
//  Glues the accelerometer, tap detector, and actions together, and publishes
//  state for the UI: live signal buffer, sensor status, and last detection.
//

import AppKit
import Combine

final class TapEngine: ObservableObject {
    struct Detection: Equatable {
        let count: Int
        let date: Date
    }

    // Sensitivity is a threshold in g's: lower = more sensitive. Onboarding runs
    // sensitive so gentle taps register in the ball game; daily use sits firmer
    // (middle, leaning firm) so ordinary typing/handling doesn't fire actions.
    static let onboardingThreshold = 0.045
    static let dailyThreshold = 0.14

    @Published var sensorConnected = false
    @Published var permissionGranted = true
    @Published var chartSamples: [Double] = []
    @Published var lastDetection: Detection?

    /// While true (onboarding overlay is up), taps are routed to `onboardingSpike`
    /// instead of running configured actions.
    @Published var onboardingActive = false
    var onboardingSpike: (() -> Void)?

    @Published var listening: Bool {
        didSet { UserDefaults.standard.set(listening, forKey: "listening") }
    }

    @Published var threshold: Double {
        didSet {
            detector.threshold = threshold
            UserDefaults.standard.set(threshold, forKey: "threshold")
        }
    }

    @Published var actions: [Int: ActionConfig] {
        didSet {
            if let data = try? JSONEncoder().encode(actions) {
                UserDefaults.standard.set(data, forKey: "actions")
            }
        }
    }

    private let accelerometer = SPUAccelerometer()
    private let detector = TapDetector()

    // The sensor streams at 100–800 Hz; the chart holds the peak deviation per
    // 10 ms bucket so the UI stays at ~100 points/s regardless of sensor rate.
    private var buffer: [Double] = []
    private var bucketMax = 0.0
    private var bucketStart = Date.distantPast
    private var lastPublish = Date.distantPast
    private let bucketInterval: TimeInterval = 0.01
    private let maxBufferCount = 300

    init() {
        let defaults = UserDefaults.standard
        listening = defaults.object(forKey: "listening") as? Bool ?? true
        threshold = defaults.object(forKey: "threshold") as? Double ?? TapEngine.dailyThreshold
        if let data = defaults.data(forKey: "actions"),
           let saved = try? JSONDecoder().decode([Int: ActionConfig].self, from: data) {
            actions = saved
        } else {
            actions = [1: ActionConfig(), 2: ActionConfig(), 3: ActionConfig()]
        }

        detector.threshold = threshold
        detector.onTaps = { [weak self] count in
            guard let self else { return }
            lastDetection = Detection(count: count, date: Date())
            guard listening, !onboardingActive,
                  let config = actions[count], config.type != .none else { return }
            ActionRunner.perform(config)
            ActionFeedback.shared.flash(count: count)
        }
        detector.onSpike = { [weak self] in
            guard let self, onboardingActive else { return }
            onboardingSpike?()
        }

        accelerometer.onConnectionChange = { [weak self] connected in
            self?.sensorConnected = connected
        }
        accelerometer.onSample = { [weak self] x, y, z in
            self?.handleSample(x: x, y: y, z: z)
        }

        permissionGranted = SPUAccelerometer.requestAccess()
        accelerometer.start()

        // Suppress tap detection while typing — keystrokes vibrate the chassis.
        NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] _ in
            self?.detector.lastKeystroke = Date()
        }
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.detector.lastKeystroke = Date()
            return event
        }
    }

    func refreshPermission() {
        permissionGranted = SPUAccelerometer.accessGranted
    }

    private func handleSample(x: Double, y: Double, z: Double) {
        let deviation = detector.process(x: x, y: y, z: z)

        let now = Date()
        bucketMax = max(bucketMax, deviation)
        guard now.timeIntervalSince(bucketStart) >= bucketInterval else { return }
        bucketStart = now
        buffer.append(bucketMax)
        bucketMax = 0
        if buffer.count > maxBufferCount {
            buffer.removeFirst(buffer.count - maxBufferCount)
        }

        if now.timeIntervalSince(lastPublish) >= 1.0 / 30.0 {
            lastPublish = now
            chartSamples = buffer
        }
    }
}
