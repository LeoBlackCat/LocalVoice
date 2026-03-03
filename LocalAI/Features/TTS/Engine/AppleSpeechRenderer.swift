import Foundation
import AVFoundation
import Accelerate

/// Renders Apple TTS audio into PCM buffers using AVSpeechSynthesizer.write(_:).
class AppleSpeechRenderer: NSObject {
    private let synthesizer = AVSpeechSynthesizer()

    override init() {
        super.init()
    }

    func synthesize(text: String, voice: AVSpeechSynthesisVoice? = nil) async throws -> [[Float]] {
        let utterance = AVSpeechUtterance(string: text)
        if let voice = voice {
            utterance.voice = voice
        }
        var samples: [[Float]] = []
        var hasResumed = false
        var sourceSampleRate: Double?

        let rawSamples: [[Float]] = try await withCheckedThrowingContinuation { continuation in
            synthesizer.write(utterance) { buffer in
                guard !hasResumed else { return }

                guard let pcm = buffer as? AVAudioPCMBuffer else {
                    hasResumed = true
                    continuation.resume(returning: samples)
                    return
                }

                if pcm.frameLength == 0 {
                    hasResumed = true
                    continuation.resume(returning: samples)
                    return
                }

                if sourceSampleRate == nil {
                    sourceSampleRate = pcm.format.sampleRate
                    print("📊 Apple TTS sample rate: \(pcm.format.sampleRate) Hz")
                }

                if let channel = pcm.floatChannelData?[0] {
                    let count = Int(pcm.frameLength)
                    var copy = [Float](repeating: 0, count: count)
                    copy.withUnsafeMutableBufferPointer { ptr in
                        ptr.baseAddress?.assign(from: channel, count: count)
                    }
                    samples.append(copy)
                }
            }
        }

        // Resample to 24kHz if needed
        let targetSampleRate: Double = 24000.0
        guard let sourceRate = sourceSampleRate, sourceRate != targetSampleRate else {
            return rawSamples
        }

        print("🔄 Resampling from \(sourceRate) Hz to \(targetSampleRate) Hz")
        let allSamples = rawSamples.flatMap { $0 }
        let resampled = resample(samples: allSamples, fromRate: sourceRate, toRate: targetSampleRate)
        return [resampled]
    }

    private func resample(samples: [Float], fromRate: Double, toRate: Double) -> [Float] {
        let ratio = toRate / fromRate
        let outputLength = Int(Double(samples.count) * ratio)
        var output = [Float](repeating: 0, count: outputLength)

        for i in 0..<outputLength {
            let sourceIndex = Double(i) / ratio
            let index = Int(sourceIndex)
            let fraction = Float(sourceIndex - Double(index))

            if index + 1 < samples.count {
                output[i] = samples[index] * (1.0 - fraction) + samples[index + 1] * fraction
            } else if index < samples.count {
                output[i] = samples[index]
            }
        }

        return output
    }
}
