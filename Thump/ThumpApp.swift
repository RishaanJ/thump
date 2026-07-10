//
//  ThumpApp.swift
//  Thump
//
//  Created by rishaan on 7/9/26.
//

import SwiftUI

@main
struct ThumpApp: App {
    @StateObject private var engine = TapEngine()

    var body: some Scene {
        Window("Thump", id: "main") {
            ContentView()
                .environmentObject(engine)
                .task {
                    guard !OnboardingController.isCompleted else { return }
                    try? await Task.sleep(for: .milliseconds(400))
                    OnboardingController.shared.present(engine: engine)
                }
        }
        .defaultSize(width: 540, height: 680)

        MenuBarExtra("Thump", systemImage: "hand.tap.fill") {
            MenuBarView()
                .environmentObject(engine)
        }
    }
}

struct MenuBarView: View {
    @EnvironmentObject var engine: TapEngine
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Toggle("Listening for taps", isOn: $engine.listening)
        Button("Open Thump") {
            openWindow(id: "main")
            NSApp.activate()
        }
        Button("Replay Onboarding") {
            OnboardingController.shared.present(engine: engine)
        }
        Divider()
        Button("Quit Thump") {
            NSApp.terminate(nil)
        }
    }
}
