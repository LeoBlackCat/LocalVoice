//
//  LoadingAnimations.swift
//  10 different loading animation options
//

import SwiftUI

// MARK: - 1. Pulsing Circles (Concentric)

struct PulsingCirclesAnimation: View {
    @State private var animate = false

    var body: some View {
        ZStack {
            ForEach(0..<3) { index in
                Circle()
                    .stroke(Color.blue.opacity(0.3), lineWidth: 3)
                    .frame(width: 60, height: 60)
                    .scaleEffect(animate ? 1.5 : 0.5)
                    .opacity(animate ? 0 : 1)
                    .animation(
                        Animation.easeInOut(duration: 1.5)
                            .repeatForever(autoreverses: false)
                            .delay(Double(index) * 0.3),
                        value: animate
                    )
            }

            Image(systemName: "waveform.circle.fill")
                .font(.system(size: 40))
                .foregroundColor(.blue)
        }
        .frame(width: 100, height: 100)
        .onAppear {
            animate = true
        }
    }
}

// MARK: - 2. Rotating Gradient Ring

struct RotatingGradientRing: View {
    @State private var rotation: Double = 0

    var body: some View {
        ZStack {
            Circle()
                .trim(from: 0, to: 0.7)
                .stroke(
                    AngularGradient(
                        gradient: Gradient(colors: [.blue, .cyan, .blue]),
                        center: .center,
                        startAngle: .degrees(0),
                        endAngle: .degrees(360)
                    ),
                    style: StrokeStyle(lineWidth: 8, lineCap: .round)
                )
                .frame(width: 70, height: 70)
                .rotationEffect(.degrees(rotation))
                .animation(
                    Animation.linear(duration: 1.5)
                        .repeatForever(autoreverses: false),
                    value: rotation
                )

            Image(systemName: "speaker.wave.3.fill")
                .font(.system(size: 30))
                .foregroundColor(.blue)
        }
        .onAppear {
            rotation = 360
        }
    }
}

// MARK: - 3. Bouncing Dots

struct BouncingDotsAnimation: View {
    @State private var animate = false

    var body: some View {
        HStack(spacing: 12) {
            ForEach(0..<3) { index in
                Circle()
                    .fill(Color.blue)
                    .frame(width: 15, height: 15)
                    .offset(y: animate ? -20 : 0)
                    .animation(
                        Animation.easeInOut(duration: 0.6)
                            .repeatForever(autoreverses: true)
                            .delay(Double(index) * 0.2),
                        value: animate
                    )
            }
        }
        .onAppear {
            animate = true
        }
    }
}

// MARK: - 4. Wave Animation (Sound Bars)

struct WaveAnimation: View {
    @State private var animate = false

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<5) { index in
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color.blue)
                    .frame(width: 8, height: animate ? 60 : 20)
                    .animation(
                        Animation.easeInOut(duration: 0.5)
                            .repeatForever(autoreverses: true)
                            .delay(Double(index) * 0.1),
                        value: animate
                    )
            }
        }
        .frame(height: 60)
        .onAppear {
            animate = true
        }
    }
}

// MARK: - 5. Breathing Icon (Scale + Opacity)

struct BreathingIconAnimation: View {
    @State private var animate = false

    var body: some View {
        Image(systemName: "waveform.circle.fill")
            .font(.system(size: 70))
            .foregroundColor(.blue)
            .scaleEffect(animate ? 1.2 : 0.8)
            .opacity(animate ? 1 : 0.5)
            .animation(
                Animation.easeInOut(duration: 1.5)
                    .repeatForever(autoreverses: true),
                value: animate
            )
            .onAppear {
                animate = true
            }
    }
}

// MARK: - 6. Particle Burst

struct ParticleBurstAnimation: View {
    @State private var animate = false

