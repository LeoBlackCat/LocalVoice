//
//  RAGDatabase.swift
//  Vector database for RAG using SQLite + sqlite-vec
//
//  Stores document chunks with embeddings for similarity search
//

import Foundation
import SQLiteVec

// MARK: - RAG Database

@available(iOS 18.0, *)
class RAGDatabase {
    private var db: Database?
    private let embeddingDimension = 384
    private var dbPath: String?  // Store path for reinitialization

    init() {}

    // MARK: - Database Recovery

    /// Attempt to recover database connection if it becomes nil
    private func ensureDatabase() throws -> Database {
        if let db = db {
            return db
        }

        // Database is nil - attempt recovery
        print("⚠️ [RAGDatabase] Database connection is nil, attempting recovery...")

        guard let path = dbPath else {
            print("❌ [RAGDatabase] Cannot recover - no database path stored")
            throw RAGDatabaseError.notInitialized
        }

        do {
            db = try Database(.uri(path))
            print("✅ [RAGDatabase] Database connection recovered")
            return db!
        } catch {
            print("❌ [RAGDatabase] Failed to recover database connection: \(error)")
            throw RAGDatabaseError.notInitialized
        }
    }

    // Helper: Extract Int64 from row (handles both Int and Int64)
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

    // MARK: - Initialization

    /// Initialize database (creates tables if needed)
    func initialize() async throws {
        print("📊 [RAGDatabase] Initializing database...")

        // Initialize sqlite-vec
        try SQLiteVec.initialize()

        // Get database path
        let path = try getDatabasePath()
        self.dbPath = path
        print("   Database path: \(path)")

        // Open database
        db = try Database(.uri(path))

        // Create schema
        try await createSchema()

        // Check database consistency
        let docCount = try await db?.query("SELECT COUNT(*) as count FROM documents")
        let chunkCount = try await db?.query("SELECT COUNT(*) as count FROM chunks")
        let embCount = try await db?.query("SELECT COUNT(*) as count FROM chunk_embeddings")

        let docs = docCount?.first.flatMap { getInt64($0, key: "count") } ?? 0
        let chunks = chunkCount?.first.flatMap { getInt64($0, key: "count") } ?? 0
        let embeddings = embCount?.first.flatMap { getInt64($0, key: "count") } ?? 0

        print("   Current state: \(docs) documents, \(chunks) chunks, \(embeddings) embeddings")

        if docs > 0 && chunks == 0 {
            print("⚠️ [RAGDatabase] WARNING: Database has documents but no chunks - possible corruption!")
            print("   This usually means transactions were not committed properly.")
            print("   Consider clearing orphaned documents.")
        }

        print("✅ [RAGDatabase] Database initialized")
    }

    private func getDatabasePath() throws -> String {
        guard let documentsDir = FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        ).first else {
            throw RAGDatabaseError.queryFailed("Cannot access documents directory")
        }

        let dbURL = documentsDir.appendingPathComponent("rag_vectors.db")

        // Copy EMPTY database on first launch (demo content is added on-demand via merge)
        if !FileManager.default.fileExists(atPath: dbURL.path) {
            if let emptyDBPath = Bundle.main.path(forResource: "rag_empty", ofType: "db") {
                do {
                    try FileManager.default.copyItem(atPath: emptyDBPath, toPath: dbURL.path)
                    print("✅ [RAGDatabase] Copied empty database to Documents")
                } catch {
                    print("⚠️ [RAGDatabase] Failed to copy empty database: \(error)")
                    // Will create schema from scratch
                }
            }
        }

