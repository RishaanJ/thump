//
//  OnboardingSteps.swift
//  Thump
//
//  The non-game onboarding steps: hero welcome, permission grant,
//  action setup, and the confetti finale.
//
//  Note on tap routing: steps claim `engine.onboardingSpike` in onAppear and
//  never clear it in onDisappear — during a step transition the incoming
//  view's onAppear fires BEFORE the outgoing view's onDisappear, so clearing
//  there would wipe the new step's handler.
//

import SwiftUI
import Combine

// MARK: - Hero

struct HeroStep: View {
    @ObservedObject var engine: TapEngine
    let onContinue: () -> Void

    @State private var appeared = false
    @State private var tapBump = false
    @State private var shocks: [Date] = []

    var body: some View {
        ZStack {
            ShockwaveCanvas(shocks: shocks)

            VStack(spacing: 26) {
                TapRipples()
                    .frame(height: 200)
                    .scaleEffect(tapBump ? 1.14 : 1)
                    .animation(.spring(response: 0.28, dampingFraction: 0.45), value: tapBump)
                    .opacity(appeared ? 1 : 0)
                    .animation(.easeOut(duration: 0.6), value: appeared)

                VStack(spacing: 12) {
                    Text("MEET")
                        .font(.system(size: 13, weight: .semibold))
                        .tracking(5)
                        .foregroundStyle(.white.opacity(0.5))
                        .opacity(appeared ? 1 : 0)
                        .animation(.easeOut(duration: 0.5).delay(0.1), value: appeared)

                    // Letter-by-letter cascade
                    HStack(spacing: 1) {
                        ForEach(Array("Thump".enumerated()), id: \.offset) { index, letter in
                            Text(String(letter))
                                .font(.system(size: 64, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .opacity(appeared ? 1 : 0)
                                .offset(y: appeared ? 0 : 30)
                                .rotationEffect(.degrees(appeared ? 0 : 7))
                                .animation(
                                    .spring(response: 0.55, dampingFraction: 0.68)
                                        .delay(0.15 + Double(index) * 0.07),
                                    value: appeared
                                )
                        }
                    }

                    Text("Control your Mac by tapping it.\nNext to the trackpad, on the palm rest — anywhere.")
                        .font(.system(size: 17))
                        .foregroundStyle(.white.opacity(0.65))
                        .multilineTextAlignment(.center)
                        .opacity(appeared ? 1 : 0)
                        .animation(.easeOut(duration: 0.6).delay(0.65), value: appeared)
                }

                VStack(spacing: 10) {
                    Button("Get Started") { onContinue() }
                        .buttonStyle(GlowButtonStyle())
                        .keyboardShortcut(.defaultAction)
                    Text("psst — try tapping your Mac right now")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.4))
                }
                .padding(.top, 10)
                .opacity(appeared ? 1 : 0)
                .animation(.easeOut(duration: 0.6).delay(0.9), value: appeared)
            }
        }
        .onAppear {
            appeared = true
            engine.onboardingSpike = {
                Sounds.play("Pop", volume: 0.35)
                shocks = shocks.filter { Date().timeIntervalSince($0) < 1 } + [Date()]
                tapBump = true
                Task {
                    try? await Task.sleep(for: .milliseconds(140))
                    tapBump = false
                }
            }
        }
    }
}

/// Full-screen expanding rings fired from the hero icon on every chassis tap.
struct ShockwaveCanvas: View {
    let shocks: [Date]

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: shocks.isEmpty)) { timeline in
            Canvas { context, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2 - 130)
                for shock in shocks {
                    let t = timeline.date.timeIntervalSince(shock) / 0.9
                    guard t > 0, t < 1 else { continue }
                    let r = 70 + CGFloat(t) * 700
                    let ring = Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
                    context.stroke(
                        ring,
                        with: .color(.white.opacity(0.35 * (1 - t))),
                        lineWidth: 0.5 + 2.5 * (1 - t)
                    )
                }
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}

struct TapRipples: View {
    @State private var rippling = false

    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .stroke(Color.white.opacity(0.3), lineWidth: 1.5)
                    .frame(width: 100, height: 100)
                    .scaleEffect(rippling ? 2.4 : 1)
                    .opacity(rippling ? 0 : 0.8)
                    .animation(
                        .easeOut(duration: 2.2)
                            .repeatForever(autoreverses: false)
                            .delay(Double(index) * 0.72),
                        value: rippling
                    )
            }
            Image(systemName: "hand.tap.fill")
                .font(.system(size: 52))
                .foregroundStyle(.white)
                .shadow(color: .white.opacity(0.6), radius: 22)
        }
        .onAppear { rippling = true }
    }
}

