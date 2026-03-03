//
//  TTSSettingsDetailView.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI
import AVFoundation


// MARK: - TTS Settings Detail View

@available(iOS 18.0, *)
struct TTSSettingsDetailView: View {
    @ObservedObject var ttsSettings: TTSSettings
    @ObservedObject var voiceManager: VoiceManager

    var body: some View {
        List {
            // Engine selection (Redesigned)
            Section {
                ForEach(TTSSettings.Engine.allCases) { engine in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(engine.displayName)
                                .font(.body)
                            if engine == .custom {
                                Text("High quality, custom voices")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            } else {
                                Text("System provided voices")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        Spacer()
                        if ttsSettings.engine == engine {
                            Image(systemName: "checkmark")
                                .foregroundColor(.blue)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation {
                            ttsSettings.engine = engine
                        }
                    }
                }
            } header: {
                Text("Engine")
            } footer: {
                Text("Choose between Custom voice (custom AI models) and Apple's System TTS.")
            }

            // Voice Selection (Conditional)
            Section {
                if ttsSettings.engine == .custom {
                    NavigationLink {
                        CustomVoiceSelectionView(ttsSettings: ttsSettings, voiceManager: voiceManager)
                    } label: {
                        HStack {
                            Text("Custom Voice")
                            Spacer()
                            let allVoices = voiceManager.voices + voiceManager.customVoices
                            Text(allVoices.first(where: { $0.id == ttsSettings.selectedVoiceId })?.displayName ?? "Select Voice")
                                .foregroundColor(.secondary)
                        }
                    }
                } else {
                    NavigationLink {
                        AppleVoiceSelectionView(ttsSettings: ttsSettings)
                    } label: {
                        HStack {
                            Text("System Voice")
                            Spacer()
                            // Display simplified name if possible, or ID
                            Text(prettyAppleVoiceName(ttsSettings.selectedAppleVoiceId))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }
                }
            } header: {
                Text("Voice Configuration")
            }

            Section {
                Toggle("Karaoke Mode", isOn: $ttsSettings.enableKaraoke)
            } header: {
                Text("Experience")
            }

            // Generation Parameters (Custom Engine Only)
            if ttsSettings.engine == .custom {
                Section {
                    VStack(spacing: 12) {
                        // Temperature
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("Temperature")
                                Spacer()
                                Text(String(format: "%.2f", ttsSettings.temperature))
                                    .foregroundColor(.secondary)
                                    .monospacedDigit()
                            }
                            Slider(value: Binding(
                                get: { Double(ttsSettings.temperature) },
                                set: { ttsSettings.temperature = Float($0) }
                            ), in: 0.0...2.0, step: 0.05)
                        }

                        Divider()

                        // Top-K
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("Top-K")
                                Spacer()
                                Text("\(ttsSettings.topK)")
                                    .foregroundColor(.secondary)
                                    .monospacedDigit()
                            }
                            Slider(value: Binding(
                                get: { Double(ttsSettings.topK) },
                                set: { ttsSettings.topK = Int32($0) }
                            ), in: 1...100, step: 1)
                        }

                        Divider()

                        // Top-P
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("Top-P (Nucleus)")
                                Spacer()
                                Text(String(format: "%.2f", ttsSettings.topP))
                                    .foregroundColor(.secondary)
                                    .monospacedDigit()
                            }
                            Slider(value: Binding(
                                get: { Double(ttsSettings.topP) },
                                set: { ttsSettings.topP = Float($0) }
                            ), in: 0.0...1.0, step: 0.01)
                        }

                        Divider()

                        // Random Seed
                        Toggle("Use Random Seed", isOn: $ttsSettings.useRandomSeed)
                    }
                } header: {
                    Text("Generation Parameters")
                } footer: {
                    Text("Temperature controls randomness. Top-K and Top-P control sampling.")
                }
            }

            // Reset to Defaults
            Section {
                Button("Reset to Defaults") {
                    ttsSettings.reset()
                }
                .foregroundColor(.orange)
            }

            // Info
            Section {
                HStack {
                    Text("Engine")
                    Spacer()
                    Text(ttsSettings.engine.displayName)
                        .foregroundColor(.secondary)
                }

                HStack {
                    Text("Current Voice")
                    Spacer()
                    if ttsSettings.engine == .custom {
                        let allVoices = voiceManager.voices + voiceManager.customVoices
                        Text(allVoices.first(where: { $0.id == ttsSettings.selectedVoiceId })?.displayName ?? "Unknown")
                            .foregroundColor(.secondary)
                    } else {
                        Text(prettyAppleVoiceName(ttsSettings.selectedAppleVoiceId))
                            .foregroundColor(.secondary)
                    }
                }
            } header: {
                Text("Summary")
            }

            // Realtime ratio metrics
            Section {
                HStack {
                    Text("Average Ratio")
                    Spacer()
                    Text(String(format: "%.2fx", ttsSettings.realtimeRatioAverage))
                        .foregroundColor(.secondary)
                }

                HStack {
                    Text("Sample Count")
                    Spacer()
                    Text("\(ttsSettings.realtimeRatioSampleCount)")
                        .foregroundColor(.secondary)
                }

                Button("Clear Ratio Benchmark") {
                    ttsSettings.realtimeRatioAverage = 1.0
                    ttsSettings.realtimeRatioSampleCount = 0
                }
                .foregroundColor(.red)
            } header: {
                Text("Realtime Ratio")
            }
        }
        .navigationTitle("TTS Settings")
        .navigationBarTitleDisplayMode(.inline)
    }
    
    private func prettyAppleVoiceName(_ id: String) -> String {
        // Try to find the voice object to get a nice name
        if let voice = AVFoundation.AVSpeechSynthesisVoice(identifier: id) {
            return voice.name
        }
        // Fallback to last component of ID for somewhat readable text
        return id.components(separatedBy: ".").last ?? id
    }
}
