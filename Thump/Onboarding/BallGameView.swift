//
//  BallGameView.swift
//  Thump
//
//  The keep-ups tutorial: a ball with real gravity that bounces every time
//  you tap next to the trackpad. Keep it airborne for 5 taps to pass.
//  The ball has the whole screen to fly around in.
//

import SwiftUI
import Combine

// MARK: - Game model

final class BallGame: ObservableObject {
    enum State: Equatable {
        case idle       // ball resting on the floor, waiting for a launch tap
        case playing
        case success
    }

    @Published var state: State = .idle
    @Published var bounces = 0
    @Published var dropped = false
    @Published var drops = 0        // total drop count; triggers the screen shake

    let goal = 5

    // Physics state. Mutated from tick() inside the Canvas renderer, so it is
    // deliberately not @Published — published mutations there are deferred.
    var size: CGSize = .zero
    var position: CGPoint = .zero
    var velocity: CGVector = .zero
    let radius: CGFloat = 26
    var trail: [CGPoint] = []
    var pulses: [(center: CGPoint, start: Date)] = []
    var labels: [(text: String, position: CGPoint, birth: Date)] = []
    private let encouragements = ["Go!", "Nice!", "Great!", "Amazing!"]
    var burstStart: Date?
    var burstCenter: CGPoint = .zero
    var lastTapDate = Date.distantPast
    var lastInteraction = Date()
    private var lastTick = Date()
    private var lastWallSound = Date.distantPast

    // Floaty, forgiving physics: low gravity, gentle terminal velocity.
    private let gravity: CGFloat = 1450
    private let terminalVelocity: CGFloat = 1350
    var floorY: CGFloat { size.height - 90 }

    func tap() {
        guard state != .success else { return }
        lastTapDate = Date()
        lastInteraction = lastTapDate
        dropped = false

        velocity.dy = -CGFloat.random(in: 980...1080)
        velocity.dx += CGFloat.random(in: -150...150)
        pulses.append((position, Date()))

        if state == .idle { state = .playing }
        bounces += 1
        Sounds.play("Pop", volume: 0.45)
        if bounces >= goal {
            state = .success
            burstStart = Date()
            burstCenter = position
            labels.append(("GOAL!", position, Date()))
            Sounds.play("Glass", volume: 0.45)
        } else {
            // Rising ping as the streak builds.
            Sounds.play("Ping", volume: 0.06 + 0.05 * Float(bounces))
            labels.append((encouragements[min(bounces, encouragements.count) - 1], position, Date()))
        }
    }

    /// Advances physics; called once per frame from the Canvas renderer.
    func tick(now: Date) {
        let dt = CGFloat(min(now.timeIntervalSince(lastTick), 1.0 / 30.0))
        lastTick = now
        guard size != .zero else { return }

        if position == .zero {
            position = CGPoint(x: size.width / 2, y: floorY - radius)
        }
        pulses.removeAll { now.timeIntervalSince($0.start) > 0.5 }
        labels.removeAll { now.timeIntervalSince($0.birth) > 0.9 }
        guard state != .idle else { return }

        velocity.dy = min(velocity.dy + gravity * dt, terminalVelocity)
        velocity.dx *= 1 - 0.4 * dt    // horizontal drag so it doesn't run away
        position.x += velocity.dx * dt
        position.y += velocity.dy * dt

        if position.x < radius {
            position.x = radius
            velocity.dx = abs(velocity.dx) * 0.85
            wallClink(now: now)
        }
        if position.x > size.width - radius {
            position.x = size.width - radius
            velocity.dx = -abs(velocity.dx) * 0.85
            wallClink(now: now)
        }
        if position.y < radius {
            position.y = radius
            velocity.dy = abs(velocity.dy) * 0.5
            wallClink(now: now)
        }

        if position.y >= floorY - radius {
            position.y = floorY - radius
            if state == .playing {
                // Dropped it — rest the ball and reset the streak.
                velocity = .zero
                trail.removeAll()
                Task { @MainActor in
                    self.state = .idle
                    self.bounces = 0
                    self.dropped = true
                    self.drops += 1
                    Sounds.play("Basso", volume: 0.4)
                }
            } else {
                // Success celebration: let it bounce around.
                velocity.dy = -abs(velocity.dy) * 0.65
                velocity.dx *= 0.95
                if abs(velocity.dy) > 150 { Sounds.play("Pop", volume: 0.12) }
            }
        }

        trail.append(position)
        if trail.count > 18 { trail.removeFirst(trail.count - 18) }
    }