// MARK: - Permission

struct PermissionStep: View {
    @ObservedObject var engine: TapEngine
    let onContinue: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: engine.sensorConnected ? "checkmark.seal.fill" : "waveform.badge.exclamationmark")
                .font(.system(size: 56))
                .foregroundStyle(engine.sensorConnected ? .green : .white)
                .shadow(color: .black.opacity(0.3), radius: 10)
                .contentTransition(.symbolEffect(.replace))

            VStack(spacing: 10) {
                Text(engine.sensorConnected ? "Sensor connected!" : "One quick permission")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text(statusText)
                    .font(.system(size: 15))
                    .foregroundStyle(.white.opacity(0.65))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
            }

            if engine.sensorConnected {
                Button("Continue") { onContinue() }
                    .buttonStyle(GlowButtonStyle())
                    .keyboardShortcut(.defaultAction)
            } else if engine.permissionGranted {
                Button("Relaunch Thump") { relaunch() }
                    .buttonStyle(GlowButtonStyle())
                    .keyboardShortcut(.defaultAction)
            } else {
                Button("Open System Settings") { openSettings() }
                    .buttonStyle(GlowButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
        }
        .task {
            // Poll so the UI flips the moment the user grants access.
            while !Task.isCancelled {
                engine.refreshPermission()
                try? await Task.sleep(for: .seconds(1))
            }
        }
        .onChange(of: engine.sensorConnected) { _, connected in
            guard connected else { return }
            OnboardingController.shared.comeBack()
            Sounds.play("Glass", volume: 0.3)
            Task {
                try? await Task.sleep(for: .milliseconds(900))
                onContinue()
            }
        }
    }

    private var statusText: String {
        if engine.sensorConnected {
            "Thump can feel your taps. Let's try it out."
        } else if engine.permissionGranted {
            "Permission granted — macOS needs Thump to relaunch once before the sensor turns on. You'll come right back here."
        } else {
            "Thump reads your MacBook's built-in motion sensor to feel taps, which macOS gates behind Input Monitoring. Flip the switch next to Thump, then come back."
        }
    }

    private func openSettings() {
        OnboardingController.shared.stepAside()
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!
        NSWorkspace.shared.open(url)
    }

    private func relaunch() {
        UserDefaults.standard.set("game", forKey: "onboardingResume")
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration)
        Task {
            try? await Task.sleep(for: .milliseconds(400))
            NSApp.terminate(nil)
        }
    }
}

// MARK: - Action setup

struct ActionSetupStep: View {
    @ObservedObject var engine: TapEngine
    let onContinue: () -> Void
    @State private var flashCount: Int?

    var body: some View {
        VStack(spacing: 24) {
            VStack(spacing: 10) {
                Text("Teach your taps")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text("Tap your Mac right now — the matching gesture lights up.\nThen pick what each one should do.")
                    .font(.system(size: 15))
                    .foregroundStyle(.white.opacity(0.65))
                    .multilineTextAlignment(.center)
            }

            VStack(spacing: 12) {
                actionCard(count: 1, title: "Single tap", symbol: "1.circle.fill")
                actionCard(count: 2, title: "Double tap", symbol: "2.circle.fill")
                actionCard(count: 3, title: "Triple tap", symbol: "3.circle.fill")
            }
            .frame(width: 460)

            Button("Continue") { onContinue() }
                .buttonStyle(GlowButtonStyle())
                .keyboardShortcut(.defaultAction)
        }
        .onAppear {
            suggestDefaults()
            engine.onboardingSpike = { Sounds.play("Pop", volume: 0.2) }
        }
        .onChange(of: engine.lastDetection) { _, detection in
            guard let detection else { return }
            Sounds.play("Ping", volume: 0.2)
            withAnimation(.spring(response: 0.3, dampingFraction: 0.55)) {
                flashCount = detection.count
            }
            Task {
                try? await Task.sleep(for: .milliseconds(600))
                withAnimation(.easeOut(duration: 0.4)) {
                    if flashCount == detection.count { flashCount = nil }
                }
            }
        }
    }

