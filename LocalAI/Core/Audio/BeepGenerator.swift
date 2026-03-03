// BeepGenerator.swift
// Play beep and click sounds (generated + soundfx library)

import Foundation
import AVFoundation

/// Plays beep and click sounds (generated or from MP3 files)
class BeepGenerator {

    private var audioPlayer: AVAudioPlayer?
    private let audioEngine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private let sampleRate: Double = 24000
    private var isEngineSetup = false

    init() {
        // Configure audio session
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
        } catch {
            print("❌ [Beep] Failed to configure audio session: \(error)")
        }

        #if DEBUG
        print("✅ [Beep] Audio player initialized")
        #endif
    }

    deinit {
        audioEngine.stop()
    }

    private func setupAudioEngine() {
        guard !isEngineSetup else { return }

        audioEngine.attach(playerNode)

        let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: sampleRate,
            channels: 1,
            interleaved: false
        )!

        audioEngine.connect(playerNode, to: audioEngine.mainMixerNode, format: format)

        do {
            try audioEngine.start()
            isEngineSetup = true
        } catch {
            print("❌ [Beep] Failed to start engine: \(error)")
        }
    }

    /// Available beep types
    enum BeepType: String, CaseIterable, Identifiable {
        // Generated beeps (your approved ones)
        case ready = "Ready"
        case processing = "Processing"

        // soundfx library sounds
        case beep1 = "Beep 1"
        case beep2 = "Beep 2"
        case beep3 = "Beep 3"
        case beep4 = "Beep 4"
        case beep5 = "Beep 5"
        case beep6 = "Beep 6"
        case click1 = "Click 1"
        case click2 = "Click 2"
        case click3 = "Click 3"
        case click4 = "Click 4"
        case click5 = "Click 5"
        case click6 = "Click 6"
        case click7 = "Click 7"

        var id: String { rawValue }

        var isGenerated: Bool {
            self == .ready || self == .processing
        }

        var filename: String? {
            switch self {
            case .ready, .processing: return nil // Generated, no file
            case .beep1: return "beep1"
            case .beep2: return "beep2"
            case .beep3: return "beep3"
            case .beep4: return "beep4"
            case .beep5: return "beep5"
            case .beep6: return "beep6"
            case .click1: return "click1"
            case .click2: return "click2"
            case .click3: return "click3"
            case .click4: return "click4"
            case .click5: return "click5"
            case .click6: return "click6"
            case .click7: return "click7"
            }
        }
    }

    // MARK: - Public API

    /// Play a specific beep type
    /// - Parameters:
    ///   - type: The type of beep to play
    ///   - completion: Optional callback when beep finishes
    func playBeep(_ type: BeepType, completion: (() -> Void)? = nil) {
        // For generated beeps (ready/processing)
        if type.isGenerated {
            setupAudioEngine()

            if !audioEngine.isRunning {
                do {
                    try audioEngine.start()
                } catch {
                    print("❌ [Beep] Failed to start engine: \(error)")
                    completion?()
                    return
                }
            }

            let samples = generateBeep(for: type)
            playGeneratedBuffer(samples: samples, completion: completion)
            return
        }

        // For file-based beeps (soundfx library)
        guard let filename = type.filename else {
            completion?()
            return
        }

        // Try different paths to find the file
        var url: URL?

        // Try 1: In BeepSounds subdirectory
        url = Bundle.main.url(forResource: filename, withExtension: "mp3", subdirectory: "BeepSounds")

        // Try 2: In tts/BeepSounds subdirectory
        if url == nil {
            url = Bundle.main.url(forResource: filename, withExtension: "mp3", subdirectory: "tts/BeepSounds")
        }

        // Try 3: Direct in bundle
        if url == nil {
            url = Bundle.main.url(forResource: filename, withExtension: "mp3")
        }

        // Try 4: Manual path construction
        if url == nil {
            if let bundlePath = Bundle.main.resourcePath {
                let filePath = (bundlePath as NSString).appendingPathComponent("BeepSounds/\(filename).mp3")
                if FileManager.default.fileExists(atPath: filePath) {
                    url = URL(fileURLWithPath: filePath)
                }
            }
        }

        guard let fileURL = url else {
            print("❌ [Beep] File not found: \(filename).mp3")
            print("   Tried paths:")
            print("   - BeepSounds/\(filename).mp3")
            print("   - tts/BeepSounds/\(filename).mp3")
            print("   - \(filename).mp3")
            if let resourcePath = Bundle.main.resourcePath {
                print("   Bundle path: \(resourcePath)")
            }
            completion?()
            return
        }

        print("✅ [Beep] Found: \(fileURL.path)")

        do {
            // Create audio player
            audioPlayer = try AVAudioPlayer(contentsOf: fileURL)
            audioPlayer?.prepareToPlay()
            audioPlayer?.play()

            // Schedule completion after duration
            if let duration = audioPlayer?.duration {
                DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.1) {
                    completion?()
                }
            } else {
                completion?()
            }
        } catch {
            print("❌ [Beep] Failed to play \(filename): \(error)")
            completion?()
        }
    }

    // MARK: - Generation

    private func generateBeep(for type: BeepType) -> [Float] {
        switch type {
        case .ready:
            return generateTone(frequency: 440, duration: 0.15)
        case .processing:
            let beep1 = generateTone(frequency: 880, duration: 0.08)
            let gap = [Float](repeating: 0, count: Int(0.05 * sampleRate))
            let beep2 = generateTone(frequency: 880, duration: 0.08)
            return beep1 + gap + beep2
        default:
            return []
        }
    }

    private func generateTone(frequency: Float, duration: TimeInterval) -> [Float] {
        let frameCount = Int(duration * sampleRate)
        var samples = [Float](repeating: 0, count: frameCount)

        for i in 0..<frameCount {
            let time = Float(i) / Float(sampleRate)
            let phase = 2.0 * Float.pi * frequency * time
            let rawSample = sin(phase)

            let fadeInSamples = Int(sampleRate * 0.02)
            let fadeOutSamples = Int(sampleRate * 0.02)

            let fadeIn = min(Float(i) / Float(fadeInSamples), 1.0)
            let fadeOut = min(Float(frameCount - i) / Float(fadeOutSamples), 1.0)
            let envelope = min(fadeIn, fadeOut)

            samples[i] = rawSample * envelope * 0.3
        }

        return samples
    }

    private func playGeneratedBuffer(samples: [Float], completion: (() -> Void)?) {
        guard !samples.isEmpty else {
            completion?()
            return
        }

        let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: sampleRate,
            channels: 1,
            interleaved: false
        )!

        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: format,
            frameCapacity: AVAudioFrameCount(samples.count)
        ) else {
            completion?()
            return
        }

        buffer.frameLength = buffer.frameCapacity

        guard let channelData = buffer.floatChannelData else {
            completion?()
            return
        }

        for (i, sample) in samples.enumerated() {
            channelData[0][i] = sample
        }

        playerNode.scheduleBuffer(buffer) {
            DispatchQueue.main.async {
                completion?()
            }
        }

        if !playerNode.isPlaying {
            playerNode.play()
        }
    }
}
