//
//  TTSViewModel.swift
//  tts
//
//  Created by Leo on 11/29/25.
//


import Combine
import AVFoundation

enum TTSStatus {
    case idle
    case initializing
    case ready
    case generating
    case streaming
    case error(String)
}

class TTSViewModel: ObservableObject {
    @Published var isGenerating: Bool = false
    @Published var isPlaying: Bool = false
    @Published var isStreaming: Bool = false
    @Published var streamingProgress: Double = 0.0
    @Published var generationTime: TimeInterval = 0
    @Published var audioLength: TimeInterval = 0
    @Published var streamingAudioDuration: TimeInterval = 0
    @Published var streamingWaitingDuration: TimeInterval = 0
    @Published var streamingTotalDuration: TimeInterval = 0
    @Published var latestRealtimeRatio: Double = 0
    @Published var averageRealtimeRatio: Double = TTSSettings.shared.realtimeRatioAverage
    @Published var generatedCodes: String = "" // For displaying speech codes

    private let ttsSettings = TTSSettings.shared
    var temperature: Float { ttsSettings.temperature }
    var topK: Int32 { ttsSettings.topK }
    var topP: Float { ttsSettings.topP }
    var useRandomSeed: Bool { ttsSettings.useRandomSeed }
    @Published var useStreamingMode: Bool = true
    @Published var selectedEngine: TTSSettings.Engine = TTSSettings.shared.engine {
        didSet { ttsSettings.engine = selectedEngine }
    }
    
    @Published var voiceManager = VoiceManager()
    
    private let sharedTTS = SharedTTSEngine.shared
    private var audioPlayer: AudioPlayer?
    let sentencePlayer = StreamingAudioPlayer()
    private let beepPlayer = BeepPlayer()
    private var fillerSamples: [[Float]] = []
    var streamingSentenceQueue: [StreamingSentenceAssembler.Sentence] = []
    var streamGenerationCompleted = false
    var isStreamingSentenceActive = false
    var isFillerPlaying = false
    var fillerScheduled = false
    var fillerPlayedForCurrentGap = false
    var waitingBeepScheduled = false
    var waitingBeepWorkItem: DispatchWorkItem?
    var isWaitingBeepPlaying = false
    let waitingBeepDelay: TimeInterval = 2.0
    var streamingStartTime: Date?
    var streamingAudioTime: TimeInterval = 0
    var streamingSilenceTime: TimeInterval = 0
    var streamingLastEventTime: Date?
    var streamingAudioActive = false
    lazy var appleRenderer = AppleSpeechRenderer()
    private var playbackUpdateTimer: Timer?
    private var customVoiceBatchStartTime: Date?
    private var streamingRatioRecorded = false
    private var currentRunEngine: TTSSettings.Engine?
    
    @Published var status: TTSStatus = .idle
    
    // Text input
//    @Published var inputText: String = "I'm carefully checking the logic around playing streaming sentences and scheduling filler sounds, making sure flags reset properly on context resets and that the final sentences play out correctly even when streaming finishes. This involves confirming that filler scheduling triggers at the right times and that no extra fillers get added once they've played, with adjustments to the playback flow and reset behavior as needed."
    @Published var inputText: String = "Hello, world!"
    @Published var currentPhonemes: String = ""
    
    @MainActor
    func initialize() async {
        status = .initializing
        voiceManager.loadVoices()
        selectedEngine = .apple
        status = .ready
    }
    
    func updatePhonemes() {
        // No-op: phonemizer was only used for custom TTS
    }
    
    func generateAndPlay() {
        currentRunEngine = .apple
        selectedEngine = .apple
        generateAndPlayApple()
    }

    func generateStreaming() {
        currentRunEngine = .apple
        selectedEngine = .apple
        generateStreamingApple()
    }

    func stopPlayback() {
        audioPlayer?.stop()
        sentencePlayer.stop()
        resetStreamingPlaybackState()
        customVoiceBatchStartTime = nil
        currentRunEngine = nil
        isPlaying = false
        isStreaming = false
        status = .ready
    }
    
    func exportDebugData() -> [URL] {
        return []
    }

    func resetStreamingPlaybackState() {
        streamingSentenceQueue.removeAll()
        streamGenerationCompleted = false
        isStreamingSentenceActive = false
        isFillerPlaying = false
        fillerScheduled = false
        fillerPlayedForCurrentGap = false
        waitingBeepScheduled = false
        waitingBeepWorkItem?.cancel()
        waitingBeepWorkItem = nil
        isWaitingBeepPlaying = false
        clearStreamingMetrics()
        streamingAudioDuration = 0
        streamingWaitingDuration = 0
        streamingTotalDuration = 0
        streamingRatioRecorded = false
    }