    private func wallClink(now: Date) {
        guard now.timeIntervalSince(lastWallSound) > 0.15,
              abs(velocity.dx) + abs(velocity.dy) > 250 else { return }
        lastWallSound = now
        Sounds.play("Bottle", volume: 0.16)
    }
}

// MARK: - Step view

struct BallGameStep: View {
    @ObservedObject var engine: TapEngine
    let onComplete: () -> Void

    @StateObject private var game = BallGame()
    @State private var showSensitivityHelp = false

    var body: some View {
        ZStack {
            arena

            VStack(spacing: 14) {
                Text("Try it — keep the ball up")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text(hintText)
                    .font(.system(size: 15))
                    .foregroundStyle(.white.opacity(0.65))
                    .contentTransition(.opacity)
                    .animation(.easeInOut(duration: 0.25), value: hintText)
                counter
                Spacer()
            }
            .padding(.top, 76)
            .allowsHitTesting(false)

            if showSensitivityHelp {
                VStack {
                    Spacer()
                    sensitivityHelp
                        .padding(.bottom, 96)
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        // Shake the whole scene when the ball drops.
        .keyframeAnimator(initialValue: CGFloat(0), trigger: game.drops) { content, offset in
            content.offset(x: offset)
        } keyframes: { _ in
            KeyframeTrack(\.self) {
                CubicKeyframe(-16, duration: 0.06)
                CubicKeyframe(14, duration: 0.08)
                CubicKeyframe(-8, duration: 0.08)
                CubicKeyframe(4, duration: 0.07)
                CubicKeyframe(0, duration: 0.08)
            }
        }
        .onAppear {
            // Claimed on appear, never cleared on disappear: during the step
            // transition the previous step's onDisappear fires after this
            // onAppear and would wipe the handler (that bug made taps dead).
            engine.onboardingSpike = { [weak game] in game?.tap() }
        }
        .onChange(of: game.state) { _, state in
            guard state == .success else { return }
            Task {
                try? await Task.sleep(for: .milliseconds(1600))
                onComplete()
            }
        }
        .task {
            // Offer a sensitivity boost if taps aren't landing.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                if game.state != .success,
                   Date().timeIntervalSince(game.lastInteraction) > 5 {
                    withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
                        showSensitivityHelp = true
                    }
                    break
                }
            }
        }
    }

    private var hintText: String {
        switch game.state {
        case .idle:
            game.dropped
                ? "It dropped! Tap to launch it again."
                : "Tap the palm rest next to your trackpad to launch the ball."
        case .playing:
            "Keep tapping to keep it in the air!"
        case .success:
            "Nice hands! 🎉"
        }
    }

    private var counter: some View {
        HStack(spacing: 10) {
            ForEach(1...game.goal, id: \.self) { index in
                Circle()
                    .fill(index <= game.bounces ? Color.white : Color.white.opacity(0.18))
                    .frame(width: 13, height: 13)
                    .scaleEffect(index == game.bounces ? 1.35 : 1)
                    .shadow(color: .white.opacity(index <= game.bounces ? 0.6 : 0), radius: 6)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.6), value: game.bounces)
    }

    private var sensitivityHelp: some View {
        VStack(spacing: 6) {
            Text("Taps not registering? Make Thump more sensitive:")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.6))
            Slider(value: $engine.threshold, in: 0.02...0.2) {
                Text("Sensitivity")
            } minimumValueLabel: {
                Text("Very sensitive").font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
            } maximumValueLabel: {
                Text("Firm taps").font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
            }
            .frame(width: 340)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 18)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
    }

    private var arena: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                game.size = size
                game.tick(now: timeline.date)
                draw(in: context, size: size, now: timeline.date)
            }
        }
        .ignoresSafeArea()
    }

    private func draw(in context: GraphicsContext, size: CGSize, now: Date) {
        // Whole-screen brightness kick on every tap
        let flash = 1 - min(1, now.timeIntervalSince(game.lastTapDate) / 0.25)
        if flash > 0 {
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white.opacity(0.05 * flash)))
        }

        // Floor line
        var floor = Path()
        floor.move(to: CGPoint(x: 48, y: game.floorY))
        floor.addLine(to: CGPoint(x: size.width - 48, y: game.floorY))
        context.stroke(floor, with: .color(.white.opacity(0.14)), style: StrokeStyle(lineWidth: 2, lineCap: .round))

        // Tap pulses: expanding rings from where the ball got hit
        for pulse in game.pulses {
            let t = now.timeIntervalSince(pulse.start) / 0.5
            guard t >= 0, t <= 1 else { continue }
            let r = game.radius + CGFloat(t) * 70
            let ring = Path(ellipseIn: CGRect(x: pulse.center.x - r, y: pulse.center.y - r, width: r * 2, height: r * 2))
            context.stroke(ring, with: .color(.white.opacity(0.35 * (1 - t))), lineWidth: 2)
        }

        // Trail
        for (index, point) in game.trail.enumerated() {
            let fraction = Double(index) / Double(max(game.trail.count - 1, 1))
            let r = game.radius * (0.25 + 0.45 * fraction)
            let circle = Path(ellipseIn: CGRect(x: point.x - r, y: point.y - r, width: r * 2, height: r * 2))
            context.fill(circle, with: .color(.white.opacity(0.10 * fraction)))
        }

        // Floating combo text rising off the ball
        for label in game.labels {
            let t = now.timeIntervalSince(label.birth) / 0.9
            guard t >= 0, t <= 1 else { continue }
            var labelContext = context
            labelContext.opacity = 1 - t
            labelContext.draw(
                Text(label.text)
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .foregroundColor(.white),
                at: CGPoint(x: label.position.x, y: label.position.y - 50 - 45 * t)
            )
        }

        // Ball with squash & stretch right after a tap; glow builds with the streak
        let squash = max(0, 1 - now.timeIntervalSince(game.lastTapDate) / 0.15)
        var ballContext = context
        ballContext.addFilter(.shadow(
            color: .white.opacity(min(0.95, 0.5 + 0.1 * Double(game.bounces))),
            radius: 16 + CGFloat(game.bounces) * 5
        ))
        ballContext.translateBy(x: game.position.x, y: game.position.y)
        ballContext.scaleBy(x: 1 + 0.30 * squash, y: 1 - 0.30 * squash)
        let ballRect = CGRect(x: -game.radius, y: -game.radius, width: game.radius * 2, height: game.radius * 2)
        ballContext.fill(
            Path(ellipseIn: ballRect),
            with: .radialGradient(
                Gradient(colors: [
                    .white,
                    Color(white: 0.92),
                    Color(white: 0.70),
                ]),
                center: CGPoint(x: -game.radius * 0.3, y: -game.radius * 0.35),
                startRadius: 2,
                endRadius: game.radius * 2.0
            )
        )

        // Success burst
        if let burstStart = game.burstStart {
            let elapsed = now.timeIntervalSince(burstStart)
            for index in 0..<24 {
                let angle = Double(index) / 24 * 2 * .pi
                let t = elapsed / 0.9
                guard t <= 1 else { break }
                let distance = 30 + CGFloat(t) * 160
                let point = CGPoint(
                    x: game.burstCenter.x + cos(angle) * distance,
                    y: game.burstCenter.y + sin(angle) * distance
                )
                let r = 4 * (1 - CGFloat(t))
                let spark = Path(ellipseIn: CGRect(x: point.x - r, y: point.y - r, width: r * 2, height: r * 2))
                context.fill(spark, with: .color(.white.opacity(0.9 * (1 - t))))
            }
        }
    }
}
