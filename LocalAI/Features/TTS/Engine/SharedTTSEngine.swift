// SharedTTSEngine.swift
// Singleton TTS engine shared across the entire app

import Foundation
import Combine
import AVFoundation

enum EngineState {
    case notInitialized
    case initializing
    case initialized
}

@MainActor
class SharedTTSEngine: ObservableObject {
    static let shared = SharedTTSEngine()

    // MARK: - Published State

    @Published var engineState: EngineState = .notInitialized
    @Published var initializationProgress: Double = 0.0  // 0.0 to 1.0
    @Published var initializationStatus: String = "Not initialized"
    @Published var initializationError: String?
    @Published var usingAppleFallback: Bool = false

    /// Shows the "Initializing voice..." modal sheet
    @Published var showingInitPopup: Bool = false

    // MARK: - TTS Components

    // Current playback tracking
    private var currentPlayer: StreamingAudioPlayer?
    private var currentPlaybackId: UUID?

    private init() {
        // Private initializer for singleton
    }

    // MARK: - Initialization

    /// Initialize TTS components (call once at app startup)
    func initialize() async {
        engineState = .initialized
        usingAppleFallback = true
        initializationProgress = 1.0
        initializationStatus = "Using Apple TTS"
        showingInitPopup = false 
    }

    // MARK: - Deferred Initialization

    /// Ensures TTS is initialized before proceeding. Shows popup if needed.
    /// Call this before any voice-related action.
    /// - Returns: true if initialized successfully, false if failed (will use Apple fallback)
    func ensureInitialized() async -> Bool {
        // Already initialized - return immediately
        if engineState == .initialized {
            return true
        }

        // Currently initializing - wait for it
        if engineState == .initializing {
            showingInitPopup = true
            while engineState == .initializing {
                try? await Task.sleep(nanoseconds: 100_000_000) // 100ms
            }
            showingInitPopup = false
            return engineState == .initialized
        }

        // Not initialized - show popup and start initialization
        showingInitPopup = true
        await initialize()
        // showingInitPopup is set to false in initialize()

        return engineState == .initialized
    }


    // MARK: - Voice Testing

    /// Stop current voice playback
    func stopPlayback() {
        currentPlaybackId = nil  // Invalidate current playback
        currentPlayer?.stop()
        currentPlayer = nil
        print("🛑 [TestVoice] Playback stopped")
    }

    /// Test a voice by generating and playing TTS using Apple TTS
    /// Returns the playback ID that can be used to check if this playback is still active
    /// - Parameters:
    ///   - voice: The voice to test (ignored - uses Apple voice from settings)
    ///   - text: The text to speak
    ///   - onGenerationComplete: Optional callback fired after generation completes but before playback starts
    @discardableResult
    func testVoice(voice: Voice, text: String, onGenerationComplete: (() -> Void)? = nil) async throws -> UUID {
        let playbackId = UUID()

        print("🎵 [TestVoice] Testing with Apple TTS (id: \(playbackId.uuidString.prefix(8)))...")

        // Stop any existing playback and claim the slot
        currentPlayer?.stop()
        currentPlayer = nil
        currentPlaybackId = playbackId

        // Helper to check if we're still the active playback
        func isActive() -> Bool {
            return currentPlaybackId == playbackId
        }

        // Get Apple voice from settings (or default)
        let appleVoice: AVSpeechSynthesisVoice?
        let voiceId = TTSSettings.shared.selectedAppleVoiceId
        if !voiceId.isEmpty {
            appleVoice = AVSpeechSynthesisVoice(identifier: voiceId)
        } else {
            appleVoice = nil  // Uses system default
        }

        // Generate audio with Apple TTS
        let renderer = AppleSpeechRenderer()
        let audioChunks = try await renderer.synthesize(text: text, voice: appleVoice)
        let audioSamples = audioChunks.flatMap { $0 }

        guard isActive() else { throw CancellationError() }

        // Fire callback before playback
        onGenerationComplete?()

        // Play audio
        let player = StreamingAudioPlayer()
        currentPlayer = player

        await player.ensureRunning()
        await player.enqueueSentence(audioSamples)
        print("✅ [TestVoice] Playing audio...")

        // Wait for playback to finish
        while player.isPlaying && isActive() {
            try await Task.sleep(nanoseconds: 100_000_000) // 100ms
        }

        // Clean up only if we're still the active playback
        if isActive() {
            currentPlayer = nil
            currentPlaybackId = nil
            print("✅ [TestVoice] Playback complete")
        } else {
            throw CancellationError()
        }

        return playbackId
    }
}

// MARK: - Error Types

enum TTSError: LocalizedError {
    case notInitialized

    var errorDescription: String? {
        switch self {
        case .notInitialized:
            return "TTS engine not initialized"
        }
    }
}