        return dbURL.path
    }

    private func createSchema() async throws {
        guard let db = db else {
            throw RAGDatabaseError.notInitialized
        }

        // Folders table
        try await db.execute("""
            CREATE TABLE IF NOT EXISTS folders (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                name TEXT NOT NULL UNIQUE,
                color TEXT,
                icon TEXT,
                summary TEXT,
                summary_date INTEGER,
                created_date INTEGER NOT NULL
            )
        """)

        // PDF Explanations table (generated summaries with audio)
        try await db.execute("""
            CREATE TABLE IF NOT EXISTS pdf_explanations (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                document_id INTEGER NOT NULL,
                document_name TEXT NOT NULL,
                explanation_text TEXT NOT NULL,
                audio_file_path TEXT NOT NULL,
                audio_duration REAL NOT NULL,
                voice_id TEXT NOT NULL,
                created_date INTEGER NOT NULL,
                FOREIGN KEY (document_id) REFERENCES documents(id) ON DELETE CASCADE
            )
        """)

        // Personas table (for PersonaBuilder integration)
        try await db.execute("""
            CREATE TABLE IF NOT EXISTS personas (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                name TEXT NOT NULL UNIQUE,
                display_name TEXT NOT NULL,
                source_type TEXT NOT NULL,
                source_format TEXT NOT NULL,
                source_path TEXT NOT NULL,
                message_count INTEGER NOT NULL,
                chunk_count INTEGER NOT NULL,
                indexed_date INTEGER NOT NULL,
                bio TEXT,
                speaking_style TEXT,
                system_prompt TEXT,
                created_date INTEGER NOT NULL
            )
        """)

        // Persona chunks table (conversational/book chunks)
        try await db.execute("""
            CREATE TABLE IF NOT EXISTS persona_chunks (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                persona_id INTEGER NOT NULL,
                text TEXT NOT NULL,
                start_timestamp INTEGER,
                end_timestamp INTEGER,
                section_hierarchy TEXT,
                message_count INTEGER NOT NULL,
                token_count INTEGER NOT NULL,
                chunk_index INTEGER NOT NULL,
                FOREIGN KEY (persona_id) REFERENCES personas(id) ON DELETE CASCADE
            )
        """)

        // Documents table
        try await db.execute("""
            CREATE TABLE IF NOT EXISTS documents (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                filename TEXT NOT NULL,
                file_path TEXT NOT NULL,
                indexed_date INTEGER NOT NULL,
                chunk_count INTEGER NOT NULL,
                total_tokens INTEGER NOT NULL,
                chunker_strategy TEXT NOT NULL,
                embedding_method TEXT NOT NULL,
                title TEXT,
                summary TEXT,
                summary_date INTEGER,
                folder_id INTEGER,
                FOREIGN KEY (folder_id) REFERENCES folders(id) ON DELETE SET NULL
            )
        """)

        // Chunks table (without embeddings)
        try await db.execute("""
            CREATE TABLE IF NOT EXISTS chunks (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                document_id INTEGER NOT NULL,
                text TEXT NOT NULL,
                page_start INTEGER,
                page_end INTEGER,
                char_start INTEGER NOT NULL,
                char_end INTEGER NOT NULL,
                token_count INTEGER NOT NULL,
                chunk_index INTEGER NOT NULL,
                FOREIGN KEY (document_id) REFERENCES documents(id) ON DELETE CASCADE
            )
        """)

        // Vector table for RAG document embeddings (sqlite-vec virtual table)
        try await db.execute("""
            CREATE VIRTUAL TABLE IF NOT EXISTS chunk_embeddings
            USING vec0(
                embedding float[\(embeddingDimension)]
            )
        """)

        // Vector table for persona embeddings (separate to avoid ID collisions with RAG chunks)
        try await db.execute("""
            CREATE VIRTUAL TABLE IF NOT EXISTS persona_chunk_embeddings
            USING vec0(
                embedding float[\(embeddingDimension)]
            )
        """)

        // Indexes for faster queries
        try await db.execute("""
            CREATE INDEX IF NOT EXISTS idx_chunks_document
            ON chunks(document_id)
        """)

        try await db.execute("""
            CREATE INDEX IF NOT EXISTS idx_documents_folder
            ON documents(folder_id)
        """)

        try await db.execute("""
            CREATE INDEX IF NOT EXISTS idx_persona_chunks_persona
            ON persona_chunks(persona_id)
        """)

        print("✅ [RAGDatabase] Schema created")
    }

    // MARK: - Document Management

    /// Insert a document with its chunks and embeddings
    func indexDocument(
        filename: String,
        filePath: String,
        chunks: [DocumentChunkMetadata],
        embeddings: [[Float]],
        chunkerStrategy: String,
        embeddingMethod: String,
        title: String? = nil,
        summary: String? = nil,
        folderId: Int64? = nil
    ) async throws -> Int64 {
        guard let db = db else {
            throw RAGDatabaseError.notInitialized
        }

        guard chunks.count == embeddings.count else {
            throw RAGDatabaseError.insertFailed("Chunk count doesn't match embedding count")
        }

        print("📥 [RAGDatabase] Indexing document: \(filename)")
        print("   Chunks: \(chunks.count)")
        print("   Strategy: \(chunkerStrategy)")
        print("   Method: \(embeddingMethod)")
        print("   Folder ID: \(folderId?.description ?? "nil (uncategorized)")")

        // Calculate total tokens
        let totalTokens = chunks.map { $0.estimatedTokens }.reduce(0, +)

        // WORKAROUND: SQLiteVec has transaction bugs, use autocommit mode
        do {
            // 1. Check if document already exists (by filename)
            let existingDocs = try await db.query("""
                SELECT id FROM documents WHERE filename = ?
            """, params: [filename])

            if let existingRow = existingDocs.first,
               let existingId = getInt64(existingRow, key: "id") {
                print("⚠️ [RAGDatabase] Document '\(filename)' already exists with ID \(existingId), deleting old version...")

                // WORKAROUND: SQLiteVec has a bug with parameterized DELETE statements
                // They silently fail even though execute() returns success
                // Must use literal values instead (safe since existingId is Int64)

                // First delete associated chunks
                let chunksToDelete = try await db.query("""
                    SELECT id FROM chunks WHERE document_id = \(existingId)
                """)

                // Delete embeddings for those chunks
                for chunkRow in chunksToDelete {
                    if let chunkId = getInt64(chunkRow, key: "id") {
                        try await db.execute("DELETE FROM chunk_embeddings WHERE rowid = \(chunkId)")
                    }
                }

                // Delete chunks
                try await db.execute("DELETE FROM chunks WHERE document_id = \(existingId)")

                // Delete document
                try await db.execute("DELETE FROM documents WHERE id = \(existingId)")

                // Verify deletion worked
                let check = try await db.query("SELECT COUNT(*) as count FROM documents WHERE id = \(existingId)")
                let stillExists = check.first.flatMap { getInt64($0, key: "count") } ?? 0
                if stillExists > 0 {
                    throw RAGDatabaseError.insertFailed("Failed to delete existing document (SQLiteVec bug)")
                }
                print("   ✓ Old version deleted successfully")
            }

            // 2. Insert document
            let summaryDate = summary != nil ? Int(Date().timeIntervalSince1970) : nil
            let indexedDate = Int(Date().timeIntervalSince1970)

            print("📝 [RAGDatabase] Inserting document with folder_id: \(folderId?.description ?? "NULL")")

            // ⚠️ SQLiteVec Bug: Parameters are silently ignored in INSERT/UPDATE/DELETE
            // Must use literal values instead
            let escapedFilename = filename.replacingOccurrences(of: "'", with: "''")
            let escapedFilePath = filePath.replacingOccurrences(of: "'", with: "''")
            let escapedStrategy = chunkerStrategy.replacingOccurrences(of: "'", with: "''")
            let escapedMethod = embeddingMethod.replacingOccurrences(of: "'", with: "''")
            let escapedTitle = title?.replacingOccurrences(of: "'", with: "''")
            let escapedSummary = summary?.replacingOccurrences(of: "'", with: "''")

            let titleValue = escapedTitle != nil ? "'\(escapedTitle!)'" : "NULL"
            let summaryValue = escapedSummary != nil ? "'\(escapedSummary!)'" : "NULL"
            let summaryDateValue = summaryDate != nil ? "\(summaryDate!)" : "NULL"
            let folderIdValue = folderId != nil ? "\(folderId!)" : "NULL"

            try await db.execute("""
                INSERT INTO documents (filename, file_path, indexed_date, chunk_count, total_tokens, chunker_strategy, embedding_method, title, summary, summary_date, folder_id)
                VALUES ('\(escapedFilename)', '\(escapedFilePath)', \(indexedDate), \(chunks.count), \(totalTokens), '\(escapedStrategy)', '\(escapedMethod)', \(titleValue), \(summaryValue), \(summaryDateValue), \(folderIdValue))
            """)

        // Get inserted document ID
        let result = try await db.query("SELECT last_insert_rowid() as id")

        guard let row = result.first else {
            throw RAGDatabaseError.insertFailed("Failed to get document ID: no result")
        }

        // Try both Int64 and Int (SQLiteVec may return Int)
        let docId: Int64
        if let id64 = row["id"] as? Int64 {
            docId = id64
        } else if let id = row["id"] as? Int {
            docId = Int64(id)
        } else {
            print("❌ [RAGDatabase] ID type is neither Int64 nor Int: \(type(of: row["id"]))")
            throw RAGDatabaseError.insertFailed("Failed to get document ID: unexpected type")
        }

        // CRITICAL: Verify document actually exists (autocommit issue check)
        let docVerify = try await db.query("SELECT id, folder_id FROM documents WHERE id = \(docId)")
        if docVerify.isEmpty {
            print("❌ [RAGDatabase] CRITICAL: Document ID \(docId) doesn't exist after INSERT!")
            throw RAGDatabaseError.insertFailed("Document INSERT didn't persist")
        }

        // Check for orphaned chunks (from previous corrupted state)
        let orphanedChunks = try await db.query("""
            SELECT c.id, c.document_id
            FROM chunks c
            LEFT JOIN documents d ON d.id = c.document_id
            WHERE d.id IS NULL
        """)

        if !orphanedChunks.isEmpty {
            print("⚠️ [RAGDatabase] WARNING: Found \(orphanedChunks.count) orphaned chunks!")
            print("   Cleaning up orphaned chunks...")

            // Get all orphaned chunk IDs
            let orphanIds = orphanedChunks.compactMap { getInt64($0, key: "id") }

            // Delete them
            for orphanId in orphanIds {
                try await db.execute("DELETE FROM chunks WHERE id = \(orphanId)")
                try await db.execute("DELETE FROM chunk_embeddings WHERE rowid = \(orphanId)")
            }

            print("   ✓ Cleaned \(orphanIds.count) orphaned chunks")
        }

        // 2. Insert chunks and embeddings
        for (index, chunk) in chunks.enumerated() {
            let embedding = embeddings[index]

            guard embedding.count == embeddingDimension else {
                throw RAGDatabaseError.invalidEmbeddingDimension
            }

            do {
                // WORKAROUND: Try using literal values instead of params (SQLiteVec param bug?)
                let pageStartVal = chunk.pageStart.map { String($0) } ?? "NULL"
                let pageEndVal = chunk.pageEnd.map { String($0) } ?? "NULL"

                // Log first 5 chunks to verify page info
                if index < 5 {
                    print("   💾 Inserting chunk \(index): pageStart=\(chunk.pageStart?.description ?? "nil"), pageEnd=\(chunk.pageEnd?.description ?? "nil")")
                    print("      SQL values: page_start=\(pageStartVal), page_end=\(pageEndVal)")
                }

                try await db.execute("""
                    INSERT INTO chunks (document_id, text, page_start, page_end, char_start, char_end, token_count, chunk_index)
                    VALUES (\(docId), ?, \(pageStartVal), \(pageEndVal), \(chunk.charStart), \(chunk.charEnd), \(chunk.estimatedTokens), \(index))
                """, params: [chunk.text])
            } catch {
                print("❌ [RAGDatabase] Chunk insert failed at index \(index): \(error)")
                throw error
            }

            // Get chunk ID
            let chunkResult = try await db.query("SELECT last_insert_rowid() as id")
            guard let chunkRow = chunkResult.first else {
                throw RAGDatabaseError.insertFailed("Failed to get chunk ID: no result")
            }

            // Try both Int64 and Int (SQLiteVec may return Int)
            let chunkId: Int64
            if let id64 = chunkRow["id"] as? Int64 {
                chunkId = id64
            } else if let id = chunkRow["id"] as? Int {
                chunkId = Int64(id)
            } else {
                throw RAGDatabaseError.insertFailed("Failed to get chunk ID: unexpected type")
            }

            // WORKAROUND: Use INSERT OR REPLACE instead of DELETE + INSERT
            // SQLiteVec has bugs with DELETE statements, even with literal values
            do {
                try await db.execute("""
                    INSERT OR REPLACE INTO chunk_embeddings (rowid, embedding)
                    VALUES (?, ?)
                """, params: [chunkId, embedding])
            } catch {
                print("❌ [RAGDatabase] Embedding insert failed for chunk \(chunkId): \(error)")
                throw error
            }

            // Log progress every 100 chunks
            if (index + 1) % 100 == 0 || index + 1 == chunks.count {
                print("   Stored \(index + 1)/\(chunks.count) chunks")
            }
        }

        print("✅ [RAGDatabase] Document indexed with ID: \(docId)")

        return docId

        } catch {
            print("❌ [RAGDatabase] Indexing failed: \(error)")
            throw error
        }
    }

    /// Get all indexed documents
    func getAllDocuments() async throws -> [StoredDocument] {
        let db = try ensureDatabase()

        print("📋 [RAGDatabase] getAllDocuments: Starting query...")

        let rows = try await db.query("""
            SELECT d.id, d.filename, d.file_path, d.indexed_date, d.chunk_count, d.total_tokens,
                   d.chunker_strategy, d.embedding_method, d.title, d.summary, d.summary_date,
                   d.folder_id, f.name as folder_name
            FROM documents d
            LEFT JOIN folders f ON d.folder_id = f.id
            ORDER BY d.id ASC
        """)

        print("📋 [RAGDatabase] getAllDocuments query returned \(rows.count) rows")

        return rows.compactMap { row in
            guard let id = getInt64(row, key: "id"),
                  let filename = row["filename"] as? String,
                  let filePath = row["file_path"] as? String,
                  let indexedTimestamp = getInt64(row, key: "indexed_date"),
                  let chunkCount = getInt64(row, key: "chunk_count"),
                  let totalTokens = getInt64(row, key: "total_tokens"),
                  let chunkerStrategy = row["chunker_strategy"] as? String,
                  let embeddingMethod = row["embedding_method"] as? String else {
                return nil
            }

            let title = row["title"] as? String
            let summary = row["summary"] as? String
            let summaryDate = getInt64(row, key: "summary_date").map {
                Date(timeIntervalSince1970: TimeInterval($0))
            }
            let folderId = getInt64(row, key: "folder_id")
            let folderName = row["folder_name"] as? String

            return StoredDocument(
                id: id,
                filename: filename,
                filePath: filePath,
                indexedDate: Date(timeIntervalSince1970: TimeInterval(indexedTimestamp)),
                chunkCount: Int(chunkCount),
                totalTokens: Int(totalTokens),
                chunkerStrategy: chunkerStrategy,
                embeddingMethod: embeddingMethod,
                title: title,
                summary: summary,
                summaryDate: summaryDate,
                folderId: folderId,
                folderName: folderName
            )
        }
    }

    /// Clear all orphaned documents (documents with no chunks)
    func clearOrphanedDocuments() async throws {
        guard let db = db else {
            throw RAGDatabaseError.notInitialized
        }

        print("🧹 [RAGDatabase] Clearing orphaned documents...")

        // Check before
        let beforeCount = try await db.query("SELECT COUNT(*) as count FROM documents")
        let before = beforeCount.first.flatMap { getInt64($0, key: "count") } ?? 0
        print("   Documents before: \(before)")

        let orphans = try await db.query("""
            SELECT d.id, d.filename
            FROM documents d
            LEFT JOIN chunks c ON c.document_id = d.id
            WHERE c.id IS NULL
        """)

        print("   Found \(orphans.count) orphaned documents")

        if orphans.isEmpty {
            print("   No orphaned documents to clear")
            return
        }

        // Try WITHOUT transaction (autocommit mode) - SQLiteVec transaction bug workaround
        print("   Using autocommit mode (no transaction)")

        for orphan in orphans {
            if let id = getInt64(orphan, key: "id"),
               let filename = orphan["filename"] as? String {
                print("   Deleting orphan: \(filename) (ID: \(id))")
                // WORKAROUND: SQLiteVec has a bug with parameterized DELETE
                try await db.execute("DELETE FROM documents WHERE id = \(id)")

                // Verify immediate deletion
                let check = try await db.query("SELECT COUNT(*) as count FROM documents WHERE id = \(id)")
                let stillExists = check.first.flatMap { getInt64($0, key: "count") } ?? 0
                if stillExists > 0 {
                    print("      ❌ DELETE didn't work! Document \(id) still exists")
                } else {
                    print("      ✓ Deleted (autocommit)")
                }
            }
        }

        // Check after
        let afterCount = try await db.query("SELECT COUNT(*) as count FROM documents")
        let after = afterCount.first.flatMap { getInt64($0, key: "count") } ?? 0
        print("   Documents after: \(after)")

        if after == 0 {
            print("✅ [RAGDatabase] Successfully cleared \(orphans.count) orphaned documents (autocommit worked!)")
        } else {
            print("⚠️ [RAGDatabase] Still have \(after) documents - trying nuclear option...")

            // Nuclear option: DELETE ALL documents (since all are orphaned)
            try await db.execute("DELETE FROM documents")

            let finalCount = try await db.query("SELECT COUNT(*) as count FROM documents")
            let final = finalCount.first.flatMap { getInt64($0, key: "count") } ?? 0
            print("   After DELETE ALL: \(final) documents")

            if final > 0 {
                throw RAGDatabaseError.queryFailed("Cannot delete documents - SQLite corruption or lock issue")
            }
        }
    }

    /// Delete a document and all its chunks
    func deleteDocument(id: Int64) async throws {
        guard let db = db else {
            throw RAGDatabaseError.notInitialized
        }

        print("🗑️ [RAGDatabase] Deleting document ID: \(id)")

        // WORKAROUND: SQLiteVec has a bug with parameterized DELETE and transactions
        // Use autocommit mode with literal values instead

        // Verify document exists
        let docCheck = try await db.query("SELECT id, filename FROM documents WHERE id = \(id)")

        guard let docRow = docCheck.first else {
            print("⚠️ [RAGDatabase] Document ID \(id) not found")
            return // Document doesn't exist, nothing to delete
        }

        let filename = docRow["filename"] as? String ?? "unknown"
        print("   Deleting document: \(filename)")

        // Get chunk IDs before deletion (using literal value to avoid param bug)
        let chunkRows = try await db.query("SELECT id FROM chunks WHERE document_id = \(id)")

        let chunkIds = chunkRows.compactMap { getInt64($0, key: "id") }
        print("   Found \(chunkIds.count) chunks to delete")

        // Delete embeddings from vec0 table (literal values)
        for (index, chunkId) in chunkIds.enumerated() {
            try await db.execute("DELETE FROM chunk_embeddings WHERE rowid = \(chunkId)")

            if (index + 1) % 50 == 0 || index + 1 == chunkIds.count {
                print("   Deleted \(index + 1)/\(chunkIds.count) embeddings")
            }
        }

        // Delete chunks (literal value)
        try await db.execute("DELETE FROM chunks WHERE document_id = \(id)")
        print("   Deleted chunks from chunks table")

        // Delete document (literal value)
        try await db.execute("DELETE FROM documents WHERE id = \(id)")
        print("   Deleted document record")

        // Verify deletion (using literal value)
        let verifyDoc = try await db.query("SELECT COUNT(*) as count FROM documents WHERE id = \(id)")

        let docCount = verifyDoc.first.flatMap { getInt64($0, key: "count") } ?? -1

        if docCount == 0 {
            print("✅ [RAGDatabase] Document \(id) successfully deleted and verified")
        } else {
            print("⚠️ [RAGDatabase] Warning: Document \(id) may not have been fully deleted (count: \(docCount))")
            throw RAGDatabaseError.queryFailed("Document deletion failed (SQLiteVec bug?)")
        }
    }

    /// Vacuum database to reclaim space after deletions
    /// Call this after bulk deletions to reduce database file size
    func vacuum() async throws {
        guard let db = db else {
            throw RAGDatabaseError.notInitialized
        }

        print("🗜️ [RAGDatabase] Running VACUUM to reclaim space...")

        // Get size before
        let sizeBefore = getDatabaseFileSize()

        try await db.execute("VACUUM")

        // Get size after
        let sizeAfter = getDatabaseFileSize()

        let saved = sizeBefore - sizeAfter
        print("✅ [RAGDatabase] VACUUM complete. Size: \(formatBytes(sizeBefore)) → \(formatBytes(sizeAfter)) (saved \(formatBytes(saved)))")
    }

    /// Get current database file size in bytes
    private func getDatabaseFileSize() -> Int64 {
        guard let path = dbPath else { return 0 }
        do {
            let attrs = try FileManager.default.attributesOfItem(atPath: path)
            return attrs[.size] as? Int64 ?? 0
        } catch {
            return 0
        }
    }

    /// Format bytes for display
    private func formatBytes(_ bytes: Int64) -> String {
        let kb = Double(bytes) / 1024
        let mb = kb / 1024
        if mb >= 1 {
            return String(format: "%.1f MB", mb)
        } else if kb >= 1 {
            return String(format: "%.1f KB", kb)
        }
        return "\(bytes) B"
    }

    /// Update document summary and title
    func updateDocumentSummary(documentId: Int64, title: String, summary: String) async throws {
        guard let db = db else {
            throw RAGDatabaseError.notInitialized
        }

        print("📝 [RAGDatabase] Updating summary for document \(documentId)")

        // WORKAROUND: SQLiteVec has a bug with parameterized UPDATE
        // Use literal values instead (escape single quotes)
        let escapedTitle = title.replacingOccurrences(of: "'", with: "''")
        let escapedSummary = summary.replacingOccurrences(of: "'", with: "''")
        let summaryDate = Int(Date().timeIntervalSince1970)

        try await db.execute("""
            UPDATE documents
            SET title = '\(escapedTitle)', summary = '\(escapedSummary)', summary_date = \(summaryDate)
            WHERE id = \(documentId)
        """)

        print("✅ [RAGDatabase] Summary updated")
    }

    // MARK: - Vector Search

    /// Search for similar chunks using vector similarity
    func search(
        queryEmbedding: [Float],
        topK: Int = 5,
        documentId: Int64? = nil,
        folderId: Int64? = nil
    ) async throws -> [SearchResult] {
        guard let db = db else {
            throw RAGDatabaseError.notInitialized
        }

        guard queryEmbedding.count == embeddingDimension else {
            throw RAGDatabaseError.invalidEmbeddingDimension
        }

        // Build query with proper sqlite-vec syntax
        // Note: vec0 requires 'k = ?' parameter in the WHERE clause, not just LIMIT
        var query: String
        var params: [Any]

        if let docId = documentId {
            // With document filter
            // WORKAROUND: Use literal value for document_id due to SQLiteVec param bug
            query = """
                SELECT
                    c.id, c.document_id, c.text, c.page_start, c.page_end,
                    c.char_start, c.char_end, c.token_count, c.chunk_index,
                    v.distance,
                    d.filename, d.file_path, d.indexed_date, d.chunk_count,
                    d.total_tokens, d.chunker_strategy, d.embedding_method,
                    d.title, d.summary, d.summary_date, d.folder_id,
                    f.name as folder_name
                FROM chunk_embeddings v
                JOIN chunks c ON c.id = v.rowid
                JOIN documents d ON d.id = c.document_id
                LEFT JOIN folders f ON d.folder_id = f.id
                WHERE v.embedding MATCH ?
                  AND k = ?
                  AND c.document_id = \(docId)
                ORDER BY v.distance
            """
            params = [queryEmbedding, topK]
        } else if let folId = folderId {
            // With folder filter
            // WORKAROUND: Use literal value for folder_id due to SQLiteVec param bug
            query = """
                SELECT
                    c.id, c.document_id, c.text, c.page_start, c.page_end,
                    c.char_start, c.char_end, c.token_count, c.chunk_index,
                    v.distance,
                    d.filename, d.file_path, d.indexed_date, d.chunk_count,
                    d.total_tokens, d.chunker_strategy, d.embedding_method,
                    d.title, d.summary, d.summary_date, d.folder_id,
                    f.name as folder_name
                FROM chunk_embeddings v
                JOIN chunks c ON c.id = v.rowid
                JOIN documents d ON d.id = c.document_id
                LEFT JOIN folders f ON d.folder_id = f.id
                WHERE v.embedding MATCH ?
                  AND k = ?
                  AND d.folder_id = \(folId)
                ORDER BY v.distance
            """
            params = [queryEmbedding, topK]
        } else {
            // All documents
            query = """
                SELECT
                    c.id, c.document_id, c.text, c.page_start, c.page_end,
                    c.char_start, c.char_end, c.token_count, c.chunk_index,
                    v.distance,
                    d.filename, d.file_path, d.indexed_date, d.chunk_count,
                    d.total_tokens, d.chunker_strategy, d.embedding_method,
                    d.title, d.summary, d.summary_date, d.folder_id,
                    f.name as folder_name
                FROM chunk_embeddings v
                JOIN chunks c ON c.id = v.rowid
                JOIN documents d ON d.id = c.document_id
                LEFT JOIN folders f ON d.folder_id = f.id
                WHERE v.embedding MATCH ?
                  AND k = ?
                ORDER BY v.distance
            """
            params = [queryEmbedding, topK]
        }

        print("🔍 [RAGDatabase] Executing vector search with k=\(topK)...")
        if let docId = documentId {
            print("   Filtering by document ID: \(docId)")
        } else if let folId = folderId {
            print("   Filtering by folder ID: \(folId)")
        } else {
            print("   Searching all documents")
        }

        let rows = try await db.query(query, params: params)

        print("   Found \(rows.count) raw results from database")

        let results = rows.compactMap { row -> SearchResult? in
            guard let chunkId = getInt64(row, key: "id"),
                  let documentId = getInt64(row, key: "document_id"),
                  let text = row["text"] as? String,
                  let charStart = getInt64(row, key: "char_start"),
                  let charEnd = getInt64(row, key: "char_end"),
                  let tokenCount = getInt64(row, key: "token_count"),
                  let chunkIndex = getInt64(row, key: "chunk_index"),
                  let filename = row["filename"] as? String,
                  let filePath = row["file_path"] as? String,
                  let indexedTimestamp = getInt64(row, key: "indexed_date"),
                  let chunkCount = getInt64(row, key: "chunk_count"),
                  let totalTokens = getInt64(row, key: "total_tokens"),
                  let chunkerStrategy = row["chunker_strategy"] as? String,
                  let embeddingMethod = row["embedding_method"] as? String else {
                return nil
            }

            // Extract distance (can be Float or Double from SQLite)
            let distance: Float
            if let floatVal = row["distance"] as? Float {
                distance = floatVal
            } else if let doubleVal = row["distance"] as? Double {
                distance = Float(doubleVal)
            } else {
                print("   ⚠️ Failed to extract distance from row, skipping result")
                return nil
            }

            // Extract page info and log it (handle Int64 from SQLite)
            let pageStart = getInt64(row, key: "page_start")
            let pageEnd = getInt64(row, key: "page_end")
            
            // Extensive debug for missing page info
            if pageStart == nil {
                let rawVal = row["page_start"]
                if let val = rawVal {
                    print("   ⚠️ [Debug] page_start is not nil but getInt64 failed. Raw value: \(val), Type: \(type(of: val))")
                }
            }

            // Debug logging for page info
            let pageDebug = if let start = pageStart, let end = pageEnd {
                "pages \(start)-\(end)"
            } else if let start = pageStart {
                "page \(start)"
            } else {
                "NO PAGE INFO (NULL in DB) ❌"
            }
            print("   [DB] Chunk \(chunkId): \(pageDebug) | \(filename)")

            let chunk = StoredChunk(
                id: chunkId,
                documentId: documentId,
                text: text,
                embedding: [], // Don't return embedding to save memory
                pageStart: pageStart,
                pageEnd: pageEnd,
                charStart: Int(charStart),
                charEnd: Int(charEnd),
                tokenCount: Int(tokenCount),
                chunkIndex: Int(chunkIndex)
            )

            let title = row["title"] as? String
            let summary = row["summary"] as? String
            let summaryDate = getInt64(row, key: "summary_date").map {
                Date(timeIntervalSince1970: TimeInterval($0))
            }
            let folderId = getInt64(row, key: "folder_id")
            let folderName = row["folder_name"] as? String

            let document = StoredDocument(
                id: documentId,
                filename: filename,
                filePath: filePath,
                indexedDate: Date(timeIntervalSince1970: TimeInterval(indexedTimestamp)),
                chunkCount: Int(chunkCount),
                totalTokens: Int(totalTokens),
                chunkerStrategy: chunkerStrategy,
                embeddingMethod: embeddingMethod,
                title: title,
                summary: summary,
                summaryDate: summaryDate,
                folderId: folderId,
                folderName: folderName
            )

            return SearchResult(
                chunk: chunk,
                document: document,
                distance: distance
            )
        }

        print("✅ [RAGDatabase] Returning \(results.count) valid search results")

        return results
    }

    // MARK: - Stats

    /// Get database statistics
    func getStats() async throws -> DatabaseStats {
        guard let db = db else {
            throw RAGDatabaseError.notInitialized
        }

        let docRows = try await db.query("SELECT COUNT(*) as count FROM documents")
        let chunkRows = try await db.query("SELECT COUNT(*) as count FROM chunks")
        let tokenRows = try await db.query("SELECT SUM(total_tokens) as total FROM documents")

        print("📊 [RAGDatabase] Stats queries:")
        print("   Documents query: \(docRows)")
        print("   Chunks query: \(chunkRows)")
        print("   Tokens query: \(tokenRows)")

        let docCount = docRows.first.flatMap { getInt64($0, key: "count") } ?? 0
        let chunkCount = chunkRows.first.flatMap { getInt64($0, key: "count") } ?? 0
        let totalTokens = tokenRows.first.flatMap { getInt64($0, key: "total") } ?? 0

        print("   Parsed: docs=\(docCount), chunks=\(chunkCount), tokens=\(totalTokens)")

        return DatabaseStats(
            documentCount: Int(docCount),
            chunkCount: Int(chunkCount),
            totalTokens: Int(totalTokens)
        )
    }

    // MARK: - Folder Management

    /// Create a new folder
    func createFolder(name: String, color: String? = nil, icon: String? = nil) async throws -> Int64 {
        guard let db = db else {
            throw RAGDatabaseError.notInitialized
        }

        try await db.execute("""
            INSERT INTO folders (name, color, icon, created_date)
            VALUES (?, ?, ?, ?)
        """, params: [name, color as Any, icon as Any, Int(Date().timeIntervalSince1970)])

        let result = try await db.query("SELECT last_insert_rowid() as id")
        guard let row = result.first,
              let folderId = getInt64(row, key: "id") else {
            throw RAGDatabaseError.insertFailed("Failed to get folder ID")
        }

        print("✅ [RAGDatabase] Created folder '\(name)' with ID: \(folderId)")
        return folderId
    }

    /// Get all folders
    func getAllFolders() async throws -> [Folder] {
        guard let db = db else {
            throw RAGDatabaseError.notInitialized
        }

        let rows = try await db.query("""
            SELECT f.id, f.name, f.color, f.icon, COALESCE(f.summary, '') as summary, f.summary_date, f.created_date,
                   COUNT(d.id) as doc_count
            FROM folders f
            LEFT JOIN documents d ON f.id = d.folder_id
            GROUP BY f.id
            ORDER BY f.name ASC
        """)

        return rows.compactMap { row in
            guard let id = getInt64(row, key: "id"),
                  let name = row["name"] as? String,
                  let createdTimestamp = getInt64(row, key: "created_date"),
                  let docCount = getInt64(row, key: "doc_count") else {
                return nil
            }

            let color = row["color"] as? String
            let icon = row["icon"] as? String
            let summary = row["summary"] as? String
            let summaryDate = getInt64(row, key: "summary_date").map {
                Date(timeIntervalSince1970: TimeInterval($0))
            }

            return Folder(
                id: id,
                name: name,
                color: color,
                icon: icon,
                summary: summary,
                summaryDate: summaryDate,
                createdDate: Date(timeIntervalSince1970: TimeInterval(createdTimestamp)),
                documentCount: Int(docCount)
            )
        }
    }

    /// Update folder summary
    func updateFolderSummary(folderId: Int64, summary: String) async throws {
        guard let db = db else {
            throw RAGDatabaseError.notInitialized
        }

        // WORKAROUND: SQLiteVec has a bug with parameterized UPDATE
        // Use literal values instead (escape single quotes in summary)
        let escapedSummary = summary.replacingOccurrences(of: "'", with: "''")
        let timestamp = Int(Date().timeIntervalSince1970)

        try await db.execute("""
            UPDATE folders
            SET summary = '\(escapedSummary)', summary_date = \(timestamp)
            WHERE id = \(folderId)
        """)

        print("✅ [RAGDatabase] Updated summary for folder ID: \(folderId)")
    }

    /// Move document to folder
    func moveDocumentToFolder(documentId: Int64, folderId: Int64?) async throws {
        guard let db = db else {
            throw RAGDatabaseError.notInitialized
        }

        // WORKAROUND: SQLiteVec has a bug with parameterized UPDATE
        // Use literal values instead
        let folderValue = folderId != nil ? "\(folderId!)" : "NULL"
        try await db.execute("""
            UPDATE documents
            SET folder_id = \(folderValue)
            WHERE id = \(documentId)
        """)

        print("✅ [RAGDatabase] Moved document \(documentId) to folder \(folderId?.description ?? "none")")

        // Verify the update
        let checkQuery = "SELECT id, filename, folder_id FROM documents WHERE id = \(documentId)"
        let checkRows = try await db.query(checkQuery)
        if let row = checkRows.first {
            print("   Verification: folder_id is now \(row["folder_id"] ?? "nil")")
        }
    }

    /// Delete folder (documents become uncategorized)
    /// IMPORTANT: This only removes the folder, documents are kept and become uncategorized
    func deleteFolder(id: Int64) async throws {
        guard let db = db else {
            throw RAGDatabaseError.notInitialized
        }

        // WORKAROUND: SQLite foreign keys are not enabled by default, and SQLiteVec
        // has bugs with parameterized UPDATE/DELETE. Manually set folder_id to NULL
        // for all documents in this folder before deleting the folder.
        try await db.execute("UPDATE documents SET folder_id = NULL WHERE folder_id = \(id)")
        print("📁 [RAGDatabase] Moved documents from folder \(id) to uncategorized")

        // Now delete the folder
        try await db.execute("DELETE FROM folders WHERE id = \(id)")
        print("✅ [RAGDatabase] Deleted folder ID: \(id)")
    }

    /// Delete folder and ALL its documents (including chunks and embeddings)
    func deleteFolderWithDocuments(id: Int64) async throws {
        guard let db = db else {
            throw RAGDatabaseError.notInitialized
        }

        // Get all documents in this folder
        let documents = try await getDocumentsInFolder(folderId: id)
        print("🗑️ [RAGDatabase] Deleting folder \(id) with \(documents.count) documents")

        // Delete each document (this cleans up chunks and embeddings)
        for doc in documents {
            try await deleteDocument(id: doc.id)
        }

        // Now delete the folder
        try await db.execute("DELETE FROM folders WHERE id = \(id)")
        print("✅ [RAGDatabase] Deleted folder ID: \(id) and all its documents")

        // Vacuum to reclaim space after bulk deletion
        if !documents.isEmpty {
            try await vacuum()
        }
    }

    /// Get count of documents in a folder
    func getDocumentCountInFolder(folderId: Int64) async throws -> Int {
        guard let db = db else {
            throw RAGDatabaseError.notInitialized
        }

        let rows = try await db.query("SELECT COUNT(*) as count FROM documents WHERE folder_id = \(folderId)")
        if let row = rows.first, let count = row["count"] as? Int64 {
            return Int(count)
        }
        return 0
    }

    /// Get documents in folder
    func getDocumentsInFolder(folderId: Int64?) async throws -> [StoredDocument] {
        guard let db = db else {
            throw RAGDatabaseError.notInitialized
        }

        let query: String
        if let folderId = folderId {
            query = """
                SELECT d.id, d.filename, d.file_path, d.indexed_date, d.chunk_count, d.total_tokens,
                       d.chunker_strategy, d.embedding_method, d.title, d.summary, d.summary_date,
                       d.folder_id, f.name as folder_name
                FROM documents d
                LEFT JOIN folders f ON d.folder_id = f.id
                WHERE d.folder_id = \(folderId)
                ORDER BY d.indexed_date DESC
            """
        } else {
            // Uncategorized (no folder)
            query = """
                SELECT d.id, d.filename, d.file_path, d.indexed_date, d.chunk_count, d.total_tokens,
                       d.chunker_strategy, d.embedding_method, d.title, d.summary, d.summary_date,
                       d.folder_id, NULL as folder_name
                FROM documents d
                WHERE d.folder_id IS NULL
                ORDER BY d.indexed_date DESC
            """
        }

        let rows = try await db.query(query)

        return rows.compactMap { row in
            guard let id = getInt64(row, key: "id"),
                  let filename = row["filename"] as? String,
                  let filePath = row["file_path"] as? String,
                  let indexedTimestamp = getInt64(row, key: "indexed_date"),
                  let chunkCount = getInt64(row, key: "chunk_count"),
                  let totalTokens = getInt64(row, key: "total_tokens"),
                  let chunkerStrategy = row["chunker_strategy"] as? String,
                  let embeddingMethod = row["embedding_method"] as? String else {
                print("   ❌ Row parsing failed for row: \(row.keys.sorted())")
                return nil
            }

            let title = row["title"] as? String
            let summary = row["summary"] as? String
            let summaryDate = getInt64(row, key: "summary_date").map {
                Date(timeIntervalSince1970: TimeInterval($0))
            }
            let folderId = getInt64(row, key: "folder_id")
            let folderName = row["folder_name"] as? String

            return StoredDocument(
                id: id,
                filename: filename,
                filePath: filePath,
                indexedDate: Date(timeIntervalSince1970: TimeInterval(indexedTimestamp)),
                chunkCount: Int(chunkCount),
                totalTokens: Int(totalTokens),
                chunkerStrategy: chunkerStrategy,
                embeddingMethod: embeddingMethod,
                title: title,
                summary: summary,
                summaryDate: summaryDate,
                folderId: folderId,
                folderName: folderName
            )
        }
    }

    // MARK: - PDF Explanation Management

    /// Save a generated PDF explanation
    func saveExplanation(
        documentId: Int64,
        documentName: String,
        explanationText: String,
        audioFilePath: String,
        audioDuration: Double,
        voiceId: String
    ) async throws -> Int64 {
        guard let db = db else {
            throw RAGDatabaseError.notInitialized
        }

        let createdDate = Int(Date().timeIntervalSince1970)

        // WORKAROUND: SQLiteVec bug - use direct string interpolation
        try await db.execute("""
            INSERT INTO pdf_explanations (document_id, document_name, explanation_text, audio_file_path, audio_duration, voice_id, created_date)
            VALUES (\(documentId), '\(documentName.replacingOccurrences(of: "'", with: "''"))', '\(explanationText.replacingOccurrences(of: "'", with: "''"))', '\(audioFilePath.replacingOccurrences(of: "'", with: "''"))', \(audioDuration), '\(voiceId)', \(createdDate))
        """)

        // Get the inserted ID
        let rows = try await db.query("SELECT last_insert_rowid() as id")
        guard let id = rows.first.flatMap({ getInt64($0, key: "id") }) else {
            throw RAGDatabaseError.insertFailed("Failed to get inserted explanation ID")
        }

        print("✅ [RAGDatabase] Saved explanation ID: \(id) for document: \(documentName)")
        return id
    }

    /// Get all explanations
    func getAllExplanations() async throws -> [StoredExplanation] {
        guard let db = db else {
            throw RAGDatabaseError.notInitialized
        }

        let rows = try await db.query("""
            SELECT id, document_id, document_name, explanation_text, audio_file_path, audio_duration, voice_id, created_date
            FROM pdf_explanations
            ORDER BY created_date DESC
        """)

        return rows.compactMap { row in
            guard let id = getInt64(row, key: "id"),
                  let documentId = getInt64(row, key: "document_id"),
                  let documentName = row["document_name"] as? String,
                  let explanationText = row["explanation_text"] as? String,
                  let audioFilePath = row["audio_file_path"] as? String,
                  let audioDuration = row["audio_duration"] as? Double,
                  let voiceId = row["voice_id"] as? String,
                  let createdTimestamp = getInt64(row, key: "created_date") else {
                return nil
            }

            return StoredExplanation(
                id: id,
                documentId: documentId,
                documentName: documentName,
                explanationText: explanationText,
                audioFilePath: audioFilePath,
                audioDuration: audioDuration,
                voiceId: voiceId,
                createdDate: Date(timeIntervalSince1970: TimeInterval(createdTimestamp))
            )
        }
    }

    /// Delete an explanation
    func deleteExplanation(id: Int64) async throws {
        guard let db = db else {
            throw RAGDatabaseError.notInitialized
        }

        // WORKAROUND: SQLiteVec bug with parameterized DELETE
        try await db.execute("DELETE FROM pdf_explanations WHERE id = \(id)")
        print("✅ [RAGDatabase] Deleted explanation ID: \(id)")
    }
}
