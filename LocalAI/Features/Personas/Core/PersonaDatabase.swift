//
//  PersonaDatabase.swift
//  PersonaBuilder Integration
//
//  Database operations for personas - wraps RAGDatabase for persona-specific queries
//

import Foundation
import SQLiteVec

@available(iOS 18.0, *)
class PersonaDatabase {
    private let ragDatabase: RAGDatabase
    private let embeddingDimension = 384

    init(ragDatabase: RAGDatabase) {
        self.ragDatabase = ragDatabase
        LogtailLogger.shared.debug("🗄️ PersonaDatabase initialized", category: "persona.db")
    }

    // MARK: - Helper Methods

    /// Extract Int64 from row (handles both Int and Int64)
    private func getInt64(_ row: [String: Any], key: String) -> Int64? {
        let value = row[key]

        if let v = value as? Int64 { return v }
        if let v = value as? Int { return Int64(v) }
        if let v = value as? Int32 { return Int64(v) }
        if let v = value as? Double { return Int64(v) }
        if let v = value as? Float { return Int64(v) }
        if let v = value as? NSNumber { return v.int64Value }

        return nil
    }

    /// Get database instance from RAGDatabase
    private func getDatabase() throws -> Database {
        // Use reflection to access private db property
        let mirror = Mirror(reflecting: ragDatabase)
        guard let db = mirror.children.first(where: { $0.label == "db" })?.value as? Database else {
            throw RAGDatabaseError.notInitialized
        }
        return db
    }

    // MARK: - Persona CRUD Operations

    /// Generate a unique persona name by appending a number if needed
    func generateUniqueName(baseName: String) async throws -> String {
        let db = try getDatabase()

        // First, check if the base name is available
        let escapedBaseName = baseName.replacingOccurrences(of: "'", with: "''")
        let checkQuery = "SELECT COUNT(*) as count FROM personas WHERE name = '\(escapedBaseName)'"
        let result = try await db.query(checkQuery)

        if let row = result.first,
           let count = getInt64(row, key: "count"),
           count == 0 {
            // Base name is available
            return baseName
        }

        // Base name exists, try appending numbers
        var index = 2
        while index < 1000 { // Safety limit
            let candidateName = "\(baseName) \(index)"
            let escapedCandidate = candidateName.replacingOccurrences(of: "'", with: "''")
            let checkQuery = "SELECT COUNT(*) as count FROM personas WHERE name = '\(escapedCandidate)'"
            let result = try await db.query(checkQuery)

            if let row = result.first,
               let count = getInt64(row, key: "count"),
               count == 0 {
                LogtailLogger.shared.info("📝 Generated unique name: '\(candidateName)' (base: '\(baseName)')", category: "persona.db")
                return candidateName
            }

            index += 1
        }

        // Fallback: use UUID suffix if we somehow hit 1000 duplicates
        let uniqueName = "\(baseName) \(UUID().uuidString.prefix(8))"
        LogtailLogger.shared.warning("⚠️ Using UUID suffix for unique name: '\(uniqueName)'", category: "persona.db")
        return uniqueName
    }

