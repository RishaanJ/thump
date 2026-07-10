//
//  OnboardingController.swift
//  Thump
//
//  Presents the onboarding as a borderless full-screen overlay window that
//  dims and blurs the desktop behind it, Raycast-style.
//

import AppKit
import SwiftUI

final class OnboardingController {
    static let shared = OnboardingController()

    static var isCompleted: Bool {
        UserDefaults.standard.bool(forKey: "onboardingCompleted")
    }

    private var window: NSWindow?
    private weak var engine: TapEngine?

    func present(engine: TapEngine) {
        guard window == nil, let screen = NSScreen.main else { return }
        self.engine = engine
        engine.onboardingActive = true
        // Run sensitive throughout onboarding so gentle taps register.
        engine.threshold = TapEngine.onboardingThreshold

        let window = OverlayWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        window.isMovable = false

        let root = OnboardingView(engine: engine) { [weak self] in
            self?.dismiss()
        }
        window.contentView = NSHostingView(rootView: root)

        window.alphaValue = 0
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.45
            window.animator().alphaValue = 1
        }
        self.window = window
    }

    /// Drops the overlay below System Settings so the user can flip the permission toggle.
    func stepAside() {
        window?.level = .normal
    }

    func comeBack() {
        window?.level = .floating
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    private func dismiss() {
        guard let window else { return }
        engine?.onboardingActive = false
        engine?.onboardingSpike = nil
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.5
            window.animator().alphaValue = 0
        }
        Task {
            try? await Task.sleep(for: .milliseconds(550))
            window.orderOut(nil)
            self.window = nil
        }
    }
}

/// Borderless windows refuse key status by default; the onboarding needs it
/// for buttons, sliders, and keyboard shortcuts (Esc to skip, Return to continue).
private final class OverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
