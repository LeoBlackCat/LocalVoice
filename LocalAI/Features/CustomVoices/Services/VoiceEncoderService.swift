//
//  VoiceEncoderService.swift
//  tts
//
//  Stubbed - no external API calls
//

import Foundation

class VoiceEncoderService {
    private let maxFileSize = 100 * 1024 * 1024 // 100 MB

    /// Check service health (stubbed - always returns false)
    func healthCheck() async throws -> Bool {
        return false
    }

    /// Encode audio file to voice codes (stubbed - returns empty response)
    func encodeVoice(
        voiceName: String,
        audioFileURL: URL,
        refText: String? = nil,
        removeSilence: Bool = true,
        whisperModel: String = "base",
        segments: Int = 3,
        onStatusUpdate: ((String) -> Void)? = nil
    ) async throws -> EncodedVoiceResponse {
        print("[VoiceEncoder] Stubbed - encoding disabled")
        onStatusUpdate?("Encoding disabled")
        throw VoiceEncoderError.serverError("Voice encoding is disabled")
    }

    /// Submit encoding job (stubbed)
    func submitEncodingJob(
        voiceName: String,
        audioFileURL: URL,
        refText: String?,
        removeSilence: Bool,
        whisperModel: String,
        segments: Int
    ) async throws -> EncoderJobSubmission {
        print("[VoiceEncoder] Stubbed - encoding disabled")
        throw VoiceEncoderError.serverError("Voice encoding is disabled")
    }

    /// Fetch job status (stubbed)
    func fetchJobStatus(jobId: String) async throws -> EncoderJobStatus {
        print("[VoiceEncoder] Stubbed - encoding disabled")
        throw VoiceEncoderError.serverError("Voice encoding is disabled")
    }

    /// Transcribe audio without encoding (stubbed)
    func transcribe(
        audioFileURL: URL,
        maxDuration: Double = 300,
        whisperModel: String = "base"
    ) async throws -> TranscriptResponse {
        print("[VoiceEncoder] Stubbed - transcription disabled")
        throw VoiceEncoderError.serverError("Transcription is disabled")
    }
}

// MARK: - Transcript Response

struct TranscriptResponse: Codable {
    let duration_seconds: Double
    let transcript: String
    let segments: [TranscriptSegment]

    struct TranscriptSegment: Codable {
        let start: Double
        let end: Double
        let text: String
    }
}