    /// Create a new persona
    func createPersona(
        name: String,
        displayName: String,
        sourceType: SourceType,
        sourceFormat: SourceFormat,
        sourcePath: String,
        messageCount: Int,
        chunkCount: Int,
        bio: String?,
        speakingStyle: String?,
        systemPrompt: String?
    ) async throws -> Int64 {
        let db = try getDatabase()

        LogtailLogger.shared.info("📝 Creating persona: \(displayName)", category: "persona.db")

        // WORKAROUND: SQLiteVec bug - use literal values with escaping
        let escapedName = name.replacingOccurrences(of: "'", with: "''")
        let escapedDisplayName = displayName.replacingOccurrences(of: "'", with: "''")
        let escapedSourcePath = sourcePath.replacingOccurrences(of: "'", with: "''")
        let escapedBio = bio?.replacingOccurrences(of: "'", with: "''")
        let escapedSpeakingStyle = speakingStyle?.replacingOccurrences(of: "'", with: "''")
        let escapedSystemPrompt = systemPrompt?.replacingOccurrences(of: "'", with: "''")

        // WORKAROUND: SQLiteVec crashes on NULL values when reading - use empty strings instead
        let bioValue = "'\(escapedBio ?? "")'"
        let speakingStyleValue = "'\(escapedSpeakingStyle ?? "")'"
        let systemPromptValue = "'\(escapedSystemPrompt ?? "")'"

        let indexedDate = Int(Date().timeIntervalSince1970)
        let createdDate = Int(Date().timeIntervalSince1970)

        try await db.execute("""
            INSERT INTO personas (
                name, display_name, source_type, source_format, source_path,
                message_count, chunk_count, indexed_date, bio, speaking_style,
                system_prompt, created_date
            )
            VALUES (
                '\(escapedName)', '\(escapedDisplayName)', '\(sourceType.rawValue)',
                '\(sourceFormat.rawValue)', '\(escapedSourcePath)', \(messageCount),
                \(chunkCount), \(indexedDate), \(bioValue), \(speakingStyleValue),
                \(systemPromptValue), \(createdDate)
            )
        """)

        let result = try await db.query("SELECT last_insert_rowid() as id")
        guard let row = result.first,
              let personaId = getInt64(row, key: "id") else {
            throw RAGDatabaseError.insertFailed("Failed to get persona ID")
        }

        LogtailLogger.shared.info("✅ Created persona ID: \(personaId)", category: "persona.db")
        return personaId
    }

    /// Get all personas
    func getAllPersonas() async throws -> [StoredPersona] {
        let db = try getDatabase()

        LogtailLogger.shared.debug("📋 Fetching all personas...", category: "persona.db")

        let rows = try await db.query("""
            SELECT id, name, display_name, source_type, source_format, source_path,
                   message_count, chunk_count, indexed_date, bio, speaking_style,
                   system_prompt, created_date
            FROM personas
            ORDER BY created_date DESC
        """)

        LogtailLogger.shared.debug("   Found \(rows.count) personas", category: "persona.db")

        return rows.compactMap { row in
            guard let id = getInt64(row, key: "id"),
                  let name = row["name"] as? String,
                  let displayName = row["display_name"] as? String,
                  let sourceTypeRaw = row["source_type"] as? String,
                  let sourceFormatRaw = row["source_format"] as? String,
                  let sourcePath = row["source_path"] as? String,
                  let messageCount = getInt64(row, key: "message_count"),
                  let chunkCount = getInt64(row, key: "chunk_count"),
                  let indexedTimestamp = getInt64(row, key: "indexed_date"),
                  let createdTimestamp = getInt64(row, key: "created_date"),
                  let sourceType = SourceType(rawValue: sourceTypeRaw),
                  let sourceFormat = SourceFormat(rawValue: sourceFormatRaw) else {
                return nil
            }

            let bio = row["bio"] as? String
            let speakingStyle = row["speaking_style"] as? String
            let systemPrompt = row["system_prompt"] as? String

            return StoredPersona(
                id: id,
                name: name,
                displayName: displayName,
                sourceType: sourceType,
                sourceFormat: sourceFormat,
                sourcePath: sourcePath,
                messageCount: Int(messageCount),
                chunkCount: Int(chunkCount),
                indexedDate: Date(timeIntervalSince1970: TimeInterval(indexedTimestamp)),
                bio: bio,
                speakingStyle: speakingStyle,
                systemPrompt: systemPrompt,
                createdDate: Date(timeIntervalSince1970: TimeInterval(createdTimestamp))
            )
        }
    }