    private func actionCard(count: Int, title: String, symbol: String) -> some View {
        let binding = Binding(
            get: { engine.actions[count] ?? ActionConfig() },
            set: { engine.actions[count] = $0 }
        )
        let isFlashing = flashCount == count
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: symbol)
                    .font(.system(size: 18))
                    .foregroundStyle(.white.opacity(isFlashing ? 1 : 0.85))
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                Spacer()
                Picker("", selection: binding.type) {
                    ForEach(ActionType.allCases) { type in
                        Text(type.label).tag(type)
                    }
                }
                .labelsHidden()
                .frame(width: 180)
            }
            if binding.wrappedValue.type.needsParameter {
                TextField(binding.wrappedValue.type.parameterPlaceholder, text: binding.parameter)
                    .textFieldStyle(.roundedBorder)
            }
        }
        .padding(14)
        .background(.white.opacity(isFlashing ? 0.22 : 0.06), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(isFlashing ? 0.5 : 0.08), lineWidth: 1))
        .scaleEffect(isFlashing ? 1.04 : 1)
        .shadow(color: .white.opacity(isFlashing ? 0.25 : 0), radius: 14)
    }

    private func suggestDefaults() {
        guard engine.actions.values.allSatisfy({ $0.type == .none }) else { return }
        engine.actions[1] = ActionConfig(type: .playPause)
        engine.actions[2] = ActionConfig(type: .missionControl)
    }
}

// MARK: - Finale

struct FinaleStep: View {
    @ObservedObject var engine: TapEngine
    let onFinish: () -> Void

    @StateObject private var confetti = ConfettiModel()
    @State private var appeared = false

    var body: some View {
        ZStack {
            ConfettiCanvas(model: confetti)
            VStack(spacing: 24) {
                Image(systemName: "hands.clap.fill")
                    .font(.system(size: 60))
                    .foregroundStyle(.white)
                    .shadow(color: .white.opacity(0.6), radius: 22)

                VStack(spacing: 10) {
                    Text("You're all set")
                        .font(.system(size: 44, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("Thump is listening. Tap away.")
                        .font(.system(size: 16))
                        .foregroundStyle(.white.opacity(0.65))
                }

                VStack(spacing: 10) {
                    Button("Start Thumping") { onFinish() }
                        .buttonStyle(GlowButtonStyle())
                        .keyboardShortcut(.defaultAction)
                    Text("keep tapping for more confetti 🎉")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.4))
                }
                .padding(.top, 8)
            }
            .opacity(appeared ? 1 : 0)
            .scaleEffect(appeared ? 1 : 0.92)
        }
        .onAppear {
            Sounds.play("Hero", volume: 0.35)
            confetti.celebrate()
            withAnimation(.spring(response: 0.7, dampingFraction: 0.75).delay(0.1)) {
                appeared = true
            }
            engine.onboardingSpike = { [weak confetti] in
                Sounds.play("Pop", volume: 0.3)
                confetti?.burst()
            }
        }
    }
}

// MARK: - Confetti

/// Confetti particle system: corner cannons + center burst + lingering rain,
/// plus tap-triggered extra bursts. Pieces are born with absolute timestamps
/// and their motion is a pure analytic function of age (exponential drag into
/// a slow terminal flutter, sideways sway, fake-3D tumble), so drawing never
/// mutates state and re-renders never restart the animation.
final class ConfettiModel: ObservableObject {
    struct Piece {
        var origin: CGPoint      // unit coordinates
        var velocity: CGVector
        var spin: Double
        var color: Color
        var size: CGSize
        var birth: Date
        var lifetime: Double
        var flutterSpeed: Double
        var flutterPhase: Double
        var isRound: Bool
    }

    static let palette: [Color] = [
        Color(red: 0.55, green: 0.40, blue: 1.0),
        Color(red: 0.30, green: 0.55, blue: 1.0),
        Color(red: 0.90, green: 0.35, blue: 0.70),
        Color(red: 0.35, green: 0.85, blue: 0.65),
        Color(red: 1.00, green: 0.75, blue: 0.30),
        .white,
    ]

    var pieces: [Piece] = []

