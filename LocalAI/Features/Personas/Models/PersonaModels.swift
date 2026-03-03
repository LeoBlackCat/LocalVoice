//
//  PersonaModels.swift
//  PersonaBuilder Integration
//
//  Data models for persona building from social media exports or books
//  Adapted from: /Users/leo/dev/personal/extractor/persona_builder/Sources/PersonaBuilder/Models.swift
//

import Foundation

// MARK: - Source Format

enum SourceFormat: String, Codable {
    case instagram = "instagram"
    case facebook = "facebook"
    case whatsapp = "whatsapp"
    case markdown = "markdown"
    case book = "book"
    case unknown = "unknown"

    var displayName: String {
        switch self {
        case .instagram: return "Instagram"
        case .facebook: return "Facebook"
        case .whatsapp: return "WhatsApp"
        case .markdown: return "Markdown"
        case .book: return "Book"
        case .unknown: return "Unknown"
        }
    }
}

// MARK: - Source Type (Social Media vs Book)

enum SourceType: String, Codable {
    case socialMedia = "social_media"
    case book = "book"
}

// MARK: - Persona Description

struct PersonaDescription: Codable {
    let bio: String              // Who they are, background
    let speakingStyle: String    // How they talk
    let systemPrompt: String?    // Custom system prompt override

    init(bio: String, speakingStyle: String, systemPrompt: String? = nil) {
        self.bio = bio
        self.speakingStyle = speakingStyle
        self.systemPrompt = systemPrompt
    }

    /// Check if all fields are empty (no meaningful description)
    var isEmpty: Bool {
        bio.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        speakingStyle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        (systemPrompt?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }
}

// MARK: - Book Chunk Type

enum BookChunkType: String, Codable {
    case bookChunk = "book_chunk"
    case quote = "quote"
}

// MARK: - Book Import Configuration

/// Configuration for importing book files as a persona
struct BookImportConfig {
    let files: [URL]
    let personaName: String
    let description: PersonaDescription?

    /// Create a PersonaDescription if any fields are non-empty
    static func makeDescription(bio: String, speakingStyle: String, customPrompt: String) -> PersonaDescription? {
        let trimmedBio = bio.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedStyle = speakingStyle.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedPrompt = customPrompt.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmedBio.isEmpty && trimmedStyle.isEmpty && trimmedPrompt.isEmpty {
            return nil
        }

        return PersonaDescription(
            bio: trimmedBio,
            speakingStyle: trimmedStyle,
            systemPrompt: trimmedPrompt.isEmpty ? nil : trimmedPrompt
        )
    }
}

// MARK: - Raw Message

struct RawMessage {
    let sender: String
    let content: String
    let timestamp: Date
    let timestampMs: Int64
}

// MARK: - Colocutor (Chat Participant)

/// Represents a participant in a chat export that can be selected for persona building
struct Colocutor: Identifiable {
    let id = UUID()
    let name: String
    let messageCount: Int
    let firstTimestamp: Date?
    let lastTimestamp: Date?
    let platform: SourceFormat
    let conversationPath: String  // For Meta: multiple paths joined by "|||"
    let isDeletedUser: Bool  // True if this is a deleted/unknown user (for message matching)

    /// Date range display string
    var dateRange: String? {
        guard let first = firstTimestamp, let last = lastTimestamp else { return nil }

        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none

        let startStr = formatter.string(from: first)
        let endStr = formatter.string(from: last)

        if startStr == endStr {
            return startStr
        }
        return "\(startStr) – \(endStr)"
    }
}

// MARK: - Message Chunk (Time-based chunks for social media)

struct MessageChunk {
    let messages: [RawMessage]
    let text: String
    let startTimestamp: Date
    let endTimestamp: Date
    let messageCount: Int
    let estimatedTokens: Int

    var dateRange: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short

        let start = formatter.string(from: startTimestamp)
        let end = formatter.string(from: endTimestamp)

        // Check if same day
        let dayFormatter = DateFormatter()
        dayFormatter.dateFormat = "yyyy-MM-dd"

        if dayFormatter.string(from: startTimestamp) == dayFormatter.string(from: endTimestamp) {
            let dateOnlyFormatter = DateFormatter()
            dateOnlyFormatter.dateStyle = .medium
            dateOnlyFormatter.timeStyle = .none

            let timeOnlyFormatter = DateFormatter()
            timeOnlyFormatter.dateStyle = .none
            timeOnlyFormatter.timeStyle = .short

            let date = dateOnlyFormatter.string(from: startTimestamp)
            let startTime = timeOnlyFormatter.string(from: startTimestamp)
            let endTime = timeOnlyFormatter.string(from: endTimestamp)

            return "\(date), \(startTime) - \(endTime)"
        }

        return "\(start) - \(end)"
    }
}

// MARK: - Book Chunk (Section-based chunks for books)

struct BookChunk {
    let text: String
    let sectionHierarchy: [String]  // e.g., ["Part I", "Chapter 3"]
    let chunkIndex: Int
    let estimatedTokens: Int
    let sourceFile: String
    let chunkType: BookChunkType

    init(text: String, sectionHierarchy: [String], chunkIndex: Int, estimatedTokens: Int, sourceFile: String, chunkType: BookChunkType = .bookChunk) {
        self.text = text
        self.sectionHierarchy = sectionHierarchy
        self.chunkIndex = chunkIndex
        self.estimatedTokens = estimatedTokens
        self.sourceFile = sourceFile
        self.chunkType = chunkType
    }

    var sectionPath: String {
        sectionHierarchy.joined(separator: " > ")
    }
}

// MARK: - Meta Export JSON Models (Instagram/Facebook)

struct MetaMessageFile: Codable {
    let participants: [MetaParticipant]
    let messages: [MetaMessage]
}

struct MetaParticipant: Codable {
    let name: String?
}

struct MetaMessage: Codable {
    let sender_name: String?
    let timestamp_ms: Int64?
    let content: String?
}

// MARK: - Token Estimation

/// Estimate token count for text (rough approximation)
func estimateTokens(_ text: String) -> Int {
    // Regex approximation matching OpenAI tokenizer
    let pattern = #"\w+|[^\w\s]"#
    guard let regex = try? NSRegularExpression(pattern: pattern) else {
        // Fallback: ~1.3 tokens per word
        return max(1, text.components(separatedBy: .whitespaces).count * 13 / 10)
    }
    return max(1, regex.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text)))
}