    /// Get a single persona by ID
    func getPersona(id: Int64) async throws -> StoredPersona? {
        let db = try getDatabase()

        let rows = try await db.query("""
            SELECT id, name, display_name, source_type, source_format, source_path,
                   message_count, chunk_count, indexed_date, bio, speaking_style,
                   system_prompt, created_date
            FROM personas
            WHERE id = \(id)
        """)

        guard let row = rows.first else { return nil }

        guard let id = getInt64(row, key: "id"),
              let name = row["name"] as? String,
              let displayName = row["display_name"] as? String,
              let sourceTypeRaw = row["source_type"] as? String,
              let sourceFormatRaw = row["source_format"] as? String,
              let sourcePath = row["source_path"] as? String,
              let messageCount = getInt64(row, key: "message_count"),
              let chunkCount = getInt64(row, key: "chunk_count"),
              let indexedTimestamp = getInt64(row, key: "indexed_date"),
              let createdTimestamp = getInt64(row, key: "created_date"),
              let sourceType = SourceType(rawValue: sourceTypeRaw),
              let sourceFormat = SourceFormat(rawValue: sourceFormatRaw) else {
            return nil
        }

        let bio = row["bio"] as? String
        let speakingStyle = row["speaking_style"] as? String
        let systemPrompt = row["system_prompt"] as? String

        return StoredPersona(
            id: id,
            name: name,
            displayName: displayName,
            sourceType: sourceType,
            sourceFormat: sourceFormat,
            sourcePath: sourcePath,
            messageCount: Int(messageCount),
            chunkCount: Int(chunkCount),
            indexedDate: Date(timeIntervalSince1970: TimeInterval(indexedTimestamp)),
            bio: bio,
            speakingStyle: speakingStyle,
            systemPrompt: systemPrompt,
            createdDate: Date(timeIntervalSince1970: TimeInterval(createdTimestamp))
        )
    }

    /// Delete a persona and all its chunks
    func deletePersona(id: Int64) async throws {
        let db = try getDatabase()

        print("🗑️ [PersonaDatabase] Deleting persona ID: \(id)")

        // WORKAROUND: SQLiteVec bug - use literal values for DELETE

        // Get chunk IDs before deletion
        let chunkRows = try await db.query("SELECT id FROM persona_chunks WHERE persona_id = \(id)")
        let chunkIds = chunkRows.compactMap { getInt64($0, key: "id") }

        print("   Found \(chunkIds.count) chunks to delete")

        // Delete embeddings from persona-specific vec0 table
        for (index, chunkId) in chunkIds.enumerated() {
            try await db.execute("DELETE FROM persona_chunk_embeddings WHERE rowid = \(chunkId)")

            if (index + 1) % 50 == 0 || index + 1 == chunkIds.count {
                print("   Deleted \(index + 1)/\(chunkIds.count) embeddings")
            }
        }

        // Delete chunks
        try await db.execute("DELETE FROM persona_chunks WHERE persona_id = \(id)")
        print("   Deleted chunks from persona_chunks table")

        // Delete persona
        try await db.execute("DELETE FROM personas WHERE id = \(id)")
        print("   Deleted persona record")

        // Verify deletion
        let verifyPersona = try await db.query("SELECT COUNT(*) as count FROM personas WHERE id = \(id)")
        let personaCount = verifyPersona.first.flatMap { getInt64($0, key: "count") } ?? -1

        if personaCount == 0 {
            print("✅ [PersonaDatabase] Persona \(id) successfully deleted")
        } else {
            print("⚠️ [PersonaDatabase] Warning: Persona \(id) may not have been fully deleted")
            throw RAGDatabaseError.queryFailed("Persona deletion failed")
        }
    }

    /// Rename a persona
    func renamePersona(id: Int64, newName: String, newDisplayName: String) async throws {
        let db = try getDatabase()

        print("✏️ [PersonaDatabase] Renaming persona ID: \(id) to '\(newDisplayName)'")

        // WORKAROUND: SQLiteVec bug - use literal values for UPDATE
        // Escape single quotes in names
        let escapedName = newName.replacingOccurrences(of: "'", with: "''")
        let escapedDisplayName = newDisplayName.replacingOccurrences(of: "'", with: "''")

        try await db.execute("""
            UPDATE personas
            SET name = '\(escapedName)', display_name = '\(escapedDisplayName)'
            WHERE id = \(id)
        """)

        print("✅ [PersonaDatabase] Persona \(id) renamed to '\(newDisplayName)'")
    }

    // MARK: - Chunk Storage

