//
//  PersonaExportModels.swift
//  LocalVoice
//
//  Models for persona export/import in .localvoice packages
//

import Foundation

// MARK: - Persona Export Data

/// Persona metadata for export (persona.json)
@available(iOS 18.0, *)
struct PersonaExportData: Codable {
    /// Internal name (unique identifier)
    let name: String

    /// Display name
    let displayName: String

    /// Source type: social_media or book
    let sourceType: String

    /// Source format: instagram, facebook, whatsapp, markdown, book
    let sourceFormat: String

    /// Number of messages/sections
    let messageCount: Int

    /// Number of chunks
    let chunkCount: Int

    /// Persona bio
    let bio: String?

    /// Speaking style description
    let speakingStyle: String?

    /// Custom system prompt
    let systemPrompt: String?

    /// When the persona was created
    let createdDate: Date

    enum CodingKeys: String, CodingKey {
        case name
        case displayName = "display_name"
        case sourceType = "source_type"
        case sourceFormat = "source_format"
        case messageCount = "message_count"
        case chunkCount = "chunk_count"
        case bio
        case speakingStyle = "speaking_style"
        case systemPrompt = "system_prompt"
        case createdDate = "created_date"
    }

    /// Create from StoredPersona
    init(from persona: StoredPersona) {
        self.name = persona.name
        self.displayName = persona.displayName
        self.sourceType = persona.sourceType.rawValue
        self.sourceFormat = persona.sourceFormat.rawValue
        self.messageCount = persona.messageCount
        self.chunkCount = persona.chunkCount
        self.bio = persona.bio
        self.speakingStyle = persona.speakingStyle
        self.systemPrompt = persona.systemPrompt
        self.createdDate = persona.createdDate
    }

    /// Get SourceType enum
    var sourceTypeEnum: SourceType? {
        SourceType(rawValue: sourceType)
    }

    /// Get SourceFormat enum
    var sourceFormatEnum: SourceFormat? {
        SourceFormat(rawValue: sourceFormat)
    }
}

// MARK: - Chunk Export Data

/// Single chunk for export (in chunks.json array)
@available(iOS 18.0, *)
struct ChunkExportData: Codable {
    /// Chunk text content
    let text: String

    /// Start timestamp (Unix seconds) - for social media chunks
    let startTimestamp: Int64?

    /// End timestamp (Unix seconds) - for social media chunks
    let endTimestamp: Int64?

    /// Section hierarchy (JSON array) - for book chunks
    let sectionHierarchy: [String]?

    /// Number of messages in this chunk
    let messageCount: Int

    /// Estimated token count
    let tokenCount: Int

    /// Sequential index
    let chunkIndex: Int

    enum CodingKeys: String, CodingKey {
        case text
        case startTimestamp = "start_timestamp"
        case endTimestamp = "end_timestamp"
        case sectionHierarchy = "section_hierarchy"
        case messageCount = "message_count"
        case tokenCount = "token_count"
        case chunkIndex = "chunk_index"
    }

    /// Create from PersonaChunkMetadata
    init(from chunk: PersonaChunkMetadata) {
        self.text = chunk.text
        self.startTimestamp = chunk.startTimestamp.map { Int64($0.timeIntervalSince1970) }
        self.endTimestamp = chunk.endTimestamp.map { Int64($0.timeIntervalSince1970) }
        self.sectionHierarchy = chunk.sectionHierarchy
        self.messageCount = chunk.messageCount
        self.tokenCount = chunk.tokenCount
        self.chunkIndex = chunk.chunkIndex
    }

    /// Create directly
    init(
        text: String,
        startTimestamp: Int64?,
        endTimestamp: Int64?,
        sectionHierarchy: [String]?,
        messageCount: Int,
        tokenCount: Int,
        chunkIndex: Int
    ) {
        self.text = text
        self.startTimestamp = startTimestamp
        self.endTimestamp = endTimestamp
        self.sectionHierarchy = sectionHierarchy
        self.messageCount = messageCount
        self.tokenCount = tokenCount
        self.chunkIndex = chunkIndex
    }

    /// Convert to PersonaChunkMetadata
    func toChunkMetadata() -> PersonaChunkMetadata {
        PersonaChunkMetadata(
            text: text,
            startTimestamp: startTimestamp.map { Date(timeIntervalSince1970: TimeInterval($0)) },
            endTimestamp: endTimestamp.map { Date(timeIntervalSince1970: TimeInterval($0)) },
            sectionHierarchy: sectionHierarchy,
            messageCount: messageCount,
            tokenCount: tokenCount,
            chunkIndex: chunkIndex
        )
    }
}

// MARK: - Chunks Container

/// Container for chunks array (chunks.json)
@available(iOS 18.0, *)
struct ChunksExportContainer: Codable {
    let chunks: [ChunkExportData]
}

// MARK: - Import Result

/// Result of a persona import operation
@available(iOS 18.0, *)
struct PersonaImportResult {
    /// The imported persona ID
    let personaId: Int64

    /// Whether a new name was generated due to collision
    let wasRenamed: Bool

    /// The original name from the package (if different)
    let originalName: String?

    /// The final display name
    let displayName: String
}

// MARK: - Chunk with Embedding

/// Chunk data with its embedding vector (for export/import)
@available(iOS 18.0, *)
struct ChunkWithEmbedding {
    let chunk: PersonaChunkMetadata
    let embedding: [Float]
}
