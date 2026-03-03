//
//  LegacySpeechRecognitionManager.swift
//  tts
//
//  Created by Leo on 12/9/25.
//

import Foundation
import Speech
import AVFoundation
import Combine
import Swift

/// Legacy implementation of speech recognition using SFSpeechRecognizer (iOS 10+)
/// Used as a fallback for devices that don't support the new SpeechTranscriber API.
@MainActor
final class LegacySpeechRecognitionManager: NSObject, ObservableObject, SpeechRecognitionProviding {
    
    // MARK: - Properties
    
    private var speechRecognizer: SFSpeechRecognizer?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    
    @Published private(set) var isListening: Bool = false
    private(set) var isInitialized: Bool = false
    private var locale: Locale = .current
    
    // Callbacks
    private var onVolatileCallback: ((String) -> Void)?
    private var onFinalCallback: ((String) -> Void)?
    private var onUserStoppedTalkingCallback: (() -> Void)?
    
    // Silence detection
    private var silenceTimer: Timer?
    private let silenceThreshold: TimeInterval = 2.0

    // Speech-ended detection (after partial results stop coming)
    private var speechEndedTimer: Timer?
    private let speechEndedThreshold: TimeInterval = 1.5  // 1.5s after last partial result = speech ended
    
    // MARK: - Initialization
    
    override init() {
        super.init()
    }
    
    func initialize(locale: Locale) async throws {
        Swift.print("🚀 [LegacySTT] Initializing with locale: \(locale.identifier)")

        self.locale = locale

        // Check current authorization status first
        let currentStatus = SFSpeechRecognizer.authorizationStatus()
        Swift.print("📊 [LegacySTT] Current auth status: \(currentStatus.rawValue) (\(authStatusDescription(currentStatus)))")

        // Request authorization
        let authorized = await requestAuthorization()
        Swift.print("📊 [LegacySTT] Authorization result: \(authorized)")

        guard authorized else {
            Swift.print("❌ [LegacySTT] Authorization denied")
            throw SpeechRecognitionUnavailableError.unsupportedPlatform
        }

        speechRecognizer = SFSpeechRecognizer(locale: locale)

        guard let recognizer = speechRecognizer else {
            Swift.print("❌ [LegacySTT] Failed to create SFSpeechRecognizer for locale \(locale.identifier)")
            throw SpeechRecognitionUnavailableError.unsupportedPlatform
        }

        Swift.print("📊 [LegacySTT] SFSpeechRecognizer created:")
        Swift.print("   - isAvailable: \(recognizer.isAvailable)")
        Swift.print("   - locale: \(recognizer.locale.identifier)")
        if #available(iOS 13, *) {
            Swift.print("   - supportsOnDeviceRecognition: \(recognizer.supportsOnDeviceRecognition)")
        }

        guard recognizer.isAvailable else {
            Swift.print("❌ [LegacySTT] SFSpeechRecognizer not available")
            throw SpeechRecognitionUnavailableError.unsupportedPlatform
        }

        recognizer.delegate = self