    var body: some View {
        ZStack {
            ForEach(0..<8) { index in
                Circle()
                    .fill(Color.blue.opacity(0.6))
                    .frame(width: 10, height: 10)
                    .offset(
                        x: animate ? cos(Double(index) * .pi / 4) * 40 : 0,
                        y: animate ? sin(Double(index) * .pi / 4) * 40 : 0
                    )
                    .opacity(animate ? 0 : 1)
                    .animation(
                        Animation.easeOut(duration: 1.2)
                            .repeatForever(autoreverses: false),
                        value: animate
                    )
            }

            Circle()
                .fill(Color.blue)
                .frame(width: 20, height: 20)
                .scaleEffect(animate ? 1.5 : 1.0)
                .animation(
                    Animation.easeInOut(duration: 1.2)
                        .repeatForever(autoreverses: false),
                    value: animate
                )
        }
        .onAppear {
            animate = true
        }
    }
}

// MARK: - 7. Spinning Arcs

struct SpinningArcsAnimation: View {
    @State private var rotation1: Double = 0
    @State private var rotation2: Double = 0

    var body: some View {
        ZStack {
            Circle()
                .trim(from: 0, to: 0.5)
                .stroke(Color.blue, lineWidth: 6)
                .frame(width: 60, height: 60)
                .rotationEffect(.degrees(rotation1))
                .animation(
                    Animation.linear(duration: 1)
                        .repeatForever(autoreverses: false),
                    value: rotation1
                )

            Circle()
                .trim(from: 0, to: 0.5)
                .stroke(Color.cyan, lineWidth: 6)
                .frame(width: 60, height: 60)
                .rotationEffect(.degrees(rotation2))
                .animation(
                    Animation.linear(duration: 1.5)
                        .repeatForever(autoreverses: false),
                    value: rotation2
                )
        }
        .onAppear {
            rotation1 = 360
            rotation2 = -360
        }
    }
}

// MARK: - 8. Morphing Shapes

struct MorphingShapesAnimation: View {
    @State private var morph = false

    var body: some View {
        ZStack {
            if morph {
                Circle()
                    .fill(Color.blue)
                    .frame(width: 60, height: 60)
                    .transition(.scale)
            } else {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.cyan)
                    .frame(width: 60, height: 60)
                    .transition(.scale)
            }
        }
        .animation(
            Animation.easeInOut(duration: 1)
                .repeatForever(autoreverses: true),
            value: morph
        )
        .onAppear {
            morph = true
        }
    }
}

// MARK: - 9. Sound Wave Bars (Waveform)

struct SoundWaveBarsAnimation: View {
    @State private var animate = false
    let barCount = 7

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<barCount, id: \.self) { index in
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.blue)
                    .frame(width: 6, height: barHeight(for: index))
                    .animation(
                        Animation.easeInOut(duration: 0.4)
                            .repeatForever(autoreverses: true)
                            .delay(Double(index) * 0.08),
                        value: animate
                    )
            }
        }
        .frame(height: 50)
        .onAppear {
            animate = true
        }
    }

    func barHeight(for index: Int) -> CGFloat {
        let middle = Double(barCount) / 2.0
        let distance = abs(Double(index) - middle)
        let baseHeight: CGFloat = 15
        let maxHeight: CGFloat = 50

        if animate {
            return baseHeight + (maxHeight - baseHeight) * CGFloat(1 - distance / middle)
        } else {
            return baseHeight
        }
    }
}

// MARK: - 10. Orbital Rings

struct OrbitalRingsAnimation: View {
    @State private var rotation = 0.0

