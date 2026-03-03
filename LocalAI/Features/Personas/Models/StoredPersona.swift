//
//  StoredPersona.swift
//  PersonaBuilder Integration
//
//  Database models for personas and persona chunks
//

import Foundation

// MARK: - Stored Persona (Database Model)

@available(iOS 18.0, *)
struct StoredPersona: Identifiable {
    let id: Int64
    let name: String              // Unique identifier (e.g., "elon_musk_whatsapp")
    let displayName: String       // Display name (e.g., "Elon Musk")
    let sourceType: SourceType    // social_media or book
    let sourceFormat: SourceFormat // instagram, facebook, whatsapp, markdown, etc.
    let sourcePath: String        // Path to imported ZIP/folder/file
    let messageCount: Int         // Number of messages/sections
    let chunkCount: Int           // Number of chunks created
    let indexedDate: Date         // When imported
    let bio: String?              // Persona bio
    let speakingStyle: String?    // How they communicate
    let systemPrompt: String?     // Custom system prompt
    let createdDate: Date         // Creation timestamp

    var sourceIcon: String {
        switch sourceType {
        case .book:
            return "book.fill"
        case .socialMedia:
            switch sourceFormat {
            case .instagram: return "camera.fill"
            case .facebook: return "f.circle.fill"
            case .whatsapp: return "message.fill"
            default: return "message.fill"
            }
        }
    }

    var sourceColor: String {
        switch sourceFormat {
        case .instagram: return "#E4405F"
        case .facebook: return "#1877F2"
        case .whatsapp: return "#25D366"
        case .markdown, .book: return "#FF6B35"
        default: return "#007AFF"
        }
    }
}

// MARK: - Persona Chunk Metadata

@available(iOS 18.0, *)
struct PersonaChunkMetadata {
    let text: String
    let startTimestamp: Date?     // For social media chunks
    let endTimestamp: Date?       // For social media chunks
    let sectionHierarchy: [String]? // For book chunks (e.g., ["Chapter 1", "Section A"])
    let messageCount: Int         // Number of messages in this chunk
    let tokenCount: Int           // Estimated token count
    let chunkIndex: Int           // Index in sequence

    /// Get a human-readable date range or section path
    var dateRangeOrSection: String {
        if let sections = sectionHierarchy, !sections.isEmpty {
            return sections.joined(separator: " > ")
        }

        if let start = startTimestamp, let end = endTimestamp {
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            formatter.timeStyle = .none

            let startStr = formatter.string(from: start)
            let endStr = formatter.string(from: end)

            if startStr == endStr {
                return startStr
            } else {
                return "\(startStr) - \(endStr)"
            }
        }

        return "Unknown"
    }

    /// Initialize from MessageChunk (social media)
    init(from messageChunk: MessageChunk, chunkIndex: Int) {
        self.text = messageChunk.text
        self.startTimestamp = messageChunk.startTimestamp
        self.endTimestamp = messageChunk.endTimestamp
        self.sectionHierarchy = nil
        self.messageCount = messageChunk.messageCount
        self.tokenCount = messageChunk.estimatedTokens
        self.chunkIndex = chunkIndex
    }

    /// Initialize from BookChunk (books)
    init(from bookChunk: BookChunk) {
        self.text = bookChunk.text
        self.startTimestamp = nil
        self.endTimestamp = nil
        self.sectionHierarchy = bookChunk.sectionHierarchy
        self.messageCount = 1 // Books don't have "messages"
        self.tokenCount = bookChunk.estimatedTokens
        self.chunkIndex = bookChunk.chunkIndex
    }

    /// Initialize directly (for database retrieval)
    init(text: String, startTimestamp: Date?, endTimestamp: Date?,
         sectionHierarchy: [String]?, messageCount: Int, tokenCount: Int, chunkIndex: Int) {
        self.text = text
        self.startTimestamp = startTimestamp
        self.endTimestamp = endTimestamp
        self.sectionHierarchy = sectionHierarchy
        self.messageCount = messageCount
        self.tokenCount = tokenCount
        self.chunkIndex = chunkIndex
    }
}

// MARK: - Persona Search Result

@available(iOS 18.0, *)
struct PersonaSearchResult {
    let chunk: PersonaChunkMetadata
    let similarity: Double        // 1.0 - distance (higher = more similar)
    let dateRange: String?        // Human-readable time range or section

    /// Distance (lower = more similar, for raw vector search)
    var distance: Float {
        Float(1.0 - similarity)
    }
}
