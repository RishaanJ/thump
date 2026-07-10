//
//  ActionFeedback.swift
//  Thump
//
//  A brief, system-wide "action fired" confirmation: a glowing border pulses
//  around the screen edge whenever a tap runs a configured action. The overlay
//  is a transparent, click-through window that floats above other apps, so the
//  feedback shows no matter which app is focused.
//

import AppKit
import SwiftUI
import Combine

@MainActor
final class ActionFeedback: ObservableObject {
    static let shared = ActionFeedback()

    @Published var flashID = 0
    @Published var tapCount = 1

    private var window: NSWindow?

    private func ensureWindow() {
        guard window == nil, let screen = NSScreen.main else { return }
        let window = NSWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true          // fully click-through
        window.level = .screenSaver               // above normal + full-screen apps
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: FeedbackBorder(model: self))
        window.orderFrontRegardless()
        self.window = window
    }

    func flash(count: Int) {
        ensureWindow()
        // Keep the overlay on the screen the pointer/active app is using.
        if let screen = NSScreen.main {
            window?.setFrame(screen.frame, display: false)
        }
        tapCount = count
        flashID += 1
    }
}

/// The glowing inset border that pulses on each `flashID` bump.
private struct FeedbackBorder: View {
    @ObservedObject var model: ActionFeedback
    @State private var intensity = 0.0

    var body: some View {
        RoundedRectangle(cornerRadius: 46, style: .continuous)
            .strokeBorder(Color.white, lineWidth: 3 + 5 * intensity)
            .shadow(color: .white.opacity(0.9 * intensity), radius: 26 * intensity)
            .shadow(color: accent.opacity(0.7 * intensity), radius: 44 * intensity)
            .padding(5)
            .opacity(intensity)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .onChange(of: model.flashID) { _, _ in
                intensity = 1
                withAnimation(.easeOut(duration: 0.55)) { intensity = 0 }
            }
    }

    // Subtle tint so single/double/triple taps read slightly differently.
    private var accent: Color {
        switch model.tapCount {
        case 1: Color(red: 0.55, green: 0.65, blue: 1.0)
        case 2: Color(red: 0.55, green: 0.95, blue: 0.75)
        default: Color(red: 1.0, green: 0.70, blue: 0.45)
        }
    }
}
