//
//  VoiceCreationManager.swift
//  tts
//
//  Singleton manager for voice creation state
//  Preserves state across view recreations (theme changes, navigation, etc.)
//

import Foundation
import SwiftUI
import UIKit
import AVFoundation
import Combine
import NeoBrutalism

// MARK: - Encoding History Model

struct StoredEncoding: Identifiable, Codable, Equatable {
    let id: UUID
    var voiceName: String
    var status: String
    var createdAt: Date
    var response: EncodedVoiceResponse?
    var errorMessage: String?
    var serverJobId: String?  // Server-side job ID for polling
}

@MainActor
class VoiceCreationManager: NSObject, ObservableObject, AVAudioPlayerDelegate {
    static let shared = VoiceCreationManager()

    // MARK: - Toast Notifications
    let toastManager = NBToastManager()

    // MARK: - Recording State
    @Published var recorder = CustomVoiceRecorder()
    @Published var audioSource: AudioSource = .record
    @Published var selectedAudioFile: URL?
    @Published private(set) var audioPlayer: AVAudioPlayer?
    @Published var isPlayingRecording: Bool = false

    enum AudioSource {
        case record
        case upload
    }

    // MARK: - Voice Configuration
    @Published var voiceName: String = ""
    @Published var voiceNameWasManuallyEdited: Bool = false
    @Published var referenceText: String = ""

    // MARK: - Encoding State
    @Published var isEncoding: Bool = false
    @Published var encodingProgress: String = ""
    @Published var encodedResponse: EncodedVoiceResponse?
    @Published var errorMessage: String?
    @Published var encodingHistory: [StoredEncoding] = []

    // MARK: - Preview State
    @Published var previewingCustomVoiceId: String?
    @Published var previewErrorMessage: String?
    @Published private(set) var previewTask: Task<Void, Never>?

    // MARK: - Services
    private let encoderService = VoiceEncoderService()
    private let voiceManager = VoiceManager()
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Persistence
    private let encodingHistoryKey = "my.localvoice.encodingHistory"
    private let userDefaults = UserDefaults.standard

    // MARK: - Haptic Feedback
    private let impactGenerator = UIImpactFeedbackGenerator(style: .heavy)
    private let notificationGenerator = UINotificationFeedbackGenerator()

    override private init() {
        super.init()
        voiceManager.loadVoices()

        // Forward recorder's objectWillChange to this manager's objectWillChange
        // This ensures UI updates when recorder properties change
        recorder.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        // Prepare haptic feedback generators
        impactGenerator.prepare()
        notificationGenerator.prepare()

        // Load persisted encoding history
        loadEncodingHistory()

        // Resume polling for any incomplete jobs
        resumePollingForIncompleteJobs()
    }

    // MARK: - Haptic Feedback

    /// Vibrate to indicate recording start
    func vibrateForRecordingStart() {
        impactGenerator.prepare()
        impactGenerator.impactOccurred(intensity: 1.0)
    }

    /// Vibrate to indicate recording stop
    func vibrateForRecordingStop() {
        notificationGenerator.prepare()
        notificationGenerator.notificationOccurred(.success)
    }