    var body: some View {
        ZStack {
            // Outer ring
            Circle()
                .stroke(Color.blue.opacity(0.3), lineWidth: 2)
                .frame(width: 80, height: 80)

            // Middle ring with orbiting dot
            Circle()
                .stroke(Color.cyan.opacity(0.5), lineWidth: 2)
                .frame(width: 60, height: 60)

            Circle()
                .fill(Color.blue)
                .frame(width: 8, height: 8)
                .offset(x: 30)
                .rotationEffect(.degrees(rotation))

            // Inner ring with orbiting dot (opposite direction)
            Circle()
                .stroke(Color.blue.opacity(0.7), lineWidth: 2)
                .frame(width: 40, height: 40)

            Circle()
                .fill(Color.cyan)
                .frame(width: 6, height: 6)
                .offset(x: 20)
                .rotationEffect(.degrees(-rotation * 1.5))

            // Center dot
            Circle()
                .fill(Color.blue)
                .frame(width: 10, height: 10)
        }
        .onAppear {
            withAnimation(
                Animation.linear(duration: 3)
                    .repeatForever(autoreverses: false)
            ) {
                rotation = 360
            }
        }
    }
}

// MARK: - 11. Ultra Lightweight Spinner (For Heavy Loading)

/// Minimal CPU usage - perfect for when heavy initialization is running
struct LightweightSpinner: View {
    @State private var isRotating = false

    var body: some View {
        Circle()
            .trim(from: 0, to: 0.7)
            .stroke(Color.blue, style: StrokeStyle(lineWidth: 4, lineCap: .round))
            .frame(width: 50, height: 50)
            .rotationEffect(.degrees(isRotating ? 360 : 0))
            .onAppear {
                withAnimation(
                    .linear(duration: 1)
                    .repeatForever(autoreverses: false)
                ) {
                    isRotating = true
                }
            }
    }
}

// MARK: - 12. Simple Pulsing Dot (Ultra Minimal)

/// Even lighter than spinner - single shape
struct PulsingDot: View {
    @State private var isPulsing = false

    var body: some View {
        Circle()
            .fill(Color.blue)
            .frame(width: 20, height: 20)
            .scaleEffect(isPulsing ? 1.5 : 1.0)
            .opacity(isPulsing ? 0.5 : 1.0)
            .onAppear {
                withAnimation(
                    .easeInOut(duration: 0.8)
                    .repeatForever(autoreverses: true)
                ) {
                    isPulsing = true
                }
            }
    }
}

// MARK: - Preview Helper

@available(iOS 18.0, *)
struct LoadingAnimationPreviews: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 40) {
                Group {
                    VStack {
                        Text("1. Pulsing Circles").font(.caption)
                        PulsingCirclesAnimation()
                    }

                    VStack {
                        Text("2. Rotating Gradient Ring").font(.caption)
                        RotatingGradientRing()
                    }

                    VStack {
                        Text("3. Bouncing Dots").font(.caption)
                        BouncingDotsAnimation()
                    }

                    VStack {
                        Text("4. Wave Animation").font(.caption)
                        WaveAnimation()
                    }

                    VStack {
                        Text("5. Breathing Icon").font(.caption)
                        BreathingIconAnimation()
                    }
                }

                Group {
                    VStack {
                        Text("6. Particle Burst").font(.caption)
                        ParticleBurstAnimation()
                    }

                    VStack {
                        Text("7. Spinning Arcs").font(.caption)
                        SpinningArcsAnimation()
                    }

                    VStack {
                        Text("8. Morphing Shapes").font(.caption)
                        MorphingShapesAnimation()
                    }

                    VStack {
                        Text("9. Sound Wave Bars").font(.caption)
                        SoundWaveBarsAnimation()
                    }

                    VStack {
                        Text("10. Orbital Rings").font(.caption)
                        OrbitalRingsAnimation()
                    }
                }

                Group {
                    VStack {
                        Text("11. Lightweight Spinner (Best for heavy loading)").font(.caption)
                        LightweightSpinner()
                    }

                    VStack {
                        Text("12. Pulsing Dot (Minimal)").font(.caption)
                        PulsingDot()
                    }
                }
            }
            .padding()
        }
    }
}

#Preview {
    if #available(iOS 18.0, *) {
        LoadingAnimationPreviews()
    }
}
