//
//  AppleVoiceSelectionView.swift
//  tts
//
//  Created by Leo on 12/07/25.
//

import SwiftUI
import AVFoundation

@available(iOS 18.0, *)
struct AppleVoiceSelectionView: View {
    @ObservedObject var ttsSettings: TTSSettings
    @State private var voices: [AVSpeechSynthesisVoice] = []
    @State private var synthesizer = AVSpeechSynthesizer()
    @State private var isPlaying = false
    @State private var playingVoiceId: String?

    var body: some View {
        List {
            ForEach(voices, id: \.identifier) { voice in
                HStack {
                    VStack(alignment: .leading) {
                        Text(voice.name)
                            .font(.body)
                        Text("\(voice.language) • \(voice.quality == .enhanced ? "Enhanced" : "Default")")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    
                    Spacer()
                    
                    if ttsSettings.selectedAppleVoiceId == voice.identifier {
                        Image(systemName: "checkmark")
                            .foregroundColor(.blue)
                    }
                    
                    Button {
                        previewVoice(voice)
                    } label: {
                        Image(systemName: playingVoiceId == voice.identifier && isPlaying ? "stop.circle.fill" : "play.circle")
                            .font(.title2)
                            .foregroundColor(.blue)
                    }
                    .buttonStyle(BorderlessButtonStyle())
                    .padding(.leading, 8)
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    ttsSettings.selectedAppleVoiceId = voice.identifier
                }
            }
        }
        .navigationTitle("Apple Voices")
        .onAppear {
            loadVoices()
        }
    }

    private func loadVoices() {
        // Filter for English voices or current locale to avoid huge list
        // Alternatively, show all but grouped. Let's show English + Current Locale for now.
        let all = AVSpeechSynthesisVoice.speechVoices()
        let currentCode = Locale.current.identifier
        
        voices = all.filter { voice in
            voice.language.starts(with: "en") || voice.language.starts(with: currentCode)
        }.sorted { $0.name < $1.name }
    }

    private func previewVoice(_ voice: AVSpeechSynthesisVoice) {
        if isPlaying && playingVoiceId == voice.identifier {
            synthesizer.stopSpeaking(at: .immediate)
            isPlaying = false
            playingVoiceId = nil
            return
        }
        
        synthesizer.stopSpeaking(at: .immediate)
        
        let utterance = AVSpeechUtterance(string: "Hello! This is a preview of the selected voice.")
        utterance.voice = voice
        
        synthesizer.speak(utterance)
        playingVoiceId = voice.identifier
        isPlaying = true
        
        // Reset state when done (this is a simple approximation, delegation would be better but overkill here)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            if self.playingVoiceId == voice.identifier {
                self.isPlaying = false
                self.playingVoiceId = nil
            }
        }
    }
}
