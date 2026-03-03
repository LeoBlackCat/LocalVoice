//
//  AudioCaptureManager.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import AVFAudio
import Combine


// MARK: - Audio Capture Manager

/// Simple audio capture manager for feeding buffers to STT
@MainActor
class AudioCaptureManager: ObservableObject {
    @Published var isRecording = false

    private var audioEngine: AVAudioEngine?
    private var inputNode: AVAudioInputNode?
    private var audioCallback: ((AVAudioPCMBuffer) -> Void)?

    func startCapture(onBuffer: @escaping (AVAudioPCMBuffer) -> Void) async throws {
        print("🎤 [AudioCapture] Starting capture...")

        self.audioCallback = onBuffer

        // Setup audio session
        #if os(iOS)
        let audioSession = AVAudioSession.sharedInstance()
        try audioSession.setCategory(.playAndRecord, mode: .spokenAudio, options: .defaultToSpeaker)
        try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
        #endif

        // Create audio engine
        let engine = AVAudioEngine()
        self.audioEngine = engine

        let inputNode = engine.inputNode
        self.inputNode = inputNode

        let inputFormat = inputNode.outputFormat(forBus: 0)
        print("🎤 [AudioCapture] Input format: \(inputFormat)")

        // Install tap
        inputNode.installTap(onBus: 0, bufferSize: 4096, format: inputFormat) { [weak self] buffer, _ in
            self?.audioCallback?(buffer)
        }

        // Start engine
        try engine.start()
        print("✅ [AudioCapture] Engine started")

        isRecording = true
    }

    func stopCapture() async {
        print("🛑 [AudioCapture] Stopping capture...")

        inputNode?.removeTap(onBus: 0)

        audioEngine?.stop()
        audioEngine = nil
        inputNode = nil
        audioCallback = nil

        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false)
        #endif

        isRecording = false
        print("✅ [AudioCapture] Capture stopped")
    }
}