    /// Store persona chunks with embeddings
    func storePersonaChunks(
        personaId: Int64,
        chunks: [PersonaChunkMetadata],
        embeddings: [[Float]]
    ) async throws {
        let db = try getDatabase()

        guard chunks.count == embeddings.count else {
            throw RAGDatabaseError.insertFailed("Chunk count doesn't match embedding count")
        }

        print("📥 [PersonaDatabase] Storing \(chunks.count) chunks for persona \(personaId)")

        for (index, chunk) in chunks.enumerated() {
            let embedding = embeddings[index]

            guard embedding.count == embeddingDimension else {
                throw RAGDatabaseError.invalidEmbeddingDimension
            }

            // Prepare timestamp values
            let startTimestampValue = chunk.startTimestamp.map { String(Int($0.timeIntervalSince1970)) } ?? "NULL"
            let endTimestampValue = chunk.endTimestamp.map { String(Int($0.timeIntervalSince1970)) } ?? "NULL"

            // Prepare section hierarchy JSON (if exists)
            let sectionHierarchyValue: String
            if let sections = chunk.sectionHierarchy, !sections.isEmpty {
                let jsonData = try JSONEncoder().encode(sections)
                if let jsonString = String(data: jsonData, encoding: .utf8) {
                    let escapedJson = jsonString.replacingOccurrences(of: "'", with: "''")
                    sectionHierarchyValue = "'\(escapedJson)'"
                } else {
                    sectionHierarchyValue = "NULL"
                }
            } else {
                sectionHierarchyValue = "NULL"
            }

            // Convert embedding to blob data
            let embeddingData = embedding.withUnsafeBytes { Data($0) }

            // Insert chunk with embedding blob (text uses parameter to avoid escaping issues)
            try await db.execute("""
                INSERT INTO persona_chunks (
                    persona_id, text, start_timestamp, end_timestamp,
                    section_hierarchy, message_count, token_count, chunk_index, embedding_blob
                )
                VALUES (
                    \(personaId), ?, \(startTimestampValue), \(endTimestampValue),
                    \(sectionHierarchyValue), \(chunk.messageCount), \(chunk.tokenCount), \(chunk.chunkIndex), ?
                )
            """, params: [chunk.text, embeddingData])

            // Get chunk ID
            let chunkResult = try await db.query("SELECT last_insert_rowid() as id")
            guard let chunkRow = chunkResult.first,
                  let chunkId = getInt64(chunkRow, key: "id") else {
                throw RAGDatabaseError.insertFailed("Failed to get chunk ID")
            }

            // Insert embedding into persona-specific vec0 table (for similarity search)
            try await db.execute("""
                INSERT OR REPLACE INTO persona_chunk_embeddings (rowid, embedding)
                VALUES (?, ?)
            """, params: [chunkId, embedding])

            // Log progress
            if (index + 1) % 50 == 0 || index + 1 == chunks.count {
                print("   Stored \(index + 1)/\(chunks.count) chunks")
            }
        }

        // Update persona's chunk count
        try await db.execute("""
            UPDATE personas
            SET chunk_count = \(chunks.count)
            WHERE id = \(personaId)
        """)

        print("✅ [PersonaDatabase] Stored \(chunks.count) chunks for persona \(personaId)")
    }

    // MARK: - Hybrid Search (Vector + Keyword)

