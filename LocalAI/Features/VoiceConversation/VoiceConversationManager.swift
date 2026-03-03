//
//  VoiceConversationManager.swift
//  tts
//
//  Created by Leo on 12/7/25.
//  Simplified batch mode: split by punctuation, generate complete sentences
//

import Foundation
import AVFoundation
import Speech
import Combine

@MainActor
class VoiceConversationManager: ObservableObject {

    private let stt: SpeechRecognitionProviding
    private let llm: LLMProviding
    private let tts = SharedTTSEngine.shared
    private let settings = TTSSettings.shared

    // MARK: - Published State

    enum ConversationState {
        case idle
        case listening
        case thinking
        case speaking
    }

    @Published private(set) var isActive: Bool = false
    @Published private(set) var isPlaying: Bool = false
    @Published private(set) var state: ConversationState = .idle
    @Published private(set) var volatileTranscript: String = ""
    @Published private(set) var finalizedTranscript: String = ""
    @Published private(set) var assistantText: String = ""
    @Published private(set) var fullAssistantText: String = ""
    @Published var currentAssistantText: String = ""
    @Published private(set) var currentPlayingWord: String = ""
    @Published private(set) var currentPlayingWordIndex: Int = -1

    // MARK: - Dependencies & Tasks
    private var audioManager: AudioCaptureManager?
    private var currentGenerationTask: Task<Void, Never>?
    private var soundPlayer: AVAudioPlayer?

    // MARK: - Sentence Queue
    struct QueuedSentence {
        let samples: [Float]
        let text: String
        let phonemes: String
        let codes: [Int32]
    }

    private let sentencePlayer = StreamingAudioPlayer()
    private var sentenceQueue: [QueuedSentence] = []
    private var isSentencePlaying = false
    private var allSentencesGenerated = false

    // MARK: - Metrics

    struct Metrics {
        var startTime: Date?
        var audioTime: TimeInterval = 0
        var silenceTime: TimeInterval = 0
        var lastEventTime: Date?
        var audioActive = false
        var totalAudioSamples: Int = 0
        var generationEndTime: Date?
    }
    private var metrics = Metrics()
    private lazy var appleRenderer = AppleSpeechRenderer()
    private let ttsSettings = TTSSettings.shared
    private var latestRealtimeRatio: Double = 0
    private var averageRealtimeRatio: Double = TTSSettings.shared.realtimeRatioAverage
    private var playbackContinuation: CheckedContinuation<Void, Never>?
    private var isCancelledMidResponse = false

    // MARK: - Karaoke
    private var playbackUpdateTimer: Timer?
    private var currentSentenceStartSample: Int = 0
    private var currentSentenceTotalSamples: Int = 0
    private var currentSentenceText: String = ""
    private var hasStartedTimer = false
    private var playedWordsOffset: Int = 0

    // MARK: - Callbacks

    var onUserMessageFinalized: ((String) -> Void)?
    var onAssistantResponseComplete: ((String) -> Void)?
    var onError: ((String) -> Void)?

    // MARK: - Initialization
    init(llmProvider: LLMProviding? = nil) {
        if #available(iOS 26.0, *), SpeechRecognitionManager.isAvailable() {
            self.stt = SpeechRecognitionManager.shared
        } else {
            self.stt = LegacySpeechRecognitionManager()
        }

