//
//  SpeechRecognitionManager.swift
//  Speech-to-Text Manager using SpeechTranscriber and SpeechAnalyzer
//
//  Modern iOS 18+ Speech Recognition API wrapper
//

import Foundation
import AVFoundation
import Speech
import Combine

/// Manages speech-to-text transcription using modern SpeechTranscriber API
@available(iOS 26.0, *)
@MainActor
final class SpeechRecognitionManager: ObservableObject {

    // MARK: - Singleton

    static let shared = SpeechRecognitionManager()

    // MARK: - Published State

    @Published var isListening: Bool = false
    @Published var volatileTranscript: String = ""
    @Published var finalizedTranscript: String = ""
    @Published var errorMessage: String?

    // Check if properly initialized
    var isInitialized: Bool {
        return analyzer != nil && transcriber != nil && recognitionTask != nil
    }

    // MARK: - Private Properties

    private var transcriber: SpeechTranscriber?
    private var analyzer: SpeechAnalyzer?
    private var recognitionTask: Task<Void, Never>?
    private var isAnalyzerRunning = false
    private var analyzerSessionCounter = 0

    // Audio streaming
    nonisolated(unsafe) private var inputBuilder: AsyncStream<AnalyzerInput>.Continuation?
    nonisolated(unsafe) private var analyzerFormat: AVAudioFormat?

    // Audio conversion
    private let bufferConverter = BufferConverter()

    // Callbacks
    private var onVolatileCallback: ((String) -> Void)?
    private var onFinalCallback: ((String) -> Void)?
    private var onUserStoppedTalkingCallback: (() -> Void)?

    // Silence detection
    private var silenceTimer: Timer?
    private let silenceThreshold: TimeInterval = 2.0  // 2 seconds of silence = user done talking

    // Locale
    private var locale: Locale = .current

    // MARK: - Initialization

    private init() {
        print("📝 [STT] SpeechRecognitionManager singleton initialized")
    }

    deinit {
        print("🧹 [STT] SpeechRecognitionManager deallocating")
        Task { [weak self] in
            await self?.cleanup()
        }
    }

    // MARK: - Public Methods

    /// Check if Speech Recognition is available on this device
    static func isAvailable() -> Bool {
        return SpeechTranscriber.isAvailable
    }

    /// Get supported locales
    static func getSupportedLocales() async -> [Locale] {
        return await SpeechTranscriber.supportedLocales
    }