    // MARK: - AVAudioPlayerDelegate

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            // Handle recording playback completion
            if player == audioPlayer {
                isPlayingRecording = false
            }
        }
    }

    // MARK: - Recording Actions

    func playRecording() {
        guard let url = recorder.recordedAudioURL else { return }

        do {
            stopPlayback()
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)
            audioPlayer = try AVAudioPlayer(contentsOf: url)
            audioPlayer?.delegate = self
            audioPlayer?.prepareToPlay()
            audioPlayer?.play()
            isPlayingRecording = true
            print("▶️ Playing recording: \(url.lastPathComponent)")
        } catch {
            print("❌ Failed to play recording: \(error)")
            isPlayingRecording = false
        }
    }

    func stopPlayback() {
        audioPlayer?.stop()
        audioPlayer = nil
        isPlayingRecording = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func retakeRecording() async {
        stopPlayback()
        recorder.reset()
        await recorder.startRecording()
    }

    func clearRecording() {
        stopPlayback()
        recorder.reset()
    }

    // MARK: - Voice Preview

    func previewCustomVoice(_ voice: Voice, using ttsEngine: SharedTTSEngine) {
        stopCustomVoicePreview()

        previewTask = Task {
            previewingCustomVoiceId = voice.id
            previewErrorMessage = nil

            defer {
                Task { @MainActor in
                    if previewingCustomVoiceId == voice.id {
                        previewingCustomVoiceId = nil
                    }
                }
            }

            do {
                let phrase = sampleTestPhrases.randomElement()?.text ?? "Testing custom voice preview."
                try await ttsEngine.testVoice(voice: voice, text: phrase)
            } catch {
                previewErrorMessage = "Failed to preview \(voice.displayName): \(error.localizedDescription)"
            }
        }
    }

    func stopCustomVoicePreview() {
        previewTask?.cancel()
        previewTask = nil
        previewingCustomVoiceId = nil
    }

    // MARK: - Voice Encoding

    func encodeVoice() {
        guard canEncode else { return }

        let audioURL = audioSource == .record ? recorder.recordedAudioURL! : selectedAudioFile!
        let jobId = UUID()
        let jobVoiceName = voiceName
        let wasRecording = audioSource == .record

        isEncoding = true
        errorMessage = nil
        encodedResponse = nil
        encodingProgress = "Preparing audio..."

        Task {
            do {
                // Check service health first
                encodingProgress = "Checking service..."
                let isHealthy = try await encoderService.healthCheck()
                guard isHealthy else {
                    throw VoiceEncoderError.serverError("Encoder service unavailable")
                }

                // Submit job to server
                encodingProgress = "Submitting job..."
                let jobSubmission = try await encoderService.submitEncodingJob(
                    voiceName: voiceName,
                    audioFileURL: audioURL,
                    refText: referenceText.isEmpty ? nil : referenceText,
                    removeSilence: true,
                    whisperModel: "base",
                    segments: 3
                )

                let serverJobId = jobSubmission.job_id
                print("📤 [VoiceCreation] Job submitted with server ID: \(serverJobId)")

                // Add to history with server job ID
                insertEncodingHistoryEntry(id: jobId, voiceName: jobVoiceName, status: "Job submitted, waiting in queue...", serverJobId: serverJobId)

                // Show submission success toast
                toastManager.show(
                    title: "Accepted for Processing",
                    message: "You'll be notified when encoding finishes",
                    type: .success,
                    duration: 4.0
                )

                // Reset recording/upload state after successful submission
                resetAfterSubmission(wasRecording: wasRecording)

                // Start polling for this job
                pollJobUntilComplete(localJobId: jobId, serverJobId: serverJobId)

            } catch {
                isEncoding = false
                encodingProgress = ""
                errorMessage = error.localizedDescription

                // Show error toast
                toastManager.show(
                    title: "Encoding Failed",
                    message: error.localizedDescription,
                    type: .error,
                    duration: 5.0
                )

                print("❌ Encoding failed: \(error)")
            }
        }
    }

    /// Poll a job until it completes or fails (no timeout)
    private func pollJobUntilComplete(localJobId: UUID, serverJobId: String) {
        Task {
            let pollInterval: TimeInterval = 5.0
            var attempt = 0

            while true {
                attempt += 1
                do {
                    let status = try await encoderService.fetchJobStatus(jobId: serverJobId)
                    print("   [Poll \(attempt)] Job \(serverJobId): \(status.status.rawValue)")

                    switch status.status {
                    case .queued:
                        updateEncodingHistoryEntry(id: localJobId, status: "Queued... (\(attempt))")

                    case .processing:
                        updateEncodingHistoryEntry(id: localJobId, status: "Processing... (\(attempt))")

                    case .completed:
                        guard let result = status.result else {
                            updateEncodingHistoryEntry(id: localJobId, status: "Failed", errorMessage: "Job completed but no result")
                            return
                        }
                        updateEncodingHistoryEntry(id: localJobId, status: "Completed", response: result)

                        // Show success toast
                        toastManager.show(
                            title: "Voice Encoded Successfully",
                            message: "\(result.variants.count) variant(s) ready",
                            type: .success,
                            duration: 4.0
                        )

                        print("✅ Voice encoded successfully: \(result.variants.count) variant(s)")
                        isEncoding = false
                        encodingProgress = ""
                        return

                    case .failed:
                        let errorMsg = status.error ?? "Unknown error"
                        updateEncodingHistoryEntry(id: localJobId, status: "Failed", errorMessage: errorMsg)

                        toastManager.show(
                            title: "Encoding Failed",
                            message: errorMsg,
                            type: .error,
                            duration: 5.0
                        )
                        isEncoding = false
                        encodingProgress = ""
                        return
                    }

                    // Wait before next poll
                    try await Task.sleep(nanoseconds: UInt64(pollInterval * 1_000_000_000))

                } catch {
                    print("⚠️ [VoiceCreation] Poll error: \(error)")
                    // Continue polling on network errors, but update status
                    updateEncodingHistoryEntry(id: localJobId, status: "Checking... (retry \(attempt))")
                    try? await Task.sleep(nanoseconds: UInt64(pollInterval * 1_000_000_000))
                }
            }
        }
    }

    /// Resume polling for any incomplete jobs (called on app launch)
    private func resumePollingForIncompleteJobs() {
        print("📋 [VoiceCreation] Checking for incomplete jobs to resume...")
        print("   Total jobs in history: \(encodingHistory.count)")

        for (index, job) in encodingHistory.enumerated() {
            let status = job.status.lowercased()
            let isComplete = status.contains("completed") || status.contains("failed") || status.contains("timeout")
            print("   [\(index)] \(job.voiceName): status='\(job.status)', serverJobId=\(job.serverJobId ?? "nil"), complete=\(isComplete)")
        }

        // Find jobs that are incomplete
        var jobsToResume: [(StoredEncoding, String)] = []
        var jobsToMarkLost: [UUID] = []

        for job in encodingHistory {
            let status = job.status.lowercased()
            let isComplete = status.contains("completed") || status.contains("failed") || status.contains("timeout") || status.contains("lost")

            if !isComplete {
                if let serverJobId = job.serverJobId {
                    jobsToResume.append((job, serverJobId))
                } else {
                    // Old job without server ID - mark as lost
                    jobsToMarkLost.append(job.id)
                }
            }
        }

        // Mark old jobs without serverJobId as lost
        for jobId in jobsToMarkLost {
            print("⚠️ [VoiceCreation] Job \(jobId) has no server ID - marking as lost")
            updateEncodingHistoryEntry(id: jobId, status: "Lost - no server ID", errorMessage: "Job was created before server ID tracking. Please delete and retry.")
        }

        if jobsToResume.isEmpty {
            print("📋 [VoiceCreation] No incomplete jobs to resume")
            return
        }

        print("🔄 [VoiceCreation] Resuming polling for \(jobsToResume.count) incomplete job(s)")

        for (job, serverJobId) in jobsToResume {
            print("   - Resuming job \(job.voiceName) (server: \(serverJobId))")
            pollJobUntilComplete(localJobId: job.id, serverJobId: serverJobId)
        }
    }

    private func resetAfterSubmission(wasRecording: Bool) {
        if wasRecording {
            // Clear recording
            recorder.cancelRecording()
        } else {
            // Clear uploaded file
            if let url = selectedAudioFile {
                try? FileManager.default.removeItem(at: url)
            }
            selectedAudioFile = nil
        }

        // Reset to default state
        isEncoding = false
        encodingProgress = ""

        print("🧹 Reset state after successful submission")
    }

    var canEncode: Bool {
        !voiceName.isEmpty &&
        !isEncoding &&
        (audioSource == .record ? recorder.recordedAudioURL != nil : selectedAudioFile != nil)
    }

    // MARK: - Voice Name Management

    func autoAssignVoiceNameIfNeeded(force: Bool = false) {
        if force || voiceName.isEmpty || !voiceNameWasManuallyEdited {
            voiceName = VoiceNameGenerator.randomName()
            voiceNameWasManuallyEdited = false
        }
    }

    func randomizeVoiceName() {
        autoAssignVoiceNameIfNeeded(force: true)
    }

    // MARK: - Encoding History

    private func insertEncodingHistoryEntry(id: UUID, voiceName: String, status: String, serverJobId: String? = nil) {
        let entry = StoredEncoding(
            id: id,
            voiceName: voiceName,
            status: status,
            createdAt: Date(),
            response: nil,
            errorMessage: nil,
            serverJobId: serverJobId
        )
        encodingHistory.insert(entry, at: 0)
        saveEncodingHistory()
    }

    private func updateEncodingHistoryEntry(
        id: UUID,
        status: String? = nil,
        response: EncodedVoiceResponse? = nil,
        errorMessage: String? = nil
    ) {
        guard let index = encodingHistory.firstIndex(where: { $0.id == id }) else { return }
        if let status {
            encodingHistory[index].status = status
        }
        if let response {
            encodingHistory[index].response = response
        }
        if let errorMessage {
            encodingHistory[index].errorMessage = errorMessage
        }
        saveEncodingHistory()
    }

    func deleteEncodingHistoryEntry(id: UUID) {
        encodingHistory.removeAll { $0.id == id }
        saveEncodingHistory()
        print("🗑️ Deleted encoding job: \(id)")
    }

    func clearEncodingHistory() {
        encodingHistory.removeAll()
        saveEncodingHistory()
        print("🗑️ Cleared all encoding history")
    }

    // MARK: - Persistence

    private func loadEncodingHistory() {
        guard let data = userDefaults.data(forKey: encodingHistoryKey) else {
            print("📝 No encoding history found in storage")
            return
        }

        do {
            let decoder = JSONDecoder()
            encodingHistory = try decoder.decode([StoredEncoding].self, from: data)
            print("✅ Loaded \(encodingHistory.count) encoding job(s) from storage")
        } catch {
            print("❌ Failed to load encoding history: \(error)")
            encodingHistory = []
        }
    }

    private func saveEncodingHistory() {
        do {
            let encoder = JSONEncoder()
            let data = try encoder.encode(encodingHistory)
            userDefaults.set(data, forKey: encodingHistoryKey)
            print("💾 Saved \(encodingHistory.count) encoding job(s) to storage")
        } catch {
            print("❌ Failed to save encoding history: \(error)")
        }
    }

    // MARK: - Cleanup

    func cleanup() {
        stopPlayback()
        stopCustomVoicePreview()
    }
}
