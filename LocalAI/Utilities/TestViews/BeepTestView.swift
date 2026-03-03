// BeepTestView.swift
// Test view for playing different beep sounds

import SwiftUI

struct BeepTestView: View {
    // Use shared instance to avoid re-initialization
    static let shared = BeepGenerator()
    @State private var playingBeep: BeepGenerator.BeepType?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // Header
                    VStack(spacing: 8) {
                        Image(systemName: "speaker.wave.3")
                            .font(.system(size: 60))
                            .foregroundColor(.blue)

                        Text("Sound Library Test")
                            .font(.title)
                            .fontWeight(.bold)

                        Text("6 beeps + 7 clicks from soundfx (CC0/CC-BY-3.0)")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 40)

                    // Beep buttons
                    VStack(spacing: 16) {
                        ForEach(BeepGenerator.BeepType.allCases) { beepType in
                            BeepButton(
                                beepType: beepType,
                                isPlaying: playingBeep == beepType
                            ) {
                                playBeep(beepType)
                            }
                        }
                    }
                    .padding()

                    // Info section
                    VStack(alignment: .leading, spacing: 12) {
                        Text("About These Sounds")
                            .font(.headline)

                        Text("Professional UI sounds from GitHub rse/soundfx library. All sounds are Creative Commons licensed (CC0 or CC-BY-3.0).")
                            .font(.caption)
                            .foregroundColor(.secondary)

                        Divider()

                        HStack(spacing: 16) {
                            VStack {
                                Text("6")
                                    .font(.title)
                                    .fontWeight(.bold)
                                    .foregroundColor(.blue)
                                Text("Beeps")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }

                            Divider()
                                .frame(height: 40)

                            VStack {
                                Text("7")
                                    .font(.title)
                                    .fontWeight(.bold)
                                    .foregroundColor(.green)
                                Text("Clicks")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }

                            Divider()
                                .frame(height: 40)

                            VStack {
                                Text("13")
                                    .font(.title)
                                    .fontWeight(.bold)
                                    .foregroundColor(.purple)
                                Text("Total")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .padding()
                    .background(Color(.systemGray6))
                    .cornerRadius(12)
                    .padding(.horizontal)

                    Spacer(minLength: 40)
                }
            }
            .navigationTitle("Beep Test")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func playBeep(_ type: BeepGenerator.BeepType) {
        playingBeep = type

        Self.shared.playBeep(type) {
            // Clear playing state when done
            if playingBeep == type {
                playingBeep = nil
            }
        }
    }
}

// MARK: - Beep Button

struct BeepButton: View {
    let beepType: BeepGenerator.BeepType
    let isPlaying: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Image(systemName: iconName)
                    .font(.title2)
                    .foregroundColor(iconColor)
                    .frame(width: 40)

                VStack(alignment: .leading, spacing: 4) {
                    Text(beepType.rawValue)
                        .font(.headline)
                        .foregroundColor(.primary)

                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                if isPlaying {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle())
                } else {
                    Image(systemName: "play.circle.fill")
                        .font(.title)
                        .foregroundColor(.blue)
                }
            }
            .padding()
            .background(Color(.systemGray6))
            .cornerRadius(12)
        }
        .disabled(isPlaying)
    }

    private var iconName: String {
        if beepType.isGenerated {
            return "waveform.path"
        } else if beepType.rawValue.contains("Beep") {
            return "waveform"
        } else {
            return "hand.tap.fill"
        }
    }

    private var iconColor: Color {
        if beepType.isGenerated {
            return .orange
        } else if beepType.rawValue.contains("Beep") {
            return .blue
        } else {
            return .green
        }
    }

    private var subtitle: String {
        if beepType.isGenerated {
            return "Generated (approved)"
        } else if beepType.rawValue.contains("Beep") {
            return "Beep from soundfx"
        } else {
            return "Click from soundfx"
        }
    }
}

// MARK: - Info Row

struct BeepInfoRow: View {
    let icon: String
    let title: String
    let description: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .foregroundColor(.blue)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.semibold)

                Text(description)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }
}

// MARK: - Preview

struct BeepTestView_Previews: PreviewProvider {
    static var previews: some View {
        BeepTestView()
    }
}