    /// Initialize with a specific locale
    func initialize(locale: Locale = .current) async throws {
        print("🚀 [STT] Initializing with locale: \(locale.identifier)")

        self.locale = locale

        // Check authorization
        let authStatus = SFSpeechRecognizer.authorizationStatus()
        print("📊 [STT] Current auth status: \(authStatus.rawValue)")

        if authStatus == .notDetermined {
            print("⚠️ [STT] Authorization not determined, requesting...")
            let authorized = await requestAuthorization()
            guard authorized else {
                throw STTError.authorizationDenied
            }
            print("✅ [STT] Speech recognition authorized")
        } else if authStatus != .authorized {
            print("❌ [STT] Speech recognition not authorized: \(authStatus.rawValue)")
            throw STTError.authorizationDenied
        }

        // Check if SpeechTranscriber is available
        guard SpeechTranscriber.isAvailable else {
            print("❌ [STT] SpeechTranscriber not available on this device")
            throw STTError.notAvailable
        }

        // Get supported locales
        let supportedLocales = await SpeechTranscriber.supportedLocales
        print("✅ [STT] Supported locales: \(supportedLocales.map { $0.identifier }.joined(separator: ", "))")

        // Check if locale is supported
        guard let resolvedLocale = await SpeechTranscriber.supportedLocale(equivalentTo: locale) else {
            print("❌ [STT] Locale \(locale.identifier) not supported")
            throw STTError.localeNotSupported
        }

        self.locale = resolvedLocale
        print("✅ [STT] Using locale: \(resolvedLocale.identifier)")

        // Reserve locale assets
        try await AssetInventory.reserve(locale: resolvedLocale)
        print("✅ [STT] Locale assets reserved")

        // Create transcriber with progressive preset (best for real-time)
        transcriber = SpeechTranscriber(
            locale: resolvedLocale,
            preset: .progressiveTranscription
        )
        print("✅ [STT] SpeechTranscriber created")

        guard let transcriber = transcriber else {
            throw STTError.initializationFailed
        }

        // Create analyzer
        analyzer = SpeechAnalyzer(
            modules: [transcriber],
            options: .init(
                priority: .userInitiated,
                modelRetention: .processLifetime
            )
        )
        print("✅ [STT] SpeechAnalyzer created")

        // Get best audio format
        analyzerFormat = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber])

        if analyzerFormat == nil {
            print("⚠️ [STT] No best audio format available, using fallback")
            // Fallback format: 16kHz, mono, PCM float
            analyzerFormat = AVAudioFormat(
                commonFormat: .pcmFormatFloat32,
                sampleRate: 16000,
                channels: 1,
                interleaved: false
            )
        }

        print("✅ [STT] Audio format: \(String(describing: analyzerFormat))")

        // Prepare analyzer
        try await analyzer?.prepareToAnalyze(in: analyzerFormat, withProgressReadyHandler: nil)
        print("✅ [STT] Analyzer prepared")

        // Check if assets are installed
        let installedLocales = await SpeechTranscriber.installedLocales
        let isInstalled = installedLocales.contains(resolvedLocale)

        if !isInstalled {
            print("📥 [STT] Locale assets not installed, downloading...")
            if let installRequest = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
                try await installRequest.downloadAndInstall()
                print("✅ [STT] Assets downloaded and installed")
            }
        } else {
            print("✅ [STT] Locale assets already installed")
        }

        // Start the recognition task ONCE (it will keep listening to results stream)
        startRecognitionTask()

        // Verify recognition task was created
        guard recognitionTask != nil else {
            print("❌ [STT] Recognition task failed to start")
            throw STTError.initializationFailed
        }

        print("✅ [STT] Initialization complete")
    }

    /// Start the recognition task (called once during initialization)
    private func startRecognitionTask() {
        guard let transcriber = transcriber else {
            print("❌ [STT] Cannot start recognition task - transcriber is nil")
            return
        }

        print("🎧 [STT] Creating recognition task...")

        // Create task that listens to results stream forever
        recognitionTask = Task {
            do {
                print("🎧 [STT] Recognition task started, listening to results stream...")
                for try await result in transcriber.results {
//                    // String(reflecting:) - returns a detailed string representation
//                    print("result: \(String(reflecting: result))")
//                    
//                    // dump() - prints hierarchical structure directly to console
//                    // Uncomment the line below to see the difference:
//                    dump(result)
                    let text = String(result.text.characters)

                    if result.isFinal {
                        print("✅ [STT] Final result: \"\(text)\"")
                        await MainActor.run {
                            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                            let lastVolatile = self.volatileTranscript.trimmingCharacters(in: .whitespacesAndNewlines)

                            // Count alphanumeric characters to detect spurious results
                            let alphanumericCount = trimmed.filter { $0.isLetter || $0.isNumber }.count

                            var finalText: String

                            if alphanumericCount < 3 {
                                // ERROR: Spurious result (only punctuation like ".......")
                                print("⚠️ [STT] Spurious final result detected (only \(alphanumericCount) alphanumeric)")

                                if !self.volatileTranscript.isEmpty {
                                    // Use last volatile result
                                    finalText = self.volatileTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
                                    print("⚠️ [STT]   → Using volatile instead: \"\(finalText)\"")
                                } else {
                                    // No volatile available - send empty string as cancel marker
                                    finalText = ""
                                    print("⚠️ [STT]   → No volatile available, sending cancel marker")
                                }
                            } else {
                                // CORRECT or EXTRA PUNCTUATION case
                                // Remove leading non-alphanumeric characters (punctuation/symbols)
                                var cleaned = trimmed
                                while !cleaned.isEmpty {
                                    let first = cleaned.first!
                                    if first.isLetter || first.isNumber {
                                        break
                                    }
                                    cleaned.removeFirst()
                                }

                                // Capitalize first letter
                                if !cleaned.isEmpty {
                                    let firstChar = cleaned.removeFirst()
                                    cleaned = String(firstChar).uppercased() + cleaned
                                }

                                finalText = cleaned

                                if finalText != trimmed {
                                    print("🧹 [STT] Cleaned extra punctuation: \"\(trimmed)\" → \"\(finalText)\"")
                                    
                                    let cleanedAlnum = finalText.filter { $0.isLetter || $0.isNumber }.count
                                    let volatileAlnum = lastVolatile.filter { $0.isLetter || $0.isNumber }.count
                                    if !lastVolatile.isEmpty, volatileAlnum > cleanedAlnum {
                                        print("♻️ [STT] Using volatile result instead (volatile \(volatileAlnum) alnum > cleaned \(cleanedAlnum))")
                                        finalText = lastVolatile
                                    }
                                }
                            }

                            // Append to finalized transcript (if not empty)
                            if !finalText.isEmpty {
                                if !self.finalizedTranscript.isEmpty {
                                    self.finalizedTranscript += " "
                                }
                                self.finalizedTranscript += finalText
                            }

                            // Clear volatile
                            self.volatileTranscript = ""

                            // ALWAYS call callback (even with empty string for cancel marker)
                            self.onFinalCallback?(finalText)

                            // Start/restart silence timer (user might speak again)
                            self.startSilenceTimer()
                        }
                    } else {
                        print("⚡ [STT] Volatile result: \"\(text)\"")
                        await MainActor.run {
                            self.volatileTranscript = text

                            // Callback
                            self.onVolatileCallback?(text)

                            // Cancel silence timer (user is still speaking)
                            self.silenceTimer?.invalidate()
                            self.silenceTimer = nil
                        }
                    }
                }
                print("✅ [STT] Transcription results stream completed")
            } catch {
                print("❌ [STT] Transcription error: \(error.localizedDescription)")
                await MainActor.run {
                    self.errorMessage = error.localizedDescription
                }
            }
        }
    }

    /// Start listening for speech
    func startListening(
        onVolatile: @escaping (String) -> Void,
        onFinal: @escaping (String) -> Void,
        onUserStoppedTalking: @escaping () -> Void
    ) async throws {
        print("🎙️ [STT] Starting listening...")
        print("🔍 [STT] Status check: analyzer=\(analyzer != nil), transcriber=\(transcriber != nil), recognitionTask=\(recognitionTask != nil), analyzerRunning=\(isAnalyzerRunning), inputActive=\(inputBuilder != nil)")

        guard let analyzer = analyzer else {
            print("❌ [STT] Analyzer is nil - not initialized")
            throw STTError.notInitialized
        }

        guard transcriber != nil else {
            print("❌ [STT] Transcriber is nil - not initialized")
            throw STTError.notInitialized
        }

        guard recognitionTask != nil else {
            print("❌ [STT] Recognition task is nil - not initialized properly")
            throw STTError.notInitialized
        }

        // Store callbacks
        self.onVolatileCallback = onVolatile
        self.onFinalCallback = onFinal
        self.onUserStoppedTalkingCallback = onUserStoppedTalking

        // Clear previous transcripts
        await MainActor.run {
            self.volatileTranscript = ""
            self.finalizedTranscript = ""
        }

        // Clear any existing silence timer
        silenceTimer?.invalidate()
        silenceTimer = nil

        // If analyzer is still running from a previous session, force-stop it
        if isAnalyzerRunning || inputBuilder != nil {
            print("♻️ [STT] Previous analysis still active (running=\(isAnalyzerRunning), inputActive=\(inputBuilder != nil)). Forcing stop before restarting.")
            await stopListening()
        }

        // Create input stream
        let (inputSequence, inputBuilder) = AsyncStream<AnalyzerInput>.makeStream()
        self.inputBuilder = inputBuilder

        // Start analyzer (recognition task is already listening to results)
        try await analyzer.start(inputSequence: inputSequence)
        isAnalyzerRunning = true
        analyzerSessionCounter += 1
        print("✅ [STT] Analyzer started for session #\(analyzerSessionCounter), now listening!")

        await MainActor.run {
            self.isListening = true
        }
    }

    /// Process an audio buffer (called from audio engine)
    nonisolated func processAudioBuffer(_ buffer: AVAudioPCMBuffer) throws {
        guard let builder = inputBuilder else {
            throw STTError.notListening
        }

        guard let format = analyzerFormat else {
            throw STTError.audioFormatNotSet
        }

        // Convert buffer to analyzer format if needed
        let convertedBuffer = try bufferConverter.convertBuffer(buffer, to: format)

        // Yield to analyzer
        builder.yield(AnalyzerInput(buffer: convertedBuffer))
    }

    /// Stop listening and finalize current transcription
    func stopListening() async {
        print("🛑 [STT] Stopping listening...")

        // Invalidate silence timer
        silenceTimer?.invalidate()
        silenceTimer = nil

        // Finish input stream (this stops new audio from being processed)
        inputBuilder?.finish()
        inputBuilder = nil

        // Finalize analyzer (keeps it alive for reuse)
        // The recognition task keeps running, listening to the results stream
        do {
            try await analyzer?.finalize(through: nil)
            print("✅ [STT] Analyzer finalized")
        } catch {
            print("❌ [STT] Finalize error: \(error.localizedDescription)")
        }
        isAnalyzerRunning = false

        // Wait a moment for final callbacks
        try? await Task.sleep(for: .milliseconds(200))

        // If there's still volatile text, preserve it
        if !volatileTranscript.isEmpty {
            print("📝 [STT] Preserving volatile text: \"\(volatileTranscript)\"")
            if !finalizedTranscript.isEmpty {
                finalizedTranscript += " "
            }
            finalizedTranscript += volatileTranscript
            onFinalCallback?(volatileTranscript)
            volatileTranscript = ""
        }

        // DON'T cancel recognition task - it keeps running to listen for results
        // recognitionTask stays alive and keeps listening to transcriber.results

        await MainActor.run {
            self.isListening = false
        }

        print("✅ [STT] Stopped listening")
    }

    /// Clear all transcripts
    func clearTranscripts() {
        print("🧹 [STT] Clearing transcripts")
        volatileTranscript = ""
        finalizedTranscript = ""
    }

    /// Cleanup all resources
    func cleanup() async {
        print("🧹 [STT] Cleaning up resources...")

        // Invalidate timer
        silenceTimer?.invalidate()
        silenceTimer = nil

        if isListening {
            await stopListening()
        }

        // Cancel recognition task (only during final cleanup)
        recognitionTask?.cancel()
        recognitionTask = nil

        // Finish input
        inputBuilder?.finish()
        inputBuilder = nil

        // Cancel analyzer
        await analyzer?.cancelAndFinishNow()

        // Release locale
        await AssetInventory.release(reservedLocale: locale)

        // Cleanup
        transcriber = nil
        analyzer = nil
        analyzerFormat = nil

        print("✅ [STT] Cleanup complete")
    }

    // MARK: - Private Helpers

    /// Start silence timer (user hasn't spoken for 2s → done talking)
    private func startSilenceTimer() {
        // Invalidate existing timer
        silenceTimer?.invalidate()

        print("⏱️ [STT] Starting silence timer (\(silenceThreshold)s)")

        // Start new timer
        silenceTimer = Timer.scheduledTimer(withTimeInterval: silenceThreshold, repeats: false) { [weak self] _ in
            guard let self = self else { return }

            Task { @MainActor in
                print("🔕 [STT] Silence timer fired → User stopped talking")
                self.silenceTimer = nil

                // Notify that user stopped talking
                self.onUserStoppedTalkingCallback?()
            }
        }
    }

    /// Request speech recognition authorization
    nonisolated private func requestAuthorization() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
    }
}

