//
//  STTTestView.swift
//  Speech Recognition Test View
//
//  Test UI for SpeechRecognitionManager with mic animation
//

import SwiftUI
import AVFoundation
import Combine

@available(iOS 26.0, *)
struct STTTestView: View {
    @ObservedObject private var sttManager = SpeechRecognitionManager.shared  // Use singleton
    @StateObject private var audioManager = AudioCaptureManager()
    @StateObject private var beepPlayer = BeepPlayer()

    @State private var isInitialized = false
    @State private var initializationError: String?
    @State private var selectedLocale: Locale = .current

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                // Status indicator
                StatusBadge(
                    isInitialized: isInitialized,
                    isListening: sttManager.isListening,
                    error: sttManager.errorMessage ?? initializationError
                )

                // Mic animation
                if sttManager.isListening {
                    AnimatedMicrophoneView()
                        .frame(width: 120, height: 120)
                }

                // Transcripts section
                TranscriptsView(
                    volatileText: sttManager.volatileTranscript,
                    finalText: sttManager.finalizedTranscript
                )

                Spacer()

                // Controls
                VStack(spacing: 16) {
                    // Start/Stop button
                    if isInitialized {
                        Button(action: toggleListening) {
                            HStack {
                                Image(systemName: sttManager.isListening ? "stop.circle.fill" : "mic.circle.fill")
                                    .font(.title2)
                                Text(sttManager.isListening ? "Stop Listening" : "Start Listening")
                                    .fontWeight(.semibold)
                            }
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(sttManager.isListening ? Color.red : Color.blue)
                            .foregroundColor(.white)
                            .cornerRadius(12)
                        }
                        .disabled(audioManager.isRecording && !sttManager.isListening)

                        // Clear button
                        if !sttManager.finalizedTranscript.isEmpty || !sttManager.volatileTranscript.isEmpty {
                            Button(action: {
                                sttManager.clearTranscripts()
                            }) {
                                HStack {
                                    Image(systemName: "trash")
                                    Text("Clear Transcripts")
                                }
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(Color.gray.opacity(0.2))
                                .foregroundColor(.primary)
                                .cornerRadius(12)
                            }
                        }
                    } else {
                        // Initialize button
                        Button(action: initializeSTT) {
                            HStack {
                                Image(systemName: "waveform")
                                Text("Initialize Speech Recognition")
                                    .fontWeight(.semibold)
                            }
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.green)
                            .foregroundColor(.white)
                            .cornerRadius(12)
                        }
                    }

                    // Locale picker (only when not listening)
                    if !sttManager.isListening {
                        LocalePicker(selectedLocale: $selectedLocale)
                    }
                }
                .padding()
            }
            .navigationTitle("STT Test")
            .navigationBarTitleDisplayMode(.inline)
        }
        .onAppear {
            // Check if the actual manager is initialized (not just our flag)
            // This handles cases where the view recreates but the flag persists
            if !isInitialized || !sttManager.isInitialized {
                print("📱 [STTTest] onAppear: initializing (viewInitialized=\(isInitialized), managerInitialized=\(sttManager.isInitialized))")
                initializeSTT()
            } else {
                print("📱 [STTTest] onAppear: already initialized, skipping")
            }
        }
        .onDisappear {
            Task {
                if sttManager.isListening {
                    await stopListening()
                }
                await sttManager.cleanup()
            }
        }
    }

    // MARK: - Actions

    private func initializeSTT() {
        print("🎬 [STTTest] Initializing STT...")
        Task {
            do {
                initializationError = nil
                try await sttManager.initialize(locale: selectedLocale)
                await MainActor.run {
                    isInitialized = true
                    print("✅ [STTTest] Initialization complete")
                }
            } catch {
                print("❌ [STTTest] Initialization failed: \(error.localizedDescription)")
                await MainActor.run {
                    initializationError = error.localizedDescription
                    isInitialized = false
                }
            }
        }
    }

    private func toggleListening() {
        if sttManager.isListening {
            Task {
                await stopListening()
            }
        } else {
            Task {
                await startListening()
            }
        }
    }

    private func startListening() async {
        print("🎙️ [STTTest] Starting listening...")

        do {
            // Play ready beep BEFORE starting (so it doesn't interfere with recognition)
            print("🔔 [STTTest] Playing ready beep...")
            await beepPlayer.playReadyBeep()
            print("✅ [STTTest] Ready beep finished")

            // Start STT with callbacks
            try await sttManager.startListening(
                onVolatile: { text in
                    print("⚡ [STTTest] Volatile: \(text)")
                },
                onFinal: { text in
                    print("✅ [STTTest] Final: \(text)")
                },
                onUserStoppedTalking: {
                    print("🔕 [STTTest] User stopped talking (2s silence)")
                    // Auto-stop listening
                    Task {
                        await self.handleAutoStop()
                    }
                }
            )

            // Start audio capture
            try await audioManager.startCapture { buffer in
                try? sttManager.processAudioBuffer(buffer)
            }

            print("✅ [STTTest] Listening started")
        } catch {
            print("❌ [STTTest] Failed to start listening: \(error.localizedDescription)")
            await MainActor.run {
                sttManager.errorMessage = error.localizedDescription
            }
        }
    }

    private func handleAutoStop() async {
        print("⏹️ [STTTest] Auto-stopping after silence...")

        // Stop audio capture
        await audioManager.stopCapture()

        // Stop STT
        await sttManager.stopListening()

        // Play ready beep AFTER stopping
        print("🔔 [STTTest] Playing ready beep after auto-stop...")
        await beepPlayer.playReadyBeep()

        print("✅ [STTTest] Auto-stop complete")
    }

    private func stopListening() async {
        print("🛑 [STTTest] Manual stop requested...")

        // Stop audio capture
        await audioManager.stopCapture()

        // Stop STT
        await sttManager.stopListening()

        // Play ready beep AFTER stopping
        print("🔔 [STTTest] Playing ready beep after manual stop...")
        await beepPlayer.playReadyBeep()

        print("✅ [STTTest] Listening stopped")
    }
}



// MARK: - Preview

@available(iOS 26.0, *)
struct STTTestView_Previews: PreviewProvider {
    static var previews: some View {
        STTTestView()
    }
}
