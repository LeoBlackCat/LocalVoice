import Foundation
import AVFoundation

extension TTSViewModel {
    func appleVoice() -> AVSpeechSynthesisVoice? {
        let savedId = TTSSettings.shared.selectedAppleVoiceId
        if let voice = AVSpeechSynthesisVoice(identifier: savedId) {
            return voice
        }
        return AVSpeechSynthesisVoice(language: "en-US")
    }

    func loadAvailableAppleVoices() -> [AVSpeechSynthesisVoice] {
        return AVSpeechSynthesisVoice.speechVoices()
    }

    func generateAndPlayApple() {
        guard !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            print("text is empty, nothing to generate")
            return
        }

        status = .generating
        isGenerating = true

        Task {
            let phonemes = await Phonemizer.shared.phonemize(inputText)
            await MainActor.run {
                self.currentPhonemes = phonemes
            }
            do {
                let buffers = try await appleRenderer.synthesize(text: inputText, voice: appleVoice())
                let samples = buffers.flatMap { $0 }

                await MainActor.run {
                    self.audioLength = Double(samples.count) / 24000.0
                    self.isGenerating = false
                }
            } catch {
                await MainActor.run {
                    self.isGenerating = false
                    self.status = .error("Apple TTS failed: \(error.localizedDescription)")
                }
            }
        }
    }

    func generateStreamingApple() {
        guard !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            print("text is empty, nothing to generate")
            return
        }

        sentencePlayer.stop()
        resetStreamingPlaybackState()
        status = .streaming
        isGenerating = true
        isStreaming = true
        streamingProgress = 0.0
        beginStreamingMetrics()
        scheduleWaitingBeepIfNeeded()

        Task {
            let phonemes = await Phonemizer.shared.phonemize(inputText)
            await MainActor.run {
                self.currentPhonemes = phonemes
            }
            do {
                let buffers = try await appleRenderer.synthesize(text: inputText, voice: appleVoice())
                let samples = buffers.flatMap { $0 }
                let assembler = StreamingSentenceAssembler(minSentenceDurationMs: 500)
                let chunkSize = 2400
                var index = 0
                while index < samples.count {
                    let end = min(index + chunkSize, samples.count)
                    let chunk = Array(samples[index..<end])
                    if let sentence = assembler.appendChunk(chunk) {
                        await MainActor.run {
                            self.enqueueStreamingSentence(sentence)
                        }
                    }
                    index = end
                }
                if let finalSentence = assembler.flushRemaining() {
                    await MainActor.run {
                        self.enqueueStreamingSentence(finalSentence)
                    }
                }

                await MainActor.run {
                    self.streamingProgress = 1.0
                    self.isGenerating = false
                    self.streamGenerationCompleted = true
                    self.finalizeStreamingIfPossible()
                }
            } catch {
                await MainActor.run {
                    self.sentencePlayer.stop()
                    self.resetStreamingPlaybackState()
                    self.status = .error("Apple TTS failed: \(error.localizedDescription)")
                    self.isGenerating = false
                    self.isStreaming = false
                    self.isPlaying = false
                }
            }
        }
    }
}
