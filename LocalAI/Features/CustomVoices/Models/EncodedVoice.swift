//
//  EncodedVoice.swift
//  tts
//
//  Models for voice encoder API responses
//

import Foundation

/// Single voice variant from encoder
struct VoiceVariant: Codable, Identifiable, Equatable {
    let label: String           // "single", "beginning", "middle", "ending"
    let start: Double
    let end: Double
    let transcript: String
    let num_codes: Int
    let duration_seconds: Double
    let codes: [Int32]

    var id: String { label }

    var displayLabel: String {
        switch label {
        case "single": return "Full Clip"
        case "beginning": return "Beginning"
        case "middle": return "Middle"
        case "ending": return "Ending"
        default: return label.capitalized
        }
    }
}

/// Complete encoder response
struct EncodedVoiceResponse: Codable, Equatable {
    let voice_name: String
    let ref_text: String
    let num_codes: Int
    let duration_seconds: Double
    let codes: [Int32]
    let variants: [VoiceVariant]
    let transcript_full: String
}

/// Job submission response
struct EncoderJobSubmission: Codable {
    let job_id: String
    let status: String
    let status_endpoint: String
}

/// Job status response
struct EncoderJobStatus: Codable {
    let job_id: String
    let status: JobStatus
    let result: EncodedVoiceResponse?
    let error: String?
    let submitted_at: String?
    let started_at: String?
    let finished_at: String?

    enum JobStatus: String, Codable {
        case queued
        case processing
        case completed
        case failed
    }
}

/// Saved custom voice (for persistence)
struct CustomVoice: Codable, Identifiable {
    let id: String              // UUID
    let voice_name: String
    let ref_text: String
    let codes: [Int32]
    let num_codes: Int
    let variant_label: String   // Which variant this is
    let created_at: Date
    let source_duration: Double

    init(from variant: VoiceVariant, voiceName: String, createdAt: Date = Date()) {
        self.id = UUID().uuidString
        self.voice_name = voiceName
        self.ref_text = variant.transcript
        self.codes = variant.codes
        self.num_codes = variant.num_codes
        self.variant_label = variant.label
        self.created_at = createdAt
        self.source_duration = variant.duration_seconds
    }

    /// Convert to Voice struct for VoiceManager
    func toVoice() -> Voice {
        Voice(
            voice_name: voice_name,
            ref_text: ref_text,
            codes: codes,
            num_codes: num_codes
        )
    }
}

/// Error types for encoder service
enum VoiceEncoderError: LocalizedError {
    case invalidAudioFile
    case fileTooLarge(size: Int, max: Int)
    case invalidDuration(duration: Double)
    case networkError(String)
    case serverError(String)
    case decodingError

    var errorDescription: String? {
        switch self {
        case .invalidAudioFile:
            return "Invalid audio file format"
        case .fileTooLarge(let size, let max):
            return "File too large (\(size / 1_000_000)MB). Max: \(max / 1_000_000)MB"
        case .invalidDuration(let duration):
            return "Invalid duration (\(String(format: "%.1f", duration))s). Must be ≤10s or >20s"
        case .networkError(let msg):
            return "Network error: \(msg)"
        case .serverError(let msg):
            // Parse HTML error messages
            if msg.contains("413 Request Entity Too Large") {
                return "File too large for server. Try a smaller file or shorter recording."
            } else if msg.contains("<html>") || msg.contains("<body>") {
                // Generic HTML error - extract title if possible
                if let titleRange = msg.range(of: "<title>"),
                   let endRange = msg.range(of: "</title>", range: titleRange.upperBound..<msg.endIndex) {
                    let title = String(msg[titleRange.upperBound..<endRange.lowerBound])
                    return "Server error: \(title)"
                }
                return "Server error occurred"
            }
            return "Server error: \(msg)"
        case .decodingError:
            return "Failed to decode server response"
        }
    }
}

// MARK: - Sample Test Phrases

/// Famous phrases for testing custom voices
struct SamplePhrase: Identifiable, Hashable {
    let id: String
    let text: String
    let attribution: String

    init(_ text: String, by attribution: String) {
        self.id = UUID().uuidString
        self.text = text
        self.attribution = attribution
    }
}

let sampleTestPhrases: [SamplePhrase] = [
    // Historical - American
    SamplePhrase("Four score and seven years ago our fathers brought forth on this continent a new nation.", by: "Abraham Lincoln"),
    SamplePhrase("A house divided against itself cannot stand.", by: "Abraham Lincoln"),
    SamplePhrase("Ask not what your country can do for you, ask what you can do for your country.", by: "John F. Kennedy"),
    SamplePhrase("The only thing we have to fear is fear itself.", by: "Franklin D. Roosevelt"),
    SamplePhrase("We hold these truths to be self-evident, that all men are created equal.", by: "Declaration of Independence"),
    SamplePhrase("Give me liberty, or give me death!", by: "Patrick Henry"),
    SamplePhrase("I only regret that I have but one life to lose for my country.", by: "Nathan Hale"),
    SamplePhrase("Speak softly and carry a big stick.", by: "Theodore Roosevelt"),
    SamplePhrase("That's one small step for man, one giant leap for mankind.", by: "Neil Armstrong"),
    // Sports & Pop Culture
    SamplePhrase("Float like a butterfly, sting like a bee.", by: "Muhammad Ali"),
    SamplePhrase("Life is like a box of chocolates. You never know what you're gonna get.", by: "Forrest Gump"),
    // Literature
    SamplePhrase("It was a bright cold day in April, and the clocks were striking thirteen.", by: "George Orwell"),
    SamplePhrase("All animals are equal, but some animals are more equal than others.", by: "George Orwell"),
    SamplePhrase("I think, therefore I am.", by: "René Descartes"),
    // Utility
    SamplePhrase("The quick brown fox jumps over the lazy dog. This sentence contains every letter of the alphabet.", by: "Pangram")
]