// MARK: - Error Types

@available(iOS 26.0, *)
extension SpeechRecognitionManager {
    enum STTError: LocalizedError {
        case notAvailable
        case authorizationDenied
        case localeNotSupported
        case notInitialized
        case notListening
        case audioFormatNotSet
        case initializationFailed

        var errorDescription: String? {
            switch self {
            case .notAvailable:
                return "Speech recognition is not available on this device. Requires iOS 18.0+."
            case .authorizationDenied:
                return "Speech recognition authorization denied. Please enable in Settings."
            case .localeNotSupported:
                return "Selected language/locale is not supported."
            case .notInitialized:
                return "Speech recognition manager not initialized. Call initialize() first."
            case .notListening:
                return "Not currently listening. Call startListening() first."
            case .audioFormatNotSet:
                return "Audio format not set."
            case .initializationFailed:
                return "Failed to initialize speech recognition."
            }
        }
    }
}

@available(iOS 26.0, *)
extension SpeechRecognitionManager: SpeechRecognitionProviding {}

// MARK: - Buffer Converter (Audio Format Conversion)

/// Helper class to convert audio buffers between formats
private final class BufferConverter: @unchecked Sendable {
    private var converter: AVAudioConverter?
    private let lock = NSLock()

    func convertBuffer(_ buffer: AVAudioPCMBuffer, to format: AVAudioFormat) throws -> AVAudioPCMBuffer {
        lock.lock()
        defer { lock.unlock() }

        // If formats match, return original buffer
        if buffer.format == format {
            return buffer
        }

        // Create converter if needed or format changed
        if converter == nil || converter?.inputFormat != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: format)
            converter?.primeMethod = .none // Avoid timestamp drift
        }

        guard let converter = converter else {
            throw NSError(
                domain: "BufferConverter",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Failed to create audio converter"]
            )
        }

        // Calculate output buffer size
        let sampleRateRatio = format.sampleRate / buffer.format.sampleRate
        let scaledFrameLength = Double(buffer.frameLength) * sampleRateRatio
        let outputFrameCapacity = AVAudioFrameCount(scaledFrameLength.rounded(.up))

        guard let outputBuffer = AVAudioPCMBuffer(
            pcmFormat: format,
            frameCapacity: outputFrameCapacity
        ) else {
            throw NSError(
                domain: "BufferConverter",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "Failed to create output buffer"]
            )
        }

        var error: NSError?
        var bufferProcessed = false

        let status = converter.convert(to: outputBuffer, error: &error) { _, outStatus in
            defer { bufferProcessed = true }
            outStatus.pointee = bufferProcessed ? .noDataNow : .haveData
            return bufferProcessed ? nil : buffer
        }

        if let error = error {
            throw error
        }

        guard status != .error else {
            throw NSError(
                domain: "BufferConverter",
                code: 3,
                userInfo: [NSLocalizedDescriptionKey: "Conversion failed"]
            )
        }

        return outputBuffer
    }
}
