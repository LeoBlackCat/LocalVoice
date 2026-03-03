//
//  CustomVoiceSelectionView.swift
//  tts
//
//  Created by Leo on 12/07/25.
//

import SwiftUI
import AVFoundation

@available(iOS 18.0, *)
struct CustomVoiceSelectionView: View {
    @ObservedObject var ttsSettings: TTSSettings
    @ObservedObject var voiceManager: VoiceManager
    
    @State private var isPreviewing = false
    @State private var previewingVoiceId: String?
    @State private var generationTask: Task<Void, Never>?

    private let engine = SharedTTSEngine.shared

    var body: some View {
        List {
            // Built-in voices
            if !voiceManager.voices.isEmpty {
                Section(header: Text("Built-in Voices")) {
                    ForEach(voiceManager.voices, id: \.id) { voice in
                        voiceRow(voice)
                    }
                }
            }

            // Custom voices
            if !voiceManager.customVoices.isEmpty {
                Section(header: Text("Custom Voices")) {
                    ForEach(voiceManager.customVoices, id: \.id) { voice in
                        voiceRow(voice)
                    }
                }
            }
        }
        .navigationTitle("Custom Voices")
        .onDisappear {
            stopPreview()
        }
    }

    @ViewBuilder
    private func voiceRow(_ voice: Voice) -> some View {
        HStack {
            VStack(alignment: .leading) {
                Text(voice.displayName)
                    .font(.body)
                // Maybe show some metadata if available, like duration or accent
            }

            Spacer()

            if ttsSettings.selectedVoiceId == voice.id {
                Image(systemName: "checkmark")
                    .foregroundColor(.blue)
            }

            Button {
                previewVoice(voice)
            } label: {
                if isPreviewing && previewingVoiceId == voice.id {
                    ProgressView()
                        .padding(.leading, 8)
                } else {
                    Image(systemName: "play.circle")
                        .font(.title2)
                        .foregroundColor(.blue)
                        .padding(.leading, 8)
                }
            }
            .buttonStyle(BorderlessButtonStyle())
        }
        .contentShape(Rectangle())
        .onTapGesture {
            ttsSettings.selectedVoiceId = voice.id
        }
    }

    private func previewVoice(_ voice: Voice) {
        // Stop any existing preview
        stopPreview()

        previewingVoiceId = voice.id
        isPreviewing = true

        generationTask = Task {
            defer {
                Task { @MainActor in
                    self.isPreviewing = false
                    self.previewingVoiceId = nil
                }
            }

            do {
                // Use SharedTTSEngine which now uses Apple TTS
                try await engine.testVoice(voice: voice, text: "The quick brown fox jumps over the lazy dog.")
            } catch {
                if !(error is CancellationError) {
                    print("Preview failed: \(error)")
                }
            }
        }
    }

    private func stopPreview() {
        generationTask?.cancel()
        generationTask = nil
        engine.stopPlayback()
        isPreviewing = false
        previewingVoiceId = nil
    }
}