    /// Search persona chunks using hybrid vector + keyword search
    func searchPersona(
        personaId: Int64,
        queryEmbedding: [Float],
        keywords: [String],
        topK: Int
    ) async throws -> [PersonaSearchResult] {
        let db = try getDatabase()

        guard queryEmbedding.count == embeddingDimension else {
            throw RAGDatabaseError.invalidEmbeddingDimension
        }

        LogtailLogger.shared.info("🔍 Hybrid search for persona \(personaId) - keywords: [\(keywords.joined(separator: ", "))] topK: \(topK)", category: "persona.db")

        // Step 1: Vector search (get more results than needed for potential keyword filtering)
        // Since personas now have their own database, we don't need excessive results
        let vectorTopK = min(topK * 4, 100) // Get 4x results for filtering

        let vectorQuery = """
            SELECT
                pc.id, pc.persona_id, pc.text, pc.start_timestamp, pc.end_timestamp,
                pc.section_hierarchy, pc.message_count, pc.token_count, pc.chunk_index,
                v.distance
            FROM persona_chunk_embeddings v
            JOIN persona_chunks pc ON pc.id = v.rowid
            WHERE v.embedding MATCH ?
              AND k = ?
              AND pc.persona_id = \(personaId)
            ORDER BY v.distance
        """

        let vectorRows = try await db.query(vectorQuery, params: [queryEmbedding, vectorTopK])

        LogtailLogger.shared.debug("   Vector search returned \(vectorRows.count) results", category: "persona.db")

        // Step 2: Parse results and apply keyword filtering
        var results: [PersonaSearchResult] = []
        var rawDistances: [Float] = []  // Track raw vec0 distances for logging

        for row in vectorRows {
            guard let chunkId = getInt64(row, key: "id"),
                  let text = row["text"] as? String,
                  let messageCount = getInt64(row, key: "message_count"),
                  let tokenCount = getInt64(row, key: "token_count"),
                  let chunkIndex = getInt64(row, key: "chunk_index") else {
                continue
            }

            // Extract distance
            let distance: Float
            if let floatVal = row["distance"] as? Float {
                distance = floatVal
            } else if let doubleVal = row["distance"] as? Double {
                distance = Float(doubleVal)
            } else {
                continue
            }

            // Parse timestamps
            let startTimestamp = getInt64(row, key: "start_timestamp").map {
                Date(timeIntervalSince1970: TimeInterval($0))
            }
            let endTimestamp = getInt64(row, key: "end_timestamp").map {
                Date(timeIntervalSince1970: TimeInterval($0))
            }

            // Parse section hierarchy
            var sectionHierarchy: [String]?
            if let sectionJson = row["section_hierarchy"] as? String {
                sectionHierarchy = try? JSONDecoder().decode([String].self, from: sectionJson.data(using: .utf8) ?? Data())
            }

            // Don't filter by keywords - just use vector similarity
            // Keywords will be used for ranking (see sorting step below)

            let chunk = PersonaChunkMetadata(
                text: text,
                startTimestamp: startTimestamp,
                endTimestamp: endTimestamp,
                sectionHierarchy: sectionHierarchy,
                messageCount: Int(messageCount),
                tokenCount: Int(tokenCount),
                chunkIndex: Int(chunkIndex)
            )

            // Convert L2 distance to similarity: 1/(1+d) gives range (0, 1] where 1 = identical
            let similarity = Double(1.0 / (1.0 + distance))

            results.append(PersonaSearchResult(
                chunk: chunk,
                similarity: similarity,
                dateRange: chunk.dateRangeOrSection
            ))
            rawDistances.append(distance)  // Store raw vec0 L2 distance
        }

        // Log all vector results before sorting/filtering
        LogtailLogger.shared.debug("   📊 All \(results.count) vector results (before keyword ranking):", category: "persona.db")
        for (index, result) in results.enumerated() {
            let keywordMatches = keywords.filter { result.chunk.text.lowercased().contains($0) }
            let preview = String(result.chunk.text.prefix(80)).replacingOccurrences(of: "\n", with: " ")
            let rawDist = index < rawDistances.count ? rawDistances[index] : 0
            LogtailLogger.shared.debug("      [\(index + 1)] L2=\(String(format: "%.3f", rawDist)) | sim=\(Int(result.similarity * 100))% | kw=\(keywordMatches) | \(preview)...", category: "persona.db")
        }

        // Step 3: Sort by keyword match count (for results with keywords), then similarity
        if !keywords.isEmpty {
            results.sort { lhs, rhs in
                let lhsMatches = keywords.filter { lhs.chunk.text.lowercased().contains($0) }.count
                let rhsMatches = keywords.filter { rhs.chunk.text.lowercased().contains($0) }.count

                if lhsMatches != rhsMatches {
                    return lhsMatches > rhsMatches // More matches first
                }
                return lhs.similarity > rhs.similarity // Then by similarity
            }
        }

        // Step 4: Return top K
        let finalResults = Array(results.prefix(topK))

        LogtailLogger.shared.info("✅ Returning \(finalResults.count) results (sorted by keyword matches, then similarity)", category: "persona.db")

        return finalResults
    }