        if let llmProvider {
            self.llm = llmProvider
        } else if #available(iOS 26.0, *) {
            self.llm = FoundationLLMManager()
        } else {
            self.llm = StubLLMManager()
        }

        resetConversationState()
    }

    // MARK: - Public API

    public func startVoiceConversation() async {
        guard !isActive else {
            print("startVoiceConversation() called while active")
            return
        }

        // Ensure TTS is initialized (shows popup on first use)
        let ttsReady = await tts.ensureInitialized()
        if !ttsReady && !tts.usingAppleFallback {
            print("TTS initialization failed and no fallback available")
            onError?("Voice engine initialization failed")
            return
        }

        do {
            try await ensureSTTReady()
            ensureAudioManager()
        } catch {
            handleStartStopError(prefix: "failed to start voice conversation", error: error)
            return
        }

        playSound(name: "beep3")
        resetConversationState()
        isActive = true

        await beginListeningLoop()
    }

    public func stopVoiceConversation() async {
        print("stopping voice conversation")
        guard isActive else { return }

        playSound(name: "beep6")
        
        // Stop audio playback immediately
        sentencePlayer.stop()
        resetPlaybackState()

        await cancelCurrentOperation()
        await stopListeningIfNeeded()
        await teardownAudioManager()

        resetConversationState()
        isActive = false
        transition(to: .idle)
    }

    // MARK: - Helpers

    private func ensureSTTReady(locale: Locale = .current) async throws {
        guard !stt.isInitialized else { return }
        try await stt.initialize(locale: locale)
    }

    private func ensureAudioManager() {
        guard audioManager == nil else { return }
        audioManager = AudioCaptureManager()
    }

    private func teardownAudioManager() async {
        await audioManager?.stopCapture()
        audioManager = nil
    }

    private func stopListeningIfNeeded() async {
        await stt.stopListening()
    }

    private func cancelCurrentOperation() async {
        if state == .speaking {
            // Show full text when stopped
            currentAssistantText = fullAssistantText
            currentPlayingWord = ""
        }
        sentencePlayer.stop()
        sentenceQueue.removeAll()
        allSentencesGenerated = true
        isSentencePlaying = false
        isCancelledMidResponse = true

        currentGenerationTask?.cancel()
        await currentGenerationTask?.value
        currentGenerationTask = nil

        playbackContinuation?.resume()
        playbackContinuation = nil
    }

    private func resetTranscripts() {
        volatileTranscript = ""
        finalizedTranscript = ""
    }

    private func resetConversationState() {
        resetTranscripts()
        assistantText = ""
        fullAssistantText = ""
        currentAssistantText = ""
        currentPlayingWord = ""
    }

    private func transition(to newState: ConversationState) {
        guard state != newState else { return }
        state = newState
    }

    private func handleStartStopError(prefix: String, error: Error) {
        let message = "\(prefix): \(error.localizedDescription)"
        print("voiceconv-v3 error: \(message)")
        onError?(message)
    }

    // MARK: - Private Methods - State Machine

    private func beginListeningLoop() async {
        guard isActive else { return }

        print("starting listening...")
        state = .listening

        ensureAudioManager()

        do {
            // Start STT with callbacks
            try await stt.startListening(
                onVolatile: { [weak self] text in
                    Task { @MainActor in
                        self?.volatileTranscript = text
                    }
                },
                onFinal: { [weak self] text in
                    Task { @MainActor in
                        guard let self = self else { return }

                        // Append to finalized transcript
                        if !self.finalizedTranscript.isEmpty && !text.isEmpty {
                            self.finalizedTranscript += " "
                        }
                        self.finalizedTranscript += text
                        self.volatileTranscript = ""
                    }
                },
                onUserStoppedTalking: { [weak self] in
                    Task { @MainActor in
                        await self?.handleUserFinishedSpeaking()
                    }
                }
            )

            // Start audio capture
            try await audioManager?.startCapture { [weak self] buffer in
                try? self?.stt.processAudioBuffer(buffer)
            }
            print("listening started")
        } catch {
            print("failed to start listening: \(error)")
            onError?("failed to start listening: \(error.localizedDescription)")
            await stopVoiceConversation()
        }
    }

    private func handleUserFinishedSpeaking() async {
        guard isActive, state == .listening else { return }

        // Stop audio capture
        await audioManager?.stopCapture()
        audioManager = nil

        // Stop STT
        await stt.stopListening()

        // Get final transcript
        let userMessage = finalizedTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasMeaningfulContent = userMessage.unicodeScalars.contains { CharacterSet.alphanumerics.contains($0) }

        guard !userMessage.isEmpty, hasMeaningfulContent else {
            print("voiceconv-v3: Empty or non-meaningful transcript, resuming listening")
            resetTranscripts()
            await beginListeningLoop()
            return
        }

        print("user message: \"\(userMessage)\"")

        // Notify that user message is finalized
        onUserMessageFinalized?(userMessage)

        // Clear finalized transcript before next turn
        resetTranscripts()

        // Move to thinking state
        await handleUserMessage(userMessage)
    }

    private func handleUserMessage(_ message: String) async {
        guard isActive else { return }
        state = .thinking

        // Reset assistant text for new turn
        currentAssistantText = ""
        fullAssistantText = ""
        currentPlayingWord = ""
        currentPlayingWordIndex = -1
        playedWordsOffset = 0

        do {
            // Get LLM response
            let (response, originalSources) = try await llm.respond(to: message)
            
            // Split by paragraphs
            let allowed = CharacterSet.alphanumerics
            let paragraphs = response.components(separatedBy: "\n\n")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { paragraph in
                    guard !paragraph.isEmpty else { return false }
                    return paragraph.unicodeScalars.contains { allowed.contains($0) }
                }

            isCancelledMidResponse = false
            for (index, paragraph) in paragraphs.enumerated() {
                guard isActive, !isCancelledMidResponse else { break }

                let processedParagraph = paragraph
                let sanitized = sanitizeMarkdown(processedParagraph)
                
                // Attach sources only to the last paragraph
                let sourcesForThisParagraph = (index == paragraphs.count - 1) ? originalSources : nil
                
                // Reset karaoke counters for this new paragraph/message
                currentPlayingWordIndex = -1
                playedWordsOffset = 0
                currentPlayingWord = ""

                if index == 0 {
                    // First paragraph: Wait for audio generation to start before showing text
                    await generateAndPlayTTS(text: sanitized) { @MainActor [weak self] in
                        guard let self = self else { return }
                        do {
                            if let foundationLLM = self.llm as? FoundationLLMManager {
                                foundationLLM.appendAssistantMessage(paragraph, sources: sourcesForThisParagraph)
                            } else {
                                try self.llm.appendAssistantMessage(paragraph, sources: sourcesForThisParagraph)
                            }
                            self.fullAssistantText = sanitized
                            self.state = .speaking
                        } catch {
                            print("failed to append message: \(error)")
                        }
                    }
                } else {
                    // Subsequent paragraphs: Show text immediately
                    // TODO: I'm not sure it's a correct behavior
                    if let foundationLLM = llm as? FoundationLLMManager {
                        foundationLLM.appendAssistantMessage(paragraph, sources: sourcesForThisParagraph)
                    } else {
                        try llm.appendAssistantMessage(paragraph, sources: sourcesForThisParagraph)
                    }
                    fullAssistantText = sanitized
                    
                    await generateAndPlayTTS(text: sanitized)
                }
            }
            
            onAssistantResponseComplete?(response)
        } catch {
            print("llm error: \(error)")
            onError?("llm error: \(error.localizedDescription)")
        }
        // Clear voice bubble text
        currentAssistantText = ""
        fullAssistantText = ""
        currentPlayingWord = ""
        // Resume listening
        await beginListeningLoop()
    }

    private func generateAndPlayTTS(text: String, onFirstSentenceReady: (@MainActor () -> Void)? = nil) async {
        guard isActive else { return }

        // Cancel any ongoing generation
        currentGenerationTask?.cancel()
        await currentGenerationTask?.value
        currentGenerationTask = nil
        sentencePlayer.stop()
        await resetPlaybackState()

        // Create new task for this generation
        try? await withCheckedContinuation { continuation in
            self.playbackContinuation = continuation
            currentGenerationTask = Task {
                await generateAndPlayTTS_Batch(text: text, onFirstSentenceReady: onFirstSentenceReady)
            }
        }
    }

    private func generateAndPlayTTS_Batch(text: String, onFirstSentenceReady: (@MainActor () -> Void)? = nil) async {
        // Always use Apple TTS
        await generateBatchApple(text: text, onFirstSentenceReady: onFirstSentenceReady)
    }

    private func appleVoice() -> AVSpeechSynthesisVoice? {
        let savedId = TTSSettings.shared.selectedAppleVoiceId
        if let voice = AVSpeechSynthesisVoice(identifier: savedId) {
            return voice
        }
        return AVSpeechSynthesisVoice(language: "en-US")
    }

    private func generateBatchApple(text: String, onFirstSentenceReady: (@MainActor () -> Void)? = nil) async {
        guard isActive else { return }
        if onFirstSentenceReady == nil {
            state = .speaking
        }

        do {
            // Split into sentences
            let sentences = splitIntoSentences(text)
            print("split into \(sentences.count) sentences")

            for (index, sentence) in sentences.enumerated() {
                guard !Task.isCancelled, isActive else {
                    print("cancelled playing tts")
                    await MainActor.run {
                        self.sentencePlayer.stop()
                        self.resetPlaybackState()
                        self.isPlaying = false
                    }
                    return
                }

                print("generating sentence \(index + 1)/\(sentences.count)")

                // Generate audio for sentence
                let buffers = try await appleRenderer.synthesize(text: sentence, voice: appleVoice())
                let samples = buffers.flatMap { $0 }

                // Queue sentence
                let queuedSentence = QueuedSentence(
                    samples: samples,
                    text: sentence,
                    phonemes: "",
                    codes: []
                )

                await MainActor.run {
                    self.enqueueSentence(queuedSentence)
                    if index == 0 {
                        onFirstSentenceReady?()
                    }
                }
            }

            // Finished generating
            await MainActor.run {
                self.allSentencesGenerated = true
                self.finalizeIfPossible()
            }
        } catch {
            print("apple tts generation error: \(error)")
            onError?("apple tts generation failed: \(error.localizedDescription)")
            await MainActor.run {
                self.sentencePlayer.stop()
                self.resetPlaybackState()
                self.isPlaying = false
            }
            await beginListeningLoop()
        }
    }

    // MARK: - Sentence Splitting

    private func splitIntoSentences(_ text: String) -> [String] {
        // Regex to find sentence boundaries: period/exclamation/question mark followed by space or end of string
        // We include the punctuation in the split to keep it attached to the previous sentence if possible,
        // but Foundation's `components(separatedBy:)` consumes the separator.
        // So we'll use a manual iteration or a smart regex approach.
        
        // Simpler approach: Replace ". " with ".<STOP>" etc, then split by <STOP>
        let protectedText = text
            .replacingOccurrences(of: ". ", with: ".\u{FFFF}")
            .replacingOccurrences(of: "! ", with: "!\u{FFFF}")
            .replacingOccurrences(of: "? ", with: "?\u{FFFF}")
            .replacingOccurrences(of: ".\n", with: ".\u{FFFF}")
            .replacingOccurrences(of: "!\n", with: "!\u{FFFF}")
            .replacingOccurrences(of: "?\n", with: "?\u{FFFF}")

        var rawSentences = protectedText.components(separatedBy: "\u{FFFF}")
        
        // Merge short sentences (heuristic for "A. B. Jung" or "Dr. Smith")
        var mergedSentences: [String] = []
        var buffer = ""
        let minLength = 20
        
        for (index, component) in rawSentences.enumerated() {
            let trimmed = component.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            
            if buffer.isEmpty {
                buffer = trimmed
            } else {
                buffer += " " + trimmed
            }
            
            // If the buffer is long enough, or this is the last component, push it
            if buffer.count >= minLength || index == rawSentences.count - 1 {
                // Double check we actually have punctuation at the end, 
                // or if it's the very last chunk of text.
                mergedSentences.append(buffer)
                buffer = ""
            }
        }
        
        // If anything remains in buffer (shouldn't given the logic above, but safety)
        if !buffer.isEmpty {
            if mergedSentences.isEmpty {
                mergedSentences.append(buffer)
            } else {
                mergedSentences[mergedSentences.count - 1] += " " + buffer
            }
        }
        
        return mergedSentences
    }

    // MARK: - Sentence Queue & Playback

    @MainActor
    private func enqueueSentence(_ sentence: QueuedSentence) {
        print("enqueueing sentence: \(sentence.samples.count) samples, queue was \(sentenceQueue.count)")
        sentenceQueue.append(sentence)
        metrics.totalAudioSamples += sentence.samples.count
        playNextSentenceIfNeeded()
    }

    @MainActor
    private func playNextSentenceIfNeeded() {
        print("playNextSentenceIfNeeded called: isSentencePlaying=\(isSentencePlaying), queueCount=\(sentenceQueue.count)")

        guard !isSentencePlaying else {
            print("returning early: already playing")
            return
        }

        guard !sentenceQueue.isEmpty else {
            isPlaying = false
            if allSentencesGenerated {
                print("no more sentences pending")
            }
            finalizeIfPossible()
            return
        }

        let sentence = sentenceQueue.removeFirst()
        isSentencePlaying = true
        isPlaying = true
        currentSentenceText = sentence.text
        recordAudioStart()

        // Setup Karaoke / Tracking (heuristic only - Apple TTS)
        if settings.enableKaraoke {
            currentSentenceStartSample = sentencePlayer.totalSamplesPlayed
            currentSentenceTotalSamples = sentence.samples.count

            // Start timer once on first sentence
            if !hasStartedTimer {
                hasStartedTimer = true
                startPlaybackTimer()
            }
        }

        let duration = Double(sentence.samples.count) / 24_000.0
        print("playing sentence (\(String(format: "%.2f", duration))s)")

        sentencePlayer.enqueueSentence(sentence.samples) { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                
                // Add this sentence's word count to the offset for the next sentence
                let wordCount = sentence.text.components(separatedBy: " ").count
                self.playedWordsOffset += wordCount
                
                self.recordAudioEnd()
                self.isSentencePlaying = false
                self.playNextSentenceIfNeeded()
            }
        }
    }

    @MainActor
    private func finalizeIfPossible() {
        guard allSentencesGenerated,
              sentenceQueue.isEmpty,
              !isSentencePlaying else { return }

        // Stop karaoke timer when all sentences done
        if settings.enableKaraoke {
            stopPlaybackTimer()
        }

        recordRealtimeRatioIfNeeded()
        logSummary()
        isPlaying = false
        Task {
            await self.handleTTSFinished()
        }
    }

    private func handleTTSFinished() async {
        guard isActive else { return }

        playbackContinuation?.resume()
        playbackContinuation = nil

        fullAssistantText = ""

        try? await Task.sleep(for: .milliseconds(100))
    }

    private func beginMetrics() {
        metrics.startTime = Date()
        metrics.audioTime = 0
        metrics.silenceTime = 0
        metrics.lastEventTime = metrics.startTime
        metrics.audioActive = false
        metrics.totalAudioSamples = 0
        metrics.generationEndTime = nil
    }

    @MainActor
    private func resetPlaybackState() {
        print("resetting playback state")
        sentenceQueue.removeAll()
        allSentencesGenerated = false
        isSentencePlaying = false
        stopPlaybackTimer()
        hasStartedTimer = false
        currentSentenceStartSample = 0
        currentSentenceTotalSamples = 0
        currentSentenceText = ""
        playedWordsOffset = 0
        clearMetrics()
    }

    private func clearMetrics() {
        metrics.startTime = nil
        metrics.audioTime = 0
        metrics.silenceTime = 0
        metrics.lastEventTime = nil
        metrics.audioActive = false
        metrics.totalAudioSamples = 0
        metrics.generationEndTime = nil
    }

    private func recordAudioStart() {
        let now = Date()
        if let last = metrics.lastEventTime, !metrics.audioActive {
            metrics.silenceTime += now.timeIntervalSince(last)
        }
        metrics.audioActive = true
        metrics.lastEventTime = now
    }

    private func recordAudioEnd() {
        guard metrics.audioActive else { return }
        let now = Date()
        if let last = metrics.lastEventTime {
            metrics.audioTime += now.timeIntervalSince(last)
        }
        metrics.audioActive = false
        metrics.lastEventTime = now
    }

    private func recordRealtimeRatioIfNeeded() {
        guard let startTime = metrics.startTime,
              let endTime = metrics.generationEndTime,
              metrics.totalAudioSamples > 0 else { return }

        let generationTime = endTime.timeIntervalSince(startTime)
        guard generationTime > 0 else { return }

        let totalAudioLength = Double(metrics.totalAudioSamples) / 24_000.0
        let ratio = totalAudioLength / generationTime

        print("realtime ratio: \(String(format: "%.2f", ratio))x (audio: \(String(format: "%.1f", totalAudioLength))s, generation: \(String(format: "%.1f", generationTime))s)")
        recordRealtimeRatio(ratio)
    }

    private func recordRealtimeRatio(_ ratio: Double) {
        guard ratio.isFinite, ratio > 0 else { return }
        latestRealtimeRatio = ratio
        settings.updateRealtimeRatioBenchmark(with: ratio)
        averageRealtimeRatio = settings.realtimeRatioAverage
    }

    private func logSummary() {
        guard let start = metrics.startTime else { return }
        if metrics.audioActive {
            recordAudioEnd()
        } else if let last = metrics.lastEventTime {
            metrics.silenceTime += Date().timeIntervalSince(last)
        }
        let total = Date().timeIntervalSince(start)
        print(String(format: "summary – audio: %.2fs, waiting: %.2fs, total: %.2fs",
                     metrics.audioTime,
                     metrics.silenceTime,
                     total))
        clearMetrics()
    }

    private func sanitizeMarkdown(_ text: String) -> String {
        var sanitized = text

        // Remove fenced code blocks entirely
        sanitized = sanitized.replacingOccurrences(
            of: #"```[\s\S]*?```"#,
            with: "",
            options: [.regularExpression]
        )

        // Strip inline code markers
        sanitized = sanitized.replacingOccurrences(
            of: #"`([^`]+)`"#,
            with: "$1",
            options: [.regularExpression]
        )

        // Remove heading markers
        sanitized = sanitized.replacingOccurrences(
            of: #"(?m)^\s{0,3}#{1,6}\s+"#,
            with: "",
            options: [.regularExpression]
        )
        sanitized = sanitized.replacingOccurrences(
            of: #"(?m)\s+#{1,6}\s*$"#,
            with: "",
            options: [.regularExpression]
        )

        // Remove unordered list markers
        sanitized = sanitized.replacingOccurrences(
            of: #"(?m)^\s*[-*+]\s+"#,
            with: "",
            options: [.regularExpression]
        )

        // Remove ordered list markers
        sanitized = sanitized.replacingOccurrences(
            of: #"(?m)^\s*\d+[\.\)]\s+"#,
            with: "",
            options: [.regularExpression]
        )

        // Remove blockquote markers
        sanitized = sanitized.replacingOccurrences(
            of: #"(?m)^\s*>\s?"#,
            with: "",
            options: [.regularExpression]
        )

        // Remove emphasis markers
        let emphasisPatterns = [
            #"\*\*(.+?)\*\*"#,
            #"__(.+?)__"#,
            #"\*(.+?)\*"#,
            #"_(.+?)_"#
        ]
        for pattern in emphasisPatterns {
            sanitized = sanitized.replacingOccurrences(
                of: pattern,
                with: "$1",
                options: [.regularExpression]
            )
        }

        // Remove link targets, keep link text
        sanitized = sanitized.replacingOccurrences(
            of: #"\[([^\]]+)\]\([^)]+\)"#,
            with: "$1",
            options: [.regularExpression]
        )

        // Collapse extra whitespace on lines
        sanitized = sanitized.replacingOccurrences(
            of: #"(?m)^[ \t]+"#,
            with: "",
            options: [.regularExpression]
        )
        sanitized = sanitized.replacingOccurrences(
            of: #"[ \t]{2,}"#,
            with: " ",
            options: [.regularExpression]
        )

        // Remove non-standard symbols (keep basic punctuation and alphanumerics)
        let allowedCharacterSet = CharacterSet(
            charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 .,!?;:'\"()-\n"
        )
        sanitized = sanitized.unicodeScalars
            .filter { allowedCharacterSet.contains($0) }
            .map { Character($0) }
            .reduce(into: "") { $0.append($1) }

        return sanitized.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Playback Timer (Karaoke)

    private func startPlaybackTimer() {
        guard settings.enableKaraoke else { return }
        playbackUpdateTimer?.invalidate()

        playbackUpdateTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            guard let self = self else { return }

            Task { @MainActor in
                // Calculate position within current sentence from absolute sample index
                let absoluteSample = self.sentencePlayer.currentPlaybackSample
                let startSample = self.currentSentenceStartSample
                let totalSamples = self.currentSentenceTotalSamples
                guard totalSamples > 0 else { return }

                let currentSample = min(max(0, absoluteSample - startSample), totalSamples)

                // Heuristic tracking for Apple TTS (Character-based estimation)
                let progress = Double(currentSample) / Double(totalSamples)
                let text = self.currentSentenceText
                let words = text.components(separatedBy: " ")
                let totalChars = text.count

                // Find word at current progress
                var charCount = 0
                let targetCharIndex = Int(progress * Double(totalChars))

                for (index, word) in words.enumerated() {
                    let wordLen = word.count + 1 // +1 for space
                    if charCount + wordLen > targetCharIndex {
                        if word != self.currentPlayingWord {
                            self.currentPlayingWord = word
                            self.currentPlayingWordIndex = self.playedWordsOffset + index
                        }
                        break
                    }
                    charCount += wordLen
                }
            }
        }
    }

    private func stopPlaybackTimer() {
        playbackUpdateTimer?.invalidate()
        playbackUpdateTimer = nil
    }
    
    private func playSound(name: String) {
        guard let url = Bundle.main.url(forResource: name, withExtension: "mp3") else { return }
        try? soundPlayer = AVAudioPlayer(contentsOf: url)
        soundPlayer?.play()
    }
}