    @MainActor
    func enqueueStreamingSentence(_ sentence: StreamingSentenceAssembler.Sentence) {
        streamingSentenceQueue.append(sentence)
        fillerPlayedForCurrentGap = false
        playNextStreamingSentenceIfNeeded()
    }

    @MainActor
    private func playNextStreamingSentenceIfNeeded() {
        guard !isStreamingSentenceActive, !isFillerPlaying, !isWaitingBeepPlaying else { return }

        guard !streamingSentenceQueue.isEmpty else {
            isPlaying = false
            if streamGenerationCompleted {
                print("🏁 no more sentences pending")
            } else {
                print("⏳ waiting for next sentence from decoder…")
            }
            finalizeStreamingIfPossible()
            scheduleFillerIfNeeded()
            scheduleWaitingBeepIfNeeded()
            return
        }

        cancelWaitingBeepIfNeeded()
        let sentence = streamingSentenceQueue.removeFirst()
        isStreamingSentenceActive = true
        isPlaying = true
        recordStreamingAudioStart()
        let duration = Double(sentence.samples.count) / 24_000.0
        print("▶️ streaming sentence (chunks=\(sentence.chunkCount), \(String(format: "%.2f", duration))s)")
        sentencePlayer.enqueueSentence(sentence.samples) { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.recordStreamingAudioEnd()
                self.isStreamingSentenceActive = false
                self.playNextStreamingSentenceIfNeeded()
            }
        }
    }

    @MainActor
    private func scheduleFillerIfNeeded() {
        guard !streamGenerationCompleted,
              !isFillerPlaying,
              !fillerScheduled,
              !fillerPlayedForCurrentGap,
              !isWaitingBeepPlaying,
              streamingSentenceQueue.isEmpty,
              !fillerSamples.isEmpty else { return }

        print("⌚ scheduling filler if no sentence arrives in 0.8s")
        fillerScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.fillerScheduled = false
                if self.streamingSentenceQueue.isEmpty,
                   !self.streamGenerationCompleted,
                   !self.isFillerPlaying {
                    self.startFillerPlayback()
                } else {
                    print("⚡ sentence arrived before filler")
                }
            }
        }
    }

    @MainActor
    private func startFillerPlayback() {
        guard let filler = fillerSamples.randomElement() else { return }
        cancelWaitingBeepIfNeeded()
        fillerPlayedForCurrentGap = true
        isFillerPlaying = true
        isPlaying = true
        recordStreamingAudioStart()
        print("💭 playing filler while waiting for next sentence")
        sentencePlayer.enqueueSentence(filler) { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.recordStreamingAudioEnd()
                self.isFillerPlaying = false
                print("✅ filler finished")
                self.playNextStreamingSentenceIfNeeded()
            }
        }
    }

    @MainActor
    func scheduleWaitingBeepIfNeeded() {
        guard !streamGenerationCompleted,
              !isStreamingSentenceActive,
              !isFillerPlaying,
              !isWaitingBeepPlaying,
              !waitingBeepScheduled,
              streamingSentenceQueue.isEmpty else { return }

        waitingBeepScheduled = true
        let workItem = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.waitingBeepScheduled = false
                if self.streamingSentenceQueue.isEmpty,
                   !self.streamGenerationCompleted,
                   !self.isStreamingSentenceActive,
                   !self.isFillerPlaying,
                   !self.isWaitingBeepPlaying {
                    await self.playWaitingBeep()
                } else {
                }
            }
        }
        waitingBeepWorkItem?.cancel()
        waitingBeepWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + waitingBeepDelay, execute: workItem)
    }

    @MainActor
    private func cancelWaitingBeepIfNeeded() {
        waitingBeepWorkItem?.cancel()
        waitingBeepWorkItem = nil
        waitingBeepScheduled = false
    }

    @MainActor
    private func playWaitingBeep() async {
        isWaitingBeepPlaying = true
        isPlaying = true
        recordStreamingAudioStart()
        await beepPlayer.playProcessingBeep()
        recordStreamingAudioEnd()
        isWaitingBeepPlaying = false
        playNextStreamingSentenceIfNeeded()
    }

    @MainActor
    func finalizeStreamingIfPossible() {
        if streamGenerationCompleted,
           streamingSentenceQueue.isEmpty,
           !isStreamingSentenceActive,
           !isFillerPlaying,
           !isWaitingBeepPlaying {
            recordStreamingRealtimeRatioIfNeeded()
            logStreamingSummary()
            isStreaming = false
            isPlaying = false
            status = .ready
            stopPlaybackTracking()
        }
    }

    func beginStreamingMetrics() {
        streamingStartTime = Date()
        streamingAudioTime = 0
        streamingSilenceTime = 0
        streamingLastEventTime = streamingStartTime
        streamingAudioActive = false
        streamingAudioDuration = 0
        streamingWaitingDuration = 0
        streamingTotalDuration = 0
    }

    func clearStreamingMetrics() {
        streamingStartTime = nil
        streamingAudioTime = 0
        streamingSilenceTime = 0
        streamingLastEventTime = nil
        streamingAudioActive = false
    }

    private func recordStreamingAudioStart() {
        let now = Date()
        if let last = streamingLastEventTime, !streamingAudioActive {
            streamingSilenceTime += now.timeIntervalSince(last)
        }
        streamingAudioActive = true
        streamingLastEventTime = now
    }

    private func recordStreamingAudioEnd() {
        guard streamingAudioActive else { return }
        let now = Date()
        if let last = streamingLastEventTime {
            streamingAudioTime += now.timeIntervalSince(last)
        }
        streamingAudioActive = false
        streamingLastEventTime = now
    }

    private func logStreamingSummary() {
        guard let start = streamingStartTime else { return }
        if streamingAudioActive {
            recordStreamingAudioEnd()
        } else if let last = streamingLastEventTime {
            streamingSilenceTime += Date().timeIntervalSince(last)
        }
        let total = Date().timeIntervalSince(start)
        print(String(format: "📊 Streaming summary – audio: %.2fs, waiting: %.2fs, total: %.2fs",
                     streamingAudioTime,
                     streamingSilenceTime,
                     total))
        streamingAudioDuration = streamingAudioTime
        streamingWaitingDuration = streamingSilenceTime
        streamingTotalDuration = total
        clearStreamingMetrics()
    }

    private func preloadFillers() async {
        // No-op: fillers were used for custom TTS only
    }
    
    // MARK: - Realtime Benchmarking

    private func recordBatchRealtimeRatioIfNeeded() {
        // No-op: realtime ratio was only relevant for custom TTS
        customVoiceBatchStartTime = nil
        currentRunEngine = nil
    }

    private func recordStreamingRealtimeRatioIfNeeded() {
        // No-op: realtime ratio was only relevant for custom TTS
        streamingRatioRecorded = true
        currentRunEngine = nil
    }
    
    private func recordRealtimeRatio(_ ratio: Double) {
        guard ratio.isFinite, ratio > 0 else { return }
        latestRealtimeRatio = ratio
        ttsSettings.updateRealtimeRatioBenchmark(with: ratio)
        averageRealtimeRatio = ttsSettings.realtimeRatioAverage
    }

    // MARK: - Playback Helpers

    private func stopPlaybackTracking() {
        playbackUpdateTimer?.invalidate()
        playbackUpdateTimer = nil
    }

    func playSentences(_ sentences: [StreamingSentenceAssembler.Sentence]) {
        sentencePlayer.stop()
        resetStreamingPlaybackState()

        guard !sentences.isEmpty else {
            isPlaying = false
            status = .ready
            customVoiceBatchStartTime = nil
            currentRunEngine = nil
            return
        }

        isPlaying = true
        enqueueSentence(at: 0, sentences: sentences)
    }

    private func enqueueSentence(at index: Int, sentences: [StreamingSentenceAssembler.Sentence]) {
        guard index < sentences.count else {
            finishBatchPlaybackIfNeeded()
            return
        }

        let sentence = sentences[index]
        let duration = Double(sentence.samples.count) / 24_000.0
        print("▶️ playing sentence #\(index + 1)/\(sentences.count) (\(String(format: "%.2f", duration))s, chunks=\(sentence.chunkCount))")
        sentencePlayer.enqueueSentence(sentence.samples) { [weak self] in
            Task { @MainActor in
                guard let self else { return }

                if index + 1 < sentences.count {
                    let playNext = {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                            self.enqueueSentence(at: index + 1, sentences: sentences)
                        }
                    }

                    if let filler = self.fillerSamples.randomElement() {
                        print("💭 playing filler before sentence #\(index + 2)")
                        self.sentencePlayer.enqueueSentence(filler) {
                            playNext()
                        }
                    } else {
                        playNext()
                    }
                } else {
                    self.finishBatchPlaybackIfNeeded()
                }
            }
        }
    }

    private func finishBatchPlaybackIfNeeded() {
        recordBatchRealtimeRatioIfNeeded()
        stopPlaybackTracking()
        isPlaying = false
        status = .ready
        currentRunEngine = nil
        customVoiceBatchStartTime = nil
    }
}