    // MARK: - Export Support

    /// Get all chunks with their embeddings for a persona (for export)
    /// Embeddings are stored in embedding_blob column as binary Float32 data
    func getPersonaChunksWithEmbeddings(personaId: Int64) async throws -> [ChunkWithEmbedding] {
        let db = try getDatabase()

        print("📤 [PersonaDatabase] Fetching chunks with embeddings for persona \(personaId)")

        // Get all chunks with their embedding blobs
        let chunksQuery = """
            SELECT id, text, start_timestamp, end_timestamp,
                   section_hierarchy, message_count, token_count, chunk_index, embedding_blob
            FROM persona_chunks
            WHERE persona_id = \(personaId)
            ORDER BY chunk_index
        """

        let chunkRows = try await db.query(chunksQuery)
        print("   Found \(chunkRows.count) chunks")

        var results: [ChunkWithEmbedding] = []

        for (index, row) in chunkRows.enumerated() {
            guard let text = row["text"] as? String,
                  let messageCount = getInt64(row, key: "message_count"),
                  let tokenCount = getInt64(row, key: "token_count"),
                  let chunkIndex = getInt64(row, key: "chunk_index") else {
                continue
            }

            // Parse timestamps
            let startTimestamp = getInt64(row, key: "start_timestamp").map {
                Date(timeIntervalSince1970: TimeInterval($0))
            }
            let endTimestamp = getInt64(row, key: "end_timestamp").map {
                Date(timeIntervalSince1970: TimeInterval($0))
            }

            // Parse section hierarchy
            var sectionHierarchy: [String]?
            if let sectionJson = row["section_hierarchy"] as? String, !sectionJson.isEmpty {
                sectionHierarchy = try? JSONDecoder().decode([String].self, from: sectionJson.data(using: .utf8) ?? Data())
            }

            // Parse embedding from blob
            guard let embeddingData = row["embedding_blob"] as? Data,
                  embeddingData.count == embeddingDimension * MemoryLayout<Float>.size else {
                print("⚠️ [PersonaDatabase] Skipping chunk at index \(chunkIndex) with missing/invalid embedding blob")
                continue
            }

            let embedding: [Float] = embeddingData.withUnsafeBytes { ptr in
                Array(ptr.bindMemory(to: Float.self))
            }

            let chunk = PersonaChunkMetadata(
                text: text,
                startTimestamp: startTimestamp,
                endTimestamp: endTimestamp,
                sectionHierarchy: sectionHierarchy,
                messageCount: Int(messageCount),
                tokenCount: Int(tokenCount),
                chunkIndex: Int(chunkIndex)
            )

            results.append(ChunkWithEmbedding(chunk: chunk, embedding: embedding))

            // Log progress every 100 chunks
            if (index + 1) % 100 == 0 || index + 1 == chunkRows.count {
                print("   Processed \(index + 1)/\(chunkRows.count) chunks")
            }
        }

        print("✅ [PersonaDatabase] Fetched \(results.count) chunks with embeddings")
        return results
    }

    // MARK: - Keyword Extraction

    /// Extract keywords from query text (filters stopwords)
    func extractKeywords(from text: String) -> [String] {
        let stopWords: Set<String> = [
            "a", "an", "the", "is", "are", "was", "were", "be", "been", "being",
            "have", "has", "had", "do", "does", "did", "will", "would", "could", "should",
            "may", "might", "must", "can", "shall",
            "i", "you", "he", "she", "it", "we", "they", "me", "him", "her", "us", "them",
            "my", "your", "his", "her", "its", "our", "their",
            "this", "that", "these", "those",
            "what", "which", "who", "when", "where", "why", "how",
            "all", "each", "every", "both", "few", "more", "most", "some", "any",
            "and", "but", "or", "nor", "so", "for", "yet",
            "in", "on", "at", "to", "from", "by", "with", "about", "against", "between", "into", "through", "during", "before", "after", "above", "below", "up", "down", "out", "off", "over", "under"
        ]

        return text.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count >= 2 && !stopWords.contains($0) }
    }
}
