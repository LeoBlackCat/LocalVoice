// AudioPlayer.swift
// Audio playback using AVAudioEngine

import Foundation
import AVFoundation
import Combine

class AudioPlayer: ObservableObject {

    @Published var isPlaying: Bool = false

    private let audioEngine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()

    init() {
        print("🎵 AudioPlayer init starting...")
        setupAudioEngine()
        print("🎵 AudioPlayer init complete, engine running: \(audioEngine.isRunning)")
    }

    deinit {
        // Only stop the player node, don't stop the engine or deactivate session
        // This prevents interfering with a new AudioPlayer being created
        print("🗑️ AudioPlayer deinit starting, isPlaying: \(isPlaying)")
        if isPlaying {
            playerNode.stop()
            print("   Stopped player node")
        }
        print("🗑️ AudioPlayer deallocated")
    }

    /// Setup audio engine and configure audio session
    private func setupAudioEngine() {
        print("⚙️ Setting up audio engine...")

        // Attach player node
        audioEngine.attach(playerNode)

        // Connect to main mixer
        let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: 24000,
            channels: 1,
            interleaved: false
        )!

        audioEngine.connect(playerNode, to: audioEngine.mainMixerNode, format: format)

        // Configure audio session for playback
        do {
            let session = AVAudioSession.sharedInstance()
            print("   Configuring audio session...")
            // Use playAndRecord to allow STT after playback
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            print("✅ Audio session configured (playAndRecord)")
        } catch {
            print("❌ Failed to configure audio session: \(error)")
        }

        // Start engine
        do {
            print("   Starting audio engine...")
            try audioEngine.start()
            print("✅ Audio engine started, running: \(audioEngine.isRunning)")
        } catch {
            print("❌ Failed to start audio engine: \(error)")
        }
    }

    /// Play audio samples
    /// - Parameters:
    ///   - samples: Audio samples (Float array)
    ///   - sampleRate: Sample rate (default: 24000 Hz)
    func play(samples: [Float], sampleRate: Double = 24000) {
        guard !samples.isEmpty else {
            print("⚠️  Cannot play empty audio")
            return
        }

        // Stop any current playback
        stop()

        print("🔊 Playing audio: \(samples.count) samples at \(sampleRate) Hz")

        // Create audio buffer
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
            print("❌ Failed to create audio buffer")
            return
        }

        buffer.frameLength = buffer.frameCapacity

        // Copy samples to buffer
        guard let channelData = buffer.floatChannelData else {
            print("❌ Failed to get channel data")
            return
        }

        for (index, sample) in samples.enumerated() {
            channelData[0][index] = sample
        }

        // Ensure player node is properly connected
        print("🔌 Checking player node connection...")
        print("   Player node attached: \(audioEngine.attachedNodes.contains(playerNode))")
        print("   Output format: \(playerNode.outputFormat(forBus: 0))")

        // Check audio session routing
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        print("🔊 Audio session status:")
        print("   Category: \(session.category.rawValue)")
        print("   Current route: \(session.currentRoute)")
        print("   Output volume: \(session.outputVolume)")
        #endif

        // Schedule and play
        playerNode.scheduleBuffer(buffer) { [weak self] in
            DispatchQueue.main.async {
                self?.isPlaying = false
                print("✅ Playback finished")
            }
        }

        // IMPORTANT: Check if player node is already playing
        if playerNode.isPlaying {
            print("⚠️ Player node already playing, stopping first...")
            playerNode.stop()
        }

        // Ensure audio engine is running
        if !audioEngine.isRunning {
            print("⚠️ Audio engine stopped, restarting...")
            do {
                try audioEngine.start()
                print("✅ Audio engine restarted")
            } catch {
                print("❌ Failed to restart engine: \(error)")
            }
        }

        // Start player node at a specific time (immediate)
        print("▶️ Starting player node...")

        // Use play(at:) for immediate playback
        let sampleTime = AVAudioFramePosition(0)
        let when = AVAudioTime(sampleTime: sampleTime, atRate: sampleRate)
        playerNode.play(at: when)

        isPlaying = true

        let duration = Double(samples.count) / sampleRate

        // Wait a tiny bit for playback to actually start
        Thread.sleep(forTimeInterval: 0.05)

        print("✅ Player node started, playing \(String(format: "%.2f", duration))s of audio")
        print("   Player node is playing: \(playerNode.isPlaying)")
        print("   Audio engine running: \(audioEngine.isRunning)")
    }

    /// Stop playback
    func stop() {
        if isPlaying {
            playerNode.stop()
            isPlaying = false
            print("⏸️  Playback stopped")
        }
        // Don't deactivate session - we're in playAndRecord mode shared with STT
    }

    /// Check if audio engine is running
    var isEngineRunning: Bool {
        return audioEngine.isRunning
    }
}

// MARK: - Usage Example

/*
 Usage:

 1. Create player:
    let audioPlayer = AudioPlayer()

 2. Play audio:
    audioPlayer.play(samples: audioSamples, sampleRate: 24000)

 3. Stop playback:
    audioPlayer.stop()

 4. Check if playing:
    if audioPlayer.isPlaying {
        // Audio is playing
    }

 The player automatically:
 - Configures audio session for playback
 - Creates audio engine with 24kHz format
 - Handles buffer management
 - Updates isPlaying state
 - Cleans up on deinit
 */
