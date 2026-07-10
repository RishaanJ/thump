//
//  ContentView.swift
//  Thump
//
//  Created by rishaan on 7/9/26.
//

import SwiftUI
import Charts

struct ContentView: View {
    @EnvironmentObject var engine: TapEngine

    var body: some View {
        Form {
            statusSection
            signalSection
            sensitivitySection
            actionsSection
        }
        .formStyle(.grouped)
        .navigationTitle("Thump")
    }

    private var statusSection: some View {
        Section {
            Toggle("Listening for taps", isOn: $engine.listening)
            LabeledContent("Sensor") {
                Label(
                    engine.sensorConnected ? "Connected" : "Not found",
                    systemImage: engine.sensorConnected ? "checkmark.circle.fill" : "xmark.circle.fill"
                )
                .foregroundStyle(engine.sensorConnected ? .green : .red)
            }
            if !engine.permissionGranted {
                Label(
                    "Thump needs Input Monitoring access to read the accelerometer. Enable it in System Settings → Privacy & Security → Input Monitoring, then relaunch.",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .foregroundStyle(.orange)
            }
        }
    }

    private var signalSection: some View {
        Section("Live signal — tap next to your trackpad") {
            Chart {
                ForEach(Array(engine.chartSamples.enumerated()), id: \.offset) { index, value in
                    LineMark(x: .value("Time", index), y: .value("Deviation", value))
                }
                RuleMark(y: .value("Threshold", engine.threshold))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .foregroundStyle(.red)
            }
            .chartXAxis(.hidden)
            .chartXScale(domain: 0...300)
            .chartYScale(domain: 0...max(engine.threshold * 2.5, 0.15))
            .frame(height: 140)

            HStack {
                Image(systemName: "hand.tap.fill")
                Text(detectionText)
                    .contentTransition(.opacity)
            }
            .foregroundStyle(recentDetection ? Color.accentColor : .secondary)
            .animation(.easeOut(duration: 0.3), value: engine.lastDetection)
        }
    }

    private var recentDetection: Bool {
        guard let detection = engine.lastDetection else { return false }
        return Date().timeIntervalSince(detection.date) < 1.5
    }

    private var detectionText: String {
        guard let detection = engine.lastDetection, recentDetection else {
            return "Waiting for taps…"
        }
        switch detection.count {
        case 1: return "Single tap!"
        case 2: return "Double tap!"
        default: return "Triple tap!"
        }
    }

    private var sensitivitySection: some View {
        Section("Sensitivity") {
            Slider(value: $engine.threshold, in: 0.02...0.3) {
                Text("Threshold")
            } minimumValueLabel: {
                Text("High")
            } maximumValueLabel: {
                Text("Low")
            }
            Text("Lower threshold = more sensitive. Tap next to the trackpad and adjust so taps cross the red line but typing doesn't.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var actionsSection: some View {
        Section("Actions") {
            ForEach(1...3, id: \.self) { count in
                ActionRow(title: rowTitle(count), config: binding(for: count))
            }
        }
    }

    private func rowTitle(_ count: Int) -> String {
        switch count {
        case 1: "Single tap"
        case 2: "Double tap"
        default: "Triple tap"
        }
    }

    private func binding(for count: Int) -> Binding<ActionConfig> {
        Binding(
            get: { engine.actions[count] ?? ActionConfig() },
            set: { engine.actions[count] = $0 }
        )
    }
}

struct ActionRow: View {
    let title: String
    @Binding var config: ActionConfig

    var body: some View {
        VStack(alignment: .leading) {
            Picker(title, selection: $config.type) {
                ForEach(ActionType.allCases) { type in
                    Text(type.label).tag(type)
                }
            }
            if config.type.needsParameter {
                TextField(config.type.parameterPlaceholder, text: $config.parameter)
                    .textFieldStyle(.roundedBorder)
            }
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(TapEngine())
}
