//
//  StreamingSentenceAssembler.swift
//  tts
//
//  Created by Leo on 11/30/25.
//

import Foundation

/// Accumulates decoded chunks and emits sentence-sized audio segments
/// by detecting acoustic pauses (low RMS windows) between them.
final class StreamingSentenceAssembler {
    struct Sentence {
        let samples: [Float]
        let chunkCount: Int
    }

    private let silenceThreshold: Float
    private let requiredSilentWindows: Int
    private let windowDurationMs: Int
    private let sampleRate: Int

    private let minSpeechSamples: Int

    private var pendingSamples: [Float] = []
    private var pendingChunks: Int = 0
    private var consecutiveSilentWindows = 0
    private var speechSamples = 0
    private var hasStartedSpeech = false

    init(sampleRate: Int = 24_000,
         windowDurationMs: Int = 50,
         silenceThreshold: Float = 0.015,
         requiredSilentWindows: Int = 3,
         minSentenceDurationMs: Int = 400) {
        self.sampleRate = sampleRate
        self.windowDurationMs = windowDurationMs
        self.silenceThreshold = silenceThreshold
        self.requiredSilentWindows = requiredSilentWindows
        self.minSpeechSamples = max(sampleRate * minSentenceDurationMs / 1000, 1)
    }

    /// Append a decoded chunk. Returns a sentence when enough silence detected.
    func appendChunk(_ samples: [Float]) -> Sentence? {
        guard !samples.isEmpty else { return nil }
        
        pendingSamples.append(contentsOf: samples)
        pendingChunks += 1
        
        if chunkContainsSpeech(samples) {
            hasStartedSpeech = true
            speechSamples += samples.count
        }
        
        consecutiveSilentWindows = updateSilentWindows(using: samples,
                                                       previousSilentWindows: consecutiveSilentWindows)
        
        if hasStartedSpeech,
           speechSamples >= minSpeechSamples,
           consecutiveSilentWindows >= requiredSilentWindows {
            print("sentence completed")
            speechSamples = 0
            return finalizeSentence()
        }
        
        return nil
    }

    /// Flush any remaining samples (call when generation ends)
    func flushRemaining() -> Sentence? {
        guard !pendingSamples.isEmpty else { return nil }
        speechSamples = 0
        return finalizeSentence()
    }

    private func finalizeSentence() -> Sentence {
        let sentence = Sentence(samples: pendingSamples, chunkCount: pendingChunks)
        pendingSamples = []
        pendingChunks = 0
        consecutiveSilentWindows = 0
        speechSamples = 0
        hasStartedSpeech = false
        return sentence
    }

    private func chunkContainsSpeech(_ samples: [Float]) -> Bool {
        let windowSize = max(sampleRate * windowDurationMs / 1000, 1)
        var index = 0
        while index < samples.count {
            let end = min(index + windowSize, samples.count)
            let segment = samples[index..<end]
            if rmsValue(for: segment) >= silenceThreshold {
                return true
            }
            index = end
        }
        return false
    }

    private func updateSilentWindows(using samples: [Float],
                                     previousSilentWindows: Int) -> Int {
        var silentWindows = previousSilentWindows
        let windowSize = max(sampleRate * windowDurationMs / 1000, 1)

        var index = max(samples.count - windowSize * requiredSilentWindows, 0)
        while index < samples.count {
            let end = min(index + windowSize, samples.count)
            let segment = samples[index..<end]
            let rms = rmsValue(for: segment)
            if rms < silenceThreshold {
                silentWindows += 1
            } else {
                silentWindows = 0
            }
            index = end
        }
        return silentWindows
    }

    private func rmsValue(for samples: ArraySlice<Float>) -> Float {
        guard !samples.isEmpty else { return 0 }
        let sumSquares = samples.reduce(0) { $0 + $1 * $1 }
        return sqrt(sumSquares / Float(samples.count))
    }
}
