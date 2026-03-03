//
//  VoicePickerSection.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI
import AVFoundation


// MARK: - Voice Picker Section

struct VoicePickerSection: View {
    @ObservedObject var voiceManager: VoiceManager
    @ObservedObject var viewModel: TTSViewModel
    @ObservedObject var settings: TTSSettings
    @State private var appleVoices: [AVSpeechSynthesisVoice] = []
    @State private var selectedAppleVoice: AVSpeechSynthesisVoice?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Voice")
                .font(.headline)

            if settings.engine == .custom {
                // Custom voices (built-in + custom)
                let allVoices = voiceManager.voices + voiceManager.customVoices

                if allVoices.isEmpty {
                    Text("No voices loaded")
                        .foregroundColor(.secondary)
                        .padding()
                } else {
                    Picker("Select Voice", selection: $voiceManager.selectedVoice) {
                        // Built-in voices
                        if !voiceManager.voices.isEmpty {
                            Section(header: Text("Built-in Voices")) {
                                ForEach(voiceManager.voices) { voice in
                                    Text(voice.displayName).tag(voice as Voice?)
                                }
                            }
                        }

                        // Custom voices
                        if !voiceManager.customVoices.isEmpty {
                            Section(header: Text("Custom Voices")) {
                                ForEach(voiceManager.customVoices) { voice in
                                    Text(voice.displayName).tag(voice as Voice?)
                                }
                            }
                        }
                    }
                    .pickerStyle(.menu)

                    if let voice = voiceManager.selectedVoice {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Reference: \(voice.ref_text.prefix(60))...")
                                .font(.caption)
                                .foregroundColor(.secondary)

                            Text("\(voice.num_codes) codes")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            } else {
                // Apple voices
                if appleVoices.isEmpty {
                    Text("Loading Apple voices...")
                        .foregroundColor(.secondary)
                        .padding()
                        .onAppear {
                            appleVoices = viewModel.loadAvailableAppleVoices()
                            if let savedId = settings.selectedAppleVoiceId as String?,
                               let voice = appleVoices.first(where: { $0.identifier == savedId }) {
                                selectedAppleVoice = voice
                            } else {
                                selectedAppleVoice = appleVoices.first
                            }
                        }
                } else {
                    Picker("Select Voice", selection: $selectedAppleVoice) {
                        ForEach(appleVoices, id: \.identifier) { voice in
                            Text("\(voice.name) (\(voice.language))").tag(voice as AVSpeechSynthesisVoice?)
                        }
                    }
                    .pickerStyle(.menu)
                    .onChange(of: selectedAppleVoice) { newVoice in
                        if let voiceId = newVoice?.identifier {
                            settings.selectedAppleVoiceId = voiceId
                        }
                    }

                    if let voice = selectedAppleVoice {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Language: \(voice.language)")
                                .font(.caption)
                                .foregroundColor(.secondary)

                            Text("Quality: \(voice.quality.description)")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(10)
        .onChange(of: settings.engine) { _ in
            // Reload voices when engine changes
            if settings.engine == .apple {
                appleVoices = viewModel.loadAvailableAppleVoices()
                if let savedId = settings.selectedAppleVoiceId as String?,
                   let voice = appleVoices.first(where: { $0.identifier == savedId }) {
                    selectedAppleVoice = voice
                } else {
                    selectedAppleVoice = appleVoices.first
                }
            }
        }
    }
}

extension AVSpeechSynthesisVoiceQuality {
    var description: String {
        switch self {
        case .default: return "Default"
        case .enhanced: return "Enhanced"
        case .premium: return "Premium"
        @unknown default: return "Unknown"
        }
    }
}
