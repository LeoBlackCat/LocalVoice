//
//  CustomVoiceRecorder.swift
//  tts
//
//  Records audio in WAV format for voice encoding
//

import AVFoundation
import Combine

@MainActor
class CustomVoiceRecorder: ObservableObject {
    @Published var isRecording = false
    @Published var recordedAudioURL: URL?
    @Published var recordingDuration: TimeInterval = 0
    @Published var errorMessage: String?
    @Published var audioLevel: Float = -160.0  // Current audio level in dB (-160 to 0)

    private var audioRecorder: AVAudioRecorder?
    private var recordingTimer: Timer?
    private var recordingStartTime: Date?

    /// Start recording audio to WAV file
    func startRecording() async {
        print("🎙️ [Recorder] Starting recording...")

        // Configure audio session
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)
        } catch {
            errorMessage = "Failed to configure audio session: \(error.localizedDescription)"
            print("❌ [Recorder] \(errorMessage ?? "")")
            return
        }

        // Create temporary file URL
        let tempDir = FileManager.default.temporaryDirectory
        let filename = "voice_recording_\(Date().timeIntervalSince1970).wav"
        let fileURL = tempDir.appendingPathComponent(filename)

        // WAV recording settings
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatLinearPCM),
            AVSampleRateKey: 16000.0,  // 16kHz sample rate
            AVNumberOfChannelsKey: 1,   // Mono
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsFloatKey: false,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]

        do {
            audioRecorder = try AVAudioRecorder(url: fileURL, settings: settings)
            audioRecorder?.isMeteringEnabled = true  // Enable audio level metering
            audioRecorder?.prepareToRecord()
            audioRecorder?.record()

            isRecording = true
            recordingStartTime = Date()
            recordedAudioURL = fileURL
            errorMessage = nil

            // Start timer to update duration and audio level
            recordingTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                guard let self, let startTime = self.recordingStartTime else { return }
                Task { @MainActor in
                    self.recordingDuration = Date().timeIntervalSince(startTime)

                    // Update audio level meter
                    self.audioRecorder?.updateMeters()
                    if let recorder = self.audioRecorder {
                        // Get average power for channel 0 (mono recording)
                        // Range is typically -160 dB (silence) to 0 dB (max)
                        let averagePower = recorder.averagePower(forChannel: 0)
                        self.audioLevel = averagePower
                    }
                }
            }

            print("✅ [Recorder] Recording started: \(filename)")
        } catch {
            errorMessage = "Failed to start recording: \(error.localizedDescription)"
            print("❌ [Recorder] \(errorMessage ?? "")")
        }
    }

    /// Stop recording
    func stopRecording() {
        print("🛑 [Recorder] Stopping recording...")

        recordingTimer?.invalidate()
        recordingTimer = nil

        audioRecorder?.stop()
        audioRecorder = nil

        isRecording = false
        audioLevel = -160.0  // Reset audio level

        // Deactivate audio session
        do {
            try AVAudioSession.sharedInstance().setActive(false)
        } catch {
            print("⚠️ [Recorder] Failed to deactivate audio session: \(error)")
        }

        if let url = recordedAudioURL {
            print("✅ [Recorder] Recording saved: \(url.lastPathComponent)")
            print("   Duration: \(String(format: "%.1f", recordingDuration))s")
        }
    }

    /// Cancel recording and delete file
    func cancelRecording() {
        stopRecording()

        if let url = recordedAudioURL {
            try? FileManager.default.removeItem(at: url)
            print("🗑️ [Recorder] Recording deleted")
        }

        recordedAudioURL = nil
        recordingDuration = 0
    }

    /// Reset state for new recording
    func reset() {
        if isRecording {
            cancelRecording()
        }
        recordedAudioURL = nil
        recordingDuration = 0
        errorMessage = nil
    }

    /// Check if microphone permission is granted
    func checkMicrophonePermission() async -> Bool {
        #if os(iOS)
        let status = AVAudioSession.sharedInstance().recordPermission
        switch status {
        case .granted:
            return true
        case .denied:
            errorMessage = "Microphone access denied. Please enable in Settings."
            return false
        case .undetermined:
            // Request permission
            return await withCheckedContinuation { continuation in
                AVAudioSession.sharedInstance().requestRecordPermission { granted in
                    continuation.resume(returning: granted)
                }
            }
        @unknown default:
            return false
        }
        #else
        return true
        #endif
    }
}