        isInitialized = true
        Swift.print("✅ [LegacySTT] Initialization complete")
    }

    private func authStatusDescription(_ status: SFSpeechRecognizerAuthorizationStatus) -> String {
        switch status {
        case .notDetermined: return "notDetermined"
        case .denied: return "denied"
        case .restricted: return "restricted"
        case .authorized: return "authorized"
        @unknown default: return "unknown"
        }
    }
    
    // MARK: - SpeechRecognitionProviding
    
    func startListening(
        onVolatile: @escaping (String) -> Void,
        onFinal: @escaping (String) -> Void,
        onUserStoppedTalking: @escaping () -> Void
    ) async throws {
        Swift.print("🎙️ [LegacySTT] startListening called")
        Swift.print("   - isInitialized: \(isInitialized)")
        Swift.print("   - speechRecognizer: \(speechRecognizer != nil)")
        Swift.print("   - recognitionTask: \(recognitionTask != nil)")

        guard isInitialized else {
            Swift.print("❌ [LegacySTT] Not initialized!")
            throw NSError(domain: "LegacySTT", code: 1, userInfo: [NSLocalizedDescriptionKey: "Not initialized"])
        }

        // Reset buffer count
        bufferCount = 0
        lastBufferLogTime = nil

        if recognitionTask != nil {
            Swift.print("♻️ [LegacySTT] Canceling existing recognition task")
            recognitionTask?.cancel()
            recognitionTask = nil
        }

        self.onVolatileCallback = onVolatile
        self.onFinalCallback = onFinal
        self.onUserStoppedTalkingCallback = onUserStoppedTalking

        recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
        guard let recognitionRequest = recognitionRequest else {
            Swift.print("❌ [LegacySTT] Failed to create SFSpeechAudioBufferRecognitionRequest")
            throw NSError(domain: "LegacySTT", code: 2, userInfo: [NSLocalizedDescriptionKey: "Unable to create request"])
        }

        recognitionRequest.shouldReportPartialResults = true
        Swift.print("✅ [LegacySTT] Request created with shouldReportPartialResults=true")

        // Check on-device recognition availability
        if #available(iOS 13, *) {
            let supportsOnDevice = speechRecognizer?.supportsOnDeviceRecognition ?? false
            Swift.print("📊 [LegacySTT] On-device recognition supported: \(supportsOnDevice)")

            // Use on-device if available for faster response, otherwise use server
            recognitionRequest.requiresOnDeviceRecognition = false
            Swift.print("📊 [LegacySTT] requiresOnDeviceRecognition: false (using server/hybrid)")
        }

        guard let recognizer = speechRecognizer else {
            Swift.print("❌ [LegacySTT] speechRecognizer is nil!")
            return
        }

        Swift.print("📊 [LegacySTT] Recognizer state:")
        Swift.print("   - isAvailable: \(recognizer.isAvailable)")
        Swift.print("   - locale: \(recognizer.locale.identifier)")
        
        recognitionTask = recognizer.recognitionTask(with: recognitionRequest) { [weak self] result, error in
            guard let self = self else {
                Swift.print("⚠️ [LegacySTT] Callback fired but self is nil")
                return
            }

            Swift.print("📥 [LegacySTT] Recognition callback - result: \(result != nil), error: \(error != nil)")

            if let result = result {
                let text = result.bestTranscription.formattedString
                let segments = result.bestTranscription.segments
                let confidence = segments.map { $0.confidence }.reduce(0, +) / Float(max(segments.count, 1))

                Swift.print("📝 [LegacySTT] Transcription:")
                Swift.print("   - Text: \"\(text)\"")
                Swift.print("   - isFinal: \(result.isFinal)")
                Swift.print("   - Segments: \(segments.count)")
                Swift.print("   - Avg confidence: \(String(format: "%.2f", confidence))")
                Swift.print("   - Segment details: \(segments.map { "[\($0.substring): \(String(format: "%.2f", $0.confidence))]" }.joined(separator: ", "))")

                if result.isFinal {
                    // Cancel speech-ended timer since we got finalization
                    self.speechEndedTimer?.invalidate()
                    self.speechEndedTimer = nil

                    if !text.isEmpty {
                        Swift.print("✅ [LegacySTT] FINAL result: \"\(text)\"")
                        self.onFinalCallback?(text)
                    } else {
                        Swift.print("⚠️ [LegacySTT] Final result was empty!")
                    }

                    Swift.print("🏁 [LegacySTT] Recognition task completed (isFinal=true)")
                    Swift.print("   - Calling onUserStoppedTalkingCallback to trigger LLM response...")

                    // Notify that user stopped talking so the voice conversation can proceed
                    self.onUserStoppedTalkingCallback?()
                } else {
                    Swift.print("⚡ [LegacySTT] Volatile: \"\(text)\"")
                    self.onVolatileCallback?(text)

                    // Cancel initial silence timer (we have speech)
                    self.silenceTimer?.invalidate()
                    self.silenceTimer = nil

                    // Start/restart speech-ended timer
                    // If no more partial results come for 1.5s, finalize the recognition
                    self.startSpeechEndedTimer()
                }
            } else {
                Swift.print("⚠️ [LegacySTT] No result in callback")
            }

            if let error = error {
                let nsError = error as NSError
                Swift.print("❌ [LegacySTT] Error details:")
                Swift.print("   - Domain: \(nsError.domain)")
                Swift.print("   - Code: \(nsError.code)")
                Swift.print("   - Description: \(nsError.localizedDescription)")
                Swift.print("   - UserInfo: \(nsError.userInfo)")

                // Decode common error codes
                let errorMeaning: String
                switch nsError.code {
                case 201: errorMeaning = "Recognition request was canceled"
                case 203: errorMeaning = "Retry (temporary failure)"
                case 204: errorMeaning = "Speech not detected before timeout"
                case 209: errorMeaning = "Recording failed"
                case 216: errorMeaning = "Speech recognition unavailable"
                case 300: errorMeaning = "Asset not installed"
                case 301: errorMeaning = "Request canceled (normal on stop)"
                case 1100: errorMeaning = "Request timeout"
                case 1101: errorMeaning = "Recognition failed"
                case 1107: errorMeaning = "Connection interrupted"
                case 1110: errorMeaning = "No speech detected"
                case 1700: errorMeaning = "Audio engine problem"
                default: errorMeaning = "Unknown error"
                }
                Swift.print("   - Meaning: \(errorMeaning)")

                // Only start silence timer for non-fatal errors
                if nsError.code != 301 && nsError.code != 201 {
                    self.startSilenceTimer()
                }
            }
        }
        
        Swift.print("🎙️ [LegacySTT] Started listening")
        isListening = true
        startSilenceTimer()
    }
    
    func stopListening() async {
        Swift.print("🛑 [LegacySTT] stopListening called")
        Swift.print("   - isListening: \(isListening)")
        Swift.print("   - recognitionRequest: \(recognitionRequest != nil)")
        Swift.print("   - recognitionTask: \(recognitionTask != nil)")
        Swift.print("   - bufferCount: \(bufferCount)")

        silenceTimer?.invalidate()
        silenceTimer = nil

        speechEndedTimer?.invalidate()
        speechEndedTimer = nil

        if let request = recognitionRequest {
            Swift.print("📤 [LegacySTT] Ending audio on request...")
            request.endAudio()
        }
        recognitionRequest = nil

        if let task = recognitionTask {
            Swift.print("🛑 [LegacySTT] Canceling recognition task (state: \(task.state.rawValue))...")
            task.cancel()
        }
        recognitionTask = nil
        isListening = false

        Swift.print("✅ [LegacySTT] Stopped")
    }
    
    private var bufferCount = 0
    private var lastBufferLogTime: Date?

    func processAudioBuffer(_ buffer: AVAudioPCMBuffer) throws {
        guard let request = recognitionRequest else {
            Swift.print("⚠️ [LegacySTT] processAudioBuffer called but recognitionRequest is nil")
            return
        }

        bufferCount += 1

        // Log every 50 buffers or every 2 seconds to avoid spam
        let now = Date()
        let shouldLog = bufferCount % 50 == 0 || lastBufferLogTime == nil || now.timeIntervalSince(lastBufferLogTime!) >= 2.0

        if shouldLog {
            let format = buffer.format
            Swift.print("🔊 [LegacySTT] Audio buffer #\(bufferCount):")
            Swift.print("   - Frames: \(buffer.frameLength)")
            Swift.print("   - Sample rate: \(format.sampleRate)")
            Swift.print("   - Channels: \(format.channelCount)")
            Swift.print("   - Format: \(format.commonFormat.rawValue)")

            // Check audio level
            if let channelData = buffer.floatChannelData?[0] {
                let frameLength = Int(buffer.frameLength)
                var sum: Float = 0
                var maxSample: Float = 0
                for i in 0..<frameLength {
                    let sample = abs(channelData[i])
                    sum += sample
                    maxSample = max(maxSample, sample)
                }
                let avgLevel = sum / Float(frameLength)
                Swift.print("   - Avg level: \(String(format: "%.4f", avgLevel))")
                Swift.print("   - Max level: \(String(format: "%.4f", maxSample))")

                if maxSample < 0.001 {
                    Swift.print("   ⚠️ Audio appears silent!")
                }
            }

            lastBufferLogTime = now
        }

        request.append(buffer)
    }
    
    func cleanup() async {
        await stopListening()
        speechRecognizer = nil
        isInitialized = false
    }
    
    // MARK: - Private Helpers
    
    private func startSilenceTimer() {
        silenceTimer?.invalidate()
        Swift.print("⏱️ [LegacySTT] Starting silence timer (\(silenceThreshold)s)")
        silenceTimer = Timer.scheduledTimer(withTimeInterval: silenceThreshold, repeats: false) { [weak self] _ in
            Task { @MainActor [weak self] in
                Swift.print("🔕 [LegacySTT] Silence timer fired after \(self?.silenceThreshold ?? 0)s")
                Swift.print("   - Calling onUserStoppedTalkingCallback...")
                self?.onUserStoppedTalkingCallback?()
            }
        }
    }

    /// Timer that fires when user stops speaking (no partial results for 1.5s)
    /// This triggers finalization of the recognition
    private func startSpeechEndedTimer() {
        speechEndedTimer?.invalidate()
        Swift.print("⏱️ [LegacySTT] Starting speech-ended timer (\(speechEndedThreshold)s)")
        speechEndedTimer = Timer.scheduledTimer(withTimeInterval: speechEndedThreshold, repeats: false) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                Swift.print("🎤 [LegacySTT] Speech-ended timer fired - no partial results for \(self.speechEndedThreshold)s")
                Swift.print("   - Calling endAudio() to trigger finalization...")

                // End audio to trigger finalization
                if let request = self.recognitionRequest {
                    request.endAudio()
                    Swift.print("✅ [LegacySTT] endAudio() called, waiting for final result...")
                } else {
                    Swift.print("⚠️ [LegacySTT] recognitionRequest is nil, cannot end audio")
                    // Fall back to calling onUserStoppedTalkingCallback directly
                    self.onUserStoppedTalkingCallback?()
                }
            }
        }
    }
    
    nonisolated private func requestAuthorization() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
    }
}

extension LegacySpeechRecognitionManager: SFSpeechRecognizerDelegate {
    func speechRecognizer(_ speechRecognizer: SFSpeechRecognizer, availabilityDidChange available: Bool) {
        Swift.print("📊 [LegacySTT] Availability changed: \(available)")
        if !available {
            Swift.print("⚠️ [LegacySTT] Speech recognizer became unavailable!")
            Swift.print("   - This may be due to network issues, locale changes, or system constraints")
        }
    }
}