    func celebrate() {
        let now = Date()
        // Left and right corner cannons, aimed up and inward.
        for _ in 0..<55 {
            add(origin: CGPoint(x: -0.02, y: 1.05),
                velocity: CGVector(dx: .random(in: 500...1400), dy: .random(in: -2600 ... -1500)),
                birth: now.addingTimeInterval(.random(in: 0...0.20)), lifetime: 4.5)
            add(origin: CGPoint(x: 1.02, y: 1.05),
                velocity: CGVector(dx: .random(in: -1400 ... -500), dy: .random(in: -2600 ... -1500)),
                birth: now.addingTimeInterval(.random(in: 0...0.20)), lifetime: 4.5)
        }
        // Center burst behind the text.
        for _ in 0..<35 {
            let angle = Double.random(in: 0...(2 * .pi))
            let speed = Double.random(in: 300...1000)
            add(origin: CGPoint(x: .random(in: 0.42...0.58), y: .random(in: 0.30...0.42)),
                velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 500),
                birth: now.addingTimeInterval(.random(in: 0.05...0.25)), lifetime: 4.0)
        }
        // A lingering rain from the top.
        for _ in 0..<45 {
            add(origin: CGPoint(x: .random(in: 0...1), y: -0.05),
                velocity: CGVector(dx: .random(in: -80...80), dy: .random(in: 0...220)),
                birth: now.addingTimeInterval(.random(in: 0.6...3.0)), lifetime: 5.0)
        }
    }

    /// Tap-triggered burst from a random spot in the upper half of the screen.
    func burst() {
        let now = Date()
        let center = CGPoint(x: .random(in: 0.25...0.75), y: .random(in: 0.2...0.55))
        for _ in 0..<28 {
            let angle = Double.random(in: 0...(2 * .pi))
            let speed = Double.random(in: 250...950)
            add(origin: center,
                velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed - 350),
                birth: now, lifetime: 3.0)
        }
    }

    private func add(origin: CGPoint, velocity: CGVector, birth: Date, lifetime: Double) {
        pieces.append(Piece(
            origin: origin,
            velocity: velocity,
            spin: .random(in: -10...10),
            color: Self.palette.randomElement()!,
            size: CGSize(width: .random(in: 6...11), height: .random(in: 10...18)),
            birth: birth,
            lifetime: lifetime,
            flutterSpeed: .random(in: 5...11),
            flutterPhase: .random(in: 0...(2 * .pi)),
            isRound: Double.random(in: 0...1) < 0.25
        ))
        // Drop dead pieces so tap-spamming can't grow the array unbounded.
        let cutoff = Date()
        if pieces.count > 600 {
            pieces.removeAll { cutoff.timeIntervalSince($0.birth) > $0.lifetime }
        }
    }
}

struct ConfettiCanvas: View {
    let model: ConfettiModel

    private static let drag = 1.35        // air resistance coefficient
    private static let gravity = 880.0    // terminal fall speed = gravity/drag

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                for piece in model.pieces {
                    let t = timeline.date.timeIntervalSince(piece.birth)
                    guard t > 0, t < piece.lifetime else { continue }

                    let k = Self.drag
                    let decay = (1 - exp(-k * t)) / k
                    let sway = sin(piece.flutterSpeed * t + piece.flutterPhase) * 22 * min(t, 1)
                    let x = piece.origin.x * size.width + piece.velocity.dx * decay + sway
                    let y = piece.origin.y * size.height
                        + (piece.velocity.dy - Self.gravity / k) * decay
                        + (Self.gravity / k) * t
                    guard y > -30, y < size.height + 30, x > -30, x < size.width + 30 else { continue }

                    let fade = min(1, max(0, (piece.lifetime - t) / 0.9))

                    var ctx = context
                    ctx.opacity = fade
                    ctx.translateBy(x: x, y: y)
                    ctx.rotate(by: .radians(piece.spin * t))
                    // Oscillating height fakes a 3D tumble.
                    let flip = 0.25 + 0.75 * abs(cos(piece.flutterSpeed * 1.4 * t + piece.flutterPhase))
                    let rect = CGRect(
                        x: -piece.size.width / 2,
                        y: -piece.size.height * flip / 2,
                        width: piece.size.width,
                        height: piece.size.height * flip
                    )
                    if piece.isRound {
                        ctx.fill(Path(ellipseIn: rect), with: .color(piece.color))
                    } else {
                        ctx.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(piece.color))
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}
