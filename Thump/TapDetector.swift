//
//  TapDetector.swift
//  Thump
//
//  Turns the raw accelerometer stream into single/double/triple tap events.
//  A tap is a rising edge of |a| deviating sharply from the gravity baseline;
//  taps within `groupWindow` of each other are grouped into one gesture.
//

import Foundation

final class TapDetector {
    var threshold = 0.08            // g's of deviation that count as a tap
    var groupWindow: TimeInterval = 0.35
    var debounce: TimeInterval = 0.12
    var typingSuppression: TimeInterval = 0.5

    var lastKeystroke = Date.distantPast
    var onTaps: ((Int) -> Void)?
    var onSpike: (() -> Void)?      // fires immediately per raw tap, before grouping

    private var baseline = 1.0      // slow-moving average of |a|, tracks gravity/tilt
    private var wasAboveThreshold = false
    private var lastSpike = Date.distantPast
    private var pendingTaps = 0
    private var generation = 0

    /// Feed one sample; returns the deviation from baseline (for the live chart).
    func process(x: Double, y: Double, z: Double) -> Double {
        let magnitude = (x * x + y * y + z * z).squareRoot()
        let deviation = abs(magnitude - baseline)
        baseline += (magnitude - baseline) * 0.02

        let above = deviation > threshold
        let risingEdge = above && !wasAboveThreshold
        wasAboveThreshold = above

        if risingEdge { registerSpike() }
        return deviation
    }

    private func registerSpike() {
        let now = Date()
        guard now.timeIntervalSince(lastSpike) > debounce,
              now.timeIntervalSince(lastKeystroke) > typingSuppression
        else { return }

        lastSpike = now
        pendingTaps += 1
        generation += 1
        let expected = generation
        onSpike?()

        Task {
            try? await Task.sleep(for: .seconds(groupWindow))
            // Only fire if no further tap arrived during the window.
            guard generation == expected, pendingTaps > 0 else { return }
            let count = min(pendingTaps, 3)
            pendingTaps = 0
            onTaps?(count)
        }
    }
}
