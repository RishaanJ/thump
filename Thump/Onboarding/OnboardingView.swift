//
//  OnboardingView.swift
//  Thump
//
//  Root of the onboarding overlay: dimmed/blurred backdrop, glow orbs,
//  step switching with springy transitions, progress dots, and skip.
//

import SwiftUI

enum OnboardingStep: Hashable {
    case hero
    case permission
    case game
    case actions
    case finale
}

struct OnboardingView: View {
    @ObservedObject var engine: TapEngine
    let onFinish: () -> Void

    @State private var steps: [OnboardingStep]
    @State private var stepIndex: Int

    init(engine: TapEngine, onFinish: @escaping () -> Void) {
        self.engine = engine
        self.onFinish = onFinish

        var steps: [OnboardingStep] = [.hero]
        if !engine.sensorConnected { steps.append(.permission) }
        steps += [.game, .actions, .finale]
        _steps = State(initialValue: steps)

        // After the permission-relaunch dance, resume at the ball game.
        var index = 0
        if UserDefaults.standard.string(forKey: "onboardingResume") == "game" {
            UserDefaults.standard.removeObject(forKey: "onboardingResume")
            index = steps.firstIndex(of: .game) ?? 0
        }
        _stepIndex = State(initialValue: index)
    }

    var body: some View {
        ZStack {
            BlurBackdrop()
            Color.black.opacity(0.5)
            GlowBackdrop()
            SparkleField()

            stepContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            overlayChrome
        }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
    }

    private var currentStep: OnboardingStep { steps[stepIndex] }

    private var stepContent: some View {
        ZStack {
            Group {
                switch currentStep {
                case .hero:
                    HeroStep(engine: engine, onContinue: advance)
                case .permission:
                    PermissionStep(engine: engine, onContinue: advance)
                case .game:
                    BallGameStep(engine: engine, onComplete: advance)
                case .actions:
                    ActionSetupStep(engine: engine, onContinue: advance)
                case .finale:
                    FinaleStep(engine: engine, onFinish: complete)
                }
            }
            .id(currentStep)
            .transition(.asymmetric(
                insertion: .modifier(
                    active: StepTransitionModifier(progress: 1, direction: 1),
                    identity: StepTransitionModifier(progress: 0, direction: 1)
                ),
                removal: .modifier(
                    active: StepTransitionModifier(progress: 1, direction: -1),
                    identity: StepTransitionModifier(progress: 0, direction: -1)
                )
            ))
        }
        .animation(.spring(response: 0.55, dampingFraction: 0.85), value: stepIndex)
    }

    private var overlayChrome: some View {
        VStack {
            HStack {
                Spacer()
                if currentStep != .finale {
                    Button("Skip") { complete() }
                        .buttonStyle(GhostButtonStyle())
                        .keyboardShortcut(.cancelAction)
                        .padding(28)
                }
            }
            Spacer()
            progressDots
                .padding(.bottom, 32)
        }
    }

    private var progressDots: some View {
        HStack(spacing: 8) {
            ForEach(steps.indices, id: \.self) { index in
                Capsule()
                    .fill(index == stepIndex ? Color.white : Color.white.opacity(0.25))
                    .frame(width: index == stepIndex ? 24 : 7, height: 7)
                    .shadow(color: .white.opacity(index == stepIndex ? 0.7 : 0), radius: 6)
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: stepIndex)
    }

    private func advance() {
        guard stepIndex < steps.count - 1 else {
            complete()
            return
        }
        Sounds.play("Tink", volume: 0.15)
        withAnimation { stepIndex += 1 }
        OnboardingController.shared.comeBack()
    }

    private func complete() {
        UserDefaults.standard.set(true, forKey: "onboardingCompleted")
        UserDefaults.standard.removeObject(forKey: "onboardingResume")
        // Settle to the firmer daily sensitivity now that they're set up.
        engine.threshold = TapEngine.dailyThreshold
        onFinish()
    }
}

/// Steps sweep in from the right with a blur-and-scale settle, out to the left.
private struct StepTransitionModifier: ViewModifier {
    let progress: CGFloat   // 0 = in place, 1 = fully transitioned out
    let direction: CGFloat  // +1 entering from the right, -1 leaving left

    func body(content: Content) -> some View {
        content
            .opacity(Double(1 - progress))
            .blur(radius: progress * 14)
            .scaleEffect(1 - 0.06 * progress)
            .offset(x: direction * 120 * progress)
    }
}

// MARK: - Backdrop

/// Frosted blur of whatever is behind the overlay window.
private struct BlurBackdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

/// Slowly drifting monochrome glow, for depth without color noise.
struct GlowBackdrop: View {
    @State private var drift = false

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.white.opacity(0.07))
                .frame(width: 640, height: 640)
                .blur(radius: 140)
                .offset(x: drift ? -300 : -200, y: drift ? -220 : -130)
            Circle()
                .fill(Color(red: 0.55, green: 0.62, blue: 0.85).opacity(0.09))
                .frame(width: 560, height: 560)
                .blur(radius: 130)
                .offset(x: drift ? 320 : 220, y: drift ? 180 : 260)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 9).repeatForever(autoreverses: true)) {
                drift = true
            }
        }
    }
}

/// Ambient field of tiny drifting, twinkling stars behind every step.
struct SparkleField: View {
    private struct Spark {
        let x: Double          // unit coordinates
        let y0: Double
        let riseSpeed: Double  // points per second
        let radius: CGFloat
        let twinkleSpeed: Double
        let phase: Double
        let brightness: Double
    }

    @State private var sparks: [Spark] = []
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSince(start)
                for spark in sparks {
                    var y = (spark.y0 - spark.riseSpeed * t / size.height)
                        .truncatingRemainder(dividingBy: 1)
                    if y < 0 { y += 1 }
                    let opacity = max(0, spark.brightness * (0.45 + 0.55 * sin(spark.twinkleSpeed * t + spark.phase)))
                    guard opacity > 0.02 else { continue }
                    let r = spark.radius
                    let rect = CGRect(
                        x: spark.x * size.width - r,
                        y: y * size.height - r,
                        width: r * 2,
                        height: r * 2
                    )
                    context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(opacity)))
                }
            }
        }
        .allowsHitTesting(false)
        .onAppear {
            guard sparks.isEmpty else { return }
            start = Date()
            sparks = (0..<70).map { _ in
                Spark(
                    x: .random(in: 0...1),
                    y0: .random(in: 0...1),
                    riseSpeed: .random(in: 6...22),
                    radius: .random(in: 0.8...2.2),
                    twinkleSpeed: .random(in: 0.6...2.2),
                    phase: .random(in: 0...(2 * .pi)),
                    brightness: .random(in: 0.15...0.5)
                )
            }
        }
    }
}

// MARK: - Button styles

struct GlowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.black)
            .padding(.horizontal, 28)
            .padding(.vertical, 13)
            .background(.white, in: Capsule())
            .shadow(color: .white.opacity(configuration.isPressed ? 0.15 : 0.3), radius: configuration.isPressed ? 6 : 16)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct GhostButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.white.opacity(0.7))
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(.white.opacity(configuration.isPressed ? 0.12 : 0.07), in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.12), lineWidth: 1))
    }
}
