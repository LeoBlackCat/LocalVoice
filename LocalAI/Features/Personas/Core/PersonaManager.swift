//
//  PersonaManager.swift
//  PersonaBuilder Integration
//
//  Orchestrates persona import: detection → parsing → chunking → embedding → storage
//

import Foundation
import Observation

@available(iOS 26.0, *)
@Observable
@MainActor
class PersonaManager {

    static let shared = PersonaManager()

    // Dependencies
    internal let database: PersonaDatabase  // Explicitly internal for access from PersonaLLMManager
    private var onnxEmbedder: OnnxEmbeddings?

    // State
    var personas: [StoredPersona] = []
    var isImporting = false
    var importProgress: Double = 0.0
    var importStatus: String = ""

    // Parsers (nonisolated for background thread access)
    private let formatDetector: FormatDetector
    private nonisolated(unsafe) let bookParser: BookParser
    private nonisolated(unsafe) let chunker: MessageChunker

    private init() {
        // IMPORTANT: Personas use their OWN database file, separate from global RAG
        // This prevents cross-contamination where document chunks dominate persona searches
        self.database = PersonaDatabase(ragDatabase: RAGManager.shared.database)
        self.onnxEmbedder = nil  // Will be lazily initialized

        // Initialize parsers
        self.formatDetector = FormatDetector()
        self.bookParser = BookParser()
        self.chunker = MessageChunker(maxTokens: 240, maxTimeGapHours: 24)
    }

    // MARK: - Public API

    /// Step 1: Detect format and list available participants for user selection
    /// - Returns: Detection result and list of participants (empty for books)
    func detectAndListParticipants(from url: URL) async throws -> (FormatDetector.DetectionResult, [Colocutor]) {
        importStatus = "Extracting archive..."
        importProgress = 0.1

        // Run format detection (including ZIP extraction) on background thread
        let detection = try await Task.detached(priority: .userInitiated) {
            try self.formatDetector.detect(at: url)
        }.value

        // Update status after detection
        await MainActor.run {
            switch detection {
            case .instagram:
                importStatus = "Scanning Instagram conversations..."
            case .facebook:
                importStatus = "Scanning Facebook conversations..."
            case .whatsapp:
                importStatus = "Scanning WhatsApp chat..."
            case .book, .bookDirectory:
                importStatus = "Preparing book..."
            case .localVoice, .localPersona:
                importStatus = "Loading package..."
            case .unknown:
                importStatus = "Unknown format"
            }
        }

        // Run participant scanning on background thread
        switch detection {
        case .instagram(let path):
            let parser = MetaParser(platform: .instagram, baseURL: path)
            let participants = try await Task.detached(priority: .userInitiated) {
                try parser.listColocutors()
            }.value
            return (detection, participants)

        case .facebook(let path):
            let parser = MetaParser(platform: .facebook, baseURL: path)
            let participants = try await Task.detached(priority: .userInitiated) {
                try parser.listColocutors()
            }.value
            return (detection, participants)

        case .whatsapp(let txtPath):
            let parser = WhatsAppParser(fileURL: txtPath)
            let participants = try await Task.detached(priority: .userInitiated) {
                try parser.listParticipants()
            }.value
            return (detection, participants)

        case .book, .bookDirectory:
            // Books don't have participants
            return (detection, [])

        case .localVoice, .localPersona:
            // .localvoice packages don't have participants - they're handled separately
            return (detection, [])

        case .unknown:
            throw PersonaError.unknownFormat
        }
    }

    /// Step 2: Import persona with selected participant (or nil for books/auto-select)
    /// - Parameters:
    ///   - url: Original file URL (for source path storage)
    ///   - detection: Pre-detected format (avoids re-extracting ZIP)
    ///   - participant: Selected participant (nil for books or auto-select)
    ///   - llmManager: Optional LLM manager for bio generation
    func importPersona(from url: URL, detection: FormatDetector.DetectionResult, participant: Colocutor?, llmManager: FoundationLLMManager? = nil) async throws -> Int64 {
        LogtailLogger.shared.info("📥 Starting import from: \(url.lastPathComponent)" + (participant != nil ? " for \(participant!.name)" : ""), category: "persona.import")

        isImporting = true
        importProgress = 0.0
        defer { isImporting = false }

        do {
            // Skip format detection - use cached detection
            importStatus = "Preparing..."
            importProgress = 0.1
            LogtailLogger.shared.debug("📋 Using cached detection: \(String(describing: detection))", category: "persona.import")

            // Yield to allow UI to update
            await Task.yield()

            // Step 2: Parse messages (30%) - run on background thread
            importStatus = "Parsing messages..."
            importProgress = 0.3
            let parseResult = try await Task.detached(priority: .userInitiated) {
                try self.parseMessages(detection: detection, participant: participant)
            }.value
            LogtailLogger.shared.info("📝 Parsed \(parseResult.messageCount) messages for \(parseResult.displayName) (\(parseResult.sourceType.rawValue))", category: "persona.import")

            // Step 3: Chunk messages (50%) - run on background thread
            importStatus = "Chunking conversations..."
            importProgress = 0.5
            let chunks = await Task.detached(priority: .userInitiated) {
                self.chunkMessages(parseResult: parseResult)
            }.value
            LogtailLogger.shared.debug("🧩 Created \(chunks.count) chunks", category: "persona.import")

            // Step 4: Generate embeddings (70%)
            importStatus = "Generating embeddings..."
            importProgress = 0.7
            let embeddings = try await generateEmbeddings(for: chunks)
            LogtailLogger.shared.debug("🔢 Generated \(embeddings.count) embeddings", category: "persona.import")

            // Step 5: Generate bio (optional, 85%)
            importStatus = "Analyzing personality..."
            importProgress = 0.85
            let personaDescription = try await generateBio(
                personaName: parseResult.personaName,
                sourceType: parseResult.sourceType,
                chunks: chunks,
                llmManager: llmManager
            )

            // Step 6: Store in database (95%)
            importStatus = "Saving to database..."
            importProgress = 0.95
            let personaId = try await storePersona(
                name: parseResult.personaName,
                displayName: parseResult.displayName,
                sourceType: parseResult.sourceType,
                sourceFormat: parseResult.sourceFormat,
                sourcePath: url.path,
                messageCount: parseResult.messageCount,
                chunks: chunks,
                embeddings: embeddings,
                description: personaDescription
            )
            LogtailLogger.shared.debug("💾 Stored persona with ID: \(personaId)", category: "persona.import")

            // Step 7: Reload personas (100%)
            importStatus = "Complete!"
            importProgress = 1.0
            try await loadPersonas()

            LogtailLogger.shared.info("✅ Successfully imported persona: \(parseResult.displayName) (ID: \(personaId))", category: "persona.import")
            return personaId

        } catch {
            LogtailLogger.shared.error("❌ Import failed: \(error.localizedDescription)", category: "persona.import")
            importStatus = "Import failed"
            throw error
        }
    }

    /// Import persona from ZIP/folder/file (legacy - auto-selects most frequent participant)
    /// - Parameters:
    ///   - url: Path to import source (ZIP, folder, .txt, .md)
    ///   - llmManager: Optional LLM manager for bio generation
    /// - Returns: Persona ID
    @available(*, deprecated, message: "Use detectAndListParticipants() + importPersona(from:participant:) for user selection")
    func importPersona(from url: URL, llmManager: FoundationLLMManager? = nil) async throws -> Int64 {
        LogtailLogger.shared.info("📥 Starting import from: \(url.lastPathComponent)", category: "persona.import")

        isImporting = true
        importProgress = 0.0
        defer { isImporting = false }

        do {
            // Step 1: Detect format (10%)
            importStatus = "Detecting format..."
            importProgress = 0.1
            let detection = try formatDetector.detect(at: url)
            LogtailLogger.shared.debug("📋 Detected format: \(String(describing: detection))", category: "persona.import")

            // Step 2: Parse messages (30%)
            importStatus = "Parsing messages..."
            importProgress = 0.3
            let parseResult = try parseMessages(detection: detection)
            LogtailLogger.shared.info("📝 Parsed \(parseResult.messageCount) messages for \(parseResult.displayName) (\(parseResult.sourceType.rawValue))", category: "persona.import")

            // Step 3: Chunk messages (50%)
            importStatus = "Chunking conversations..."
            importProgress = 0.5
            let chunks = chunkMessages(parseResult: parseResult)
            LogtailLogger.shared.debug("🧩 Created \(chunks.count) chunks", category: "persona.import")

            // Step 4: Generate embeddings (70%)
            importStatus = "Generating embeddings..."
            importProgress = 0.7
            let embeddings = try await generateEmbeddings(for: chunks)
            LogtailLogger.shared.debug("🔢 Generated \(embeddings.count) embeddings", category: "persona.import")

            // Step 5: Generate bio (optional, 85%)
            importStatus = "Analyzing personality..."
            importProgress = 0.85
            let personaDescription = try await generateBio(
                personaName: parseResult.personaName,
                sourceType: parseResult.sourceType,
                chunks: chunks,
                llmManager: llmManager
            )

            // Step 6: Store in database (95%)
            importStatus = "Saving to database..."
            importProgress = 0.95
            let personaId = try await storePersona(
                name: parseResult.personaName,
                displayName: parseResult.displayName,
                sourceType: parseResult.sourceType,
                sourceFormat: parseResult.sourceFormat,
                sourcePath: url.path,
                messageCount: parseResult.messageCount,
                chunks: chunks,
                embeddings: embeddings,
                description: personaDescription
            )
            LogtailLogger.shared.debug("💾 Stored persona with ID: \(personaId)", category: "persona.import")

            // Step 7: Reload personas (100%)
            importStatus = "Complete!"
            importProgress = 1.0
            try await loadPersonas()

            LogtailLogger.shared.info("✅ Successfully imported persona: \(parseResult.displayName) (ID: \(personaId))", category: "persona.import")
            return personaId

        } catch {
            LogtailLogger.shared.error("❌ Import failed: \(error.localizedDescription)", category: "persona.import")
            importStatus = "Import failed"
            throw error
        }
    }

    /// Import book persona with user-provided configuration
    /// - Parameters:
    ///   - files: Array of book file URLs (.md, .txt)
    ///   - name: User-provided persona name
    ///   - description: Optional persona description (bio, speaking style, custom prompt)
    /// - Returns: Persona ID
    func importBookPersona(
        files: [URL],
        name: String,
        description: PersonaDescription?
    ) async throws -> Int64 {
        LogtailLogger.shared.info("📚 Starting book import: \(name) (\(files.count) files)", category: "persona.import")

        isImporting = true
        importProgress = 0.0
        defer { isImporting = false }

        do {
            // Step 1: Parse all book files (30%)
            importStatus = "Parsing book files..."
            importProgress = 0.3

            let chunks = try await Task.detached(priority: .userInitiated) { [bookParser] in
                try bookParser.parseFiles(urls: files)
            }.value
            LogtailLogger.shared.info("📝 Parsed \(chunks.count) chunks from \(files.count) files", category: "persona.import")

            // Step 2: Convert to ChunkWithMetadata (40%)
            importStatus = "Processing chunks..."
            importProgress = 0.4

            let chunksWithMetadata = chunks.enumerated().map { index, bookChunk in
                ChunkWithMetadata(
                    text: bookChunk.text,
                    startTimestamp: nil,
                    endTimestamp: nil,
                    sectionHierarchy: bookChunk.sectionHierarchy,
                    messageCount: 1,
                    tokenCount: bookChunk.estimatedTokens,
                    chunkIndex: index
                )
            }

            // Step 3: Generate embeddings (70%)
            importStatus = "Generating embeddings..."
            importProgress = 0.5
            let embeddings = try await generateEmbeddings(for: chunksWithMetadata)
            LogtailLogger.shared.debug("🔢 Generated \(embeddings.count) embeddings", category: "persona.import")

            // Step 4: Store in database (95%)
            importStatus = "Saving to database..."
            importProgress = 0.95

            // Build source path from first file
            let sourcePath = files.first?.path ?? "book_import"

            let personaId = try await storePersona(
                name: name.lowercased().replacingOccurrences(of: " ", with: "_"),
                displayName: name,
                sourceType: .book,
                sourceFormat: .book,
                sourcePath: sourcePath,
                messageCount: chunks.count,
                chunks: chunksWithMetadata,
                embeddings: embeddings,
                description: description
            )
            LogtailLogger.shared.debug("💾 Stored book persona with ID: \(personaId)", category: "persona.import")

            // Step 5: Reload personas (100%)
            importStatus = "Complete!"
            importProgress = 1.0
            try await loadPersonas()

            LogtailLogger.shared.info("✅ Successfully imported book persona: \(name) (ID: \(personaId))", category: "persona.import")
            return personaId

        } catch {
            LogtailLogger.shared.error("❌ Book import failed: \(error.localizedDescription)", category: "persona.import")
            importStatus = "Import failed"
            throw error
        }
    }

    /// Load all personas from database
    func loadPersonas() async throws {
        personas = try await database.getAllPersonas()
        print("📋 [PersonaManager] Loaded \(personas.count) personas")
    }

    /// Delete persona
    func deletePersona(id: Int64) async throws {
        try await database.deletePersona(id: id)
        try await loadPersonas()
        print("🗑️ [PersonaManager] Deleted persona ID: \(id)")
    }

    /// Rename persona
    func renamePersona(id: Int64, newName: String) async throws {
        // Use displayName as both internal name and display name
        let sanitizedName = newName.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: " ", with: "_")
        try await database.renamePersona(id: id, newName: sanitizedName, newDisplayName: newName)
        try await loadPersonas()
        print("✏️ [PersonaManager] Renamed persona ID: \(id) to '\(newName)'")
    }

    // MARK: - Export/Import

    /// Export a persona to a .localvoice package
    /// - Parameters:
    ///   - id: The persona ID to export
    ///   - progressCallback: Optional callback for progress updates
    /// - Returns: URL to the created .localvoice file
    func exportPersona(id: Int64, progressCallback: ((Double, String) -> Void)? = nil) async throws -> URL {
        guard let persona = try await database.getPersona(id: id) else {
            throw LocalVoicePackageError.invalidPackage("Persona not found")
        }

        print("📤 [PersonaManager] Exporting persona: \(persona.displayName)")

        let exportService = PersonaExportService.shared
        return try await exportService.exportPersona(persona, database: database, progressCallback: progressCallback)
    }

    /// Import a persona from a .localvoice package
    /// - Parameters:
    ///   - url: URL to the .localvoice file
    ///   - progressCallback: Optional callback for progress updates
    /// - Returns: The imported persona ID
    func importPersonaFromPackage(url: URL, progressCallback: ((Double, String) -> Void)? = nil) async throws -> Int64 {
        print("📥 [PersonaManager] Importing persona from package: \(url.lastPathComponent)")

        let importService = PersonaImportService.shared
        let result = try await importService.importPersona(from: url, database: database, progressCallback: progressCallback)

        // Reload personas list
        try await loadPersonas()

        if result.wasRenamed {
            print("⚠️ [PersonaManager] Persona was renamed due to collision: \(result.originalName ?? "unknown") → \(result.displayName)")
        }

        return result.personaId
    }

    /// Get a specific persona by ID
    func getPersona(id: Int64) async throws -> StoredPersona? {
        return try await database.getPersona(id: id)
    }

    /// Search persona memories with hybrid retrieval
    func search(personaId: Int64, query: String, topK: Int = 5) async throws -> [PersonaSearchResult] {
        // Ensure embedder is initialized
        if onnxEmbedder == nil {
            let embedder = try OnnxEmbeddings()
            try await embedder.loadTokenizer()
            self.onnxEmbedder = embedder
        }

        // Generate query embedding
        let queryEmbedding = try await onnxEmbedder!.encode(query)

        // Extract keywords
        let keywords = extractKeywords(from: query)

        // Hybrid search
        return try await database.searchPersona(
            personaId: personaId,
            queryEmbedding: queryEmbedding,
            keywords: keywords,
            topK: topK
        )
    }

    // MARK: - Private Helpers

    private nonisolated func parseMessages(detection: FormatDetector.DetectionResult, participant: Colocutor? = nil) throws -> ParseResult {
        switch detection {
        case .instagram(let path):
            let parser = MetaParser(platform: .instagram, baseURL: path)
            if let participant = participant {
                // User selected a specific participant
                let ownerName = try detectOwnerName(for: parser)
                let messages = try parser.extractMessages(for: participant, ownerName: ownerName)
                return ParseResult(
                    messages: messages,
                    personaName: participant.name,
                    displayName: participant.name,
                    sourceType: .socialMedia,
                    sourceFormat: .instagram,
                    messageCount: messages.count
                )
            } else {
                // Legacy: auto-select most frequent
                let (messages, personaName) = try parser.extractAllPersonaMessages()
                return ParseResult(
                    messages: messages,
                    personaName: personaName,
                    displayName: personaName,
                    sourceType: .socialMedia,
                    sourceFormat: .instagram,
                    messageCount: messages.count
                )
            }

        case .facebook(let path):
            let parser = MetaParser(platform: .facebook, baseURL: path)
            if let participant = participant {
                let ownerName = try detectOwnerName(for: parser)
                let messages = try parser.extractMessages(for: participant, ownerName: ownerName)
                return ParseResult(
                    messages: messages,
                    personaName: participant.name,
                    displayName: participant.name,
                    sourceType: .socialMedia,
                    sourceFormat: .facebook,
                    messageCount: messages.count
                )
            } else {
                let (messages, personaName) = try parser.extractAllPersonaMessages()
                return ParseResult(
                    messages: messages,
                    personaName: personaName,
                    displayName: personaName,
                    sourceType: .socialMedia,
                    sourceFormat: .facebook,
                    messageCount: messages.count
                )
            }

        case .whatsapp(let txtPath):
            let parser = WhatsAppParser(fileURL: txtPath)
            if let participant = participant {
                let messages = try parser.extractMessages(for: participant)
                return ParseResult(
                    messages: messages,
                    personaName: participant.name,
                    displayName: participant.name,
                    sourceType: .socialMedia,
                    sourceFormat: .whatsapp,
                    messageCount: messages.count
                )
            } else {
                let (messages, personaName) = try parser.extractAllMessages()
                return ParseResult(
                    messages: messages,
                    personaName: personaName,
                    displayName: personaName,
                    sourceType: .socialMedia,
                    sourceFormat: .whatsapp,
                    messageCount: messages.count
                )
            }

        case .book(let filePath):
            let bookResult = try bookParser.parse(at: filePath)
            return ParseResult(
                bookChunks: bookResult.chunks,
                personaName: bookResult.title,
                displayName: bookResult.title,
                sourceType: .book,
                sourceFormat: .book,
                messageCount: bookResult.chunks.count
            )

        case .bookDirectory(let dirPath):
            // For now, just parse the first book file found
            let fm = FileManager.default
            let contents = try fm.contentsOfDirectory(at: dirPath, includingPropertiesForKeys: nil)
            let bookFiles = contents.filter { ["md", "markdown", "txt"].contains($0.pathExtension.lowercased()) }

            guard let firstBook = bookFiles.first else {
                throw PersonaError.noBookFilesFound
            }

            let bookResult = try bookParser.parse(at: firstBook)
            return ParseResult(
                bookChunks: bookResult.chunks,
                personaName: bookResult.title,
                displayName: bookResult.title,
                sourceType: .book,
                sourceFormat: .book,
                messageCount: bookResult.chunks.count
            )

        case .localVoice, .localPersona:
            // .localvoice packages are handled by their dedicated import services
            throw PersonaError.unknownFormat

        case .unknown:
            throw PersonaError.unknownFormat
        }
    }

    private nonisolated func chunkMessages(parseResult: ParseResult) -> [ChunkWithMetadata] {
        if parseResult.sourceType == .book {
            // Book chunks are already chunked
            return parseResult.bookChunks?.enumerated().map { index, bookChunk in
                ChunkWithMetadata(
                    text: bookChunk.text,
                    startTimestamp: nil,
                    endTimestamp: nil,
                    sectionHierarchy: bookChunk.sectionHierarchy,
                    messageCount: 1,
                    tokenCount: bookChunk.estimatedTokens,
                    chunkIndex: index
                )
            } ?? []
        } else {
            // Social media - chunk by time
            let messageChunks = chunker.chunk(parseResult.messages ?? [])
            return messageChunks.enumerated().map { index, chunk in
                ChunkWithMetadata(
                    text: chunk.text,
                    startTimestamp: chunk.startTimestamp,
                    endTimestamp: chunk.endTimestamp,
                    sectionHierarchy: nil,
                    messageCount: chunk.messageCount,
                    tokenCount: chunk.estimatedTokens,
                    chunkIndex: index
                )
            }
        }
    }

    private func generateEmbeddings(for chunks: [ChunkWithMetadata]) async throws -> [[Float]] {
        // Ensure embedder is initialized
        if onnxEmbedder == nil {
            let embedder = try OnnxEmbeddings()
            try await embedder.loadTokenizer()
            self.onnxEmbedder = embedder
        }

        var embeddings: [[Float]] = []

        for (index, chunk) in chunks.enumerated() {
            let embedding = try await onnxEmbedder!.encode(chunk.text)
            embeddings.append(embedding)

            // Update progress
            let progress = 0.7 + (0.15 * Double(index) / Double(chunks.count))
            importProgress = progress
        }

        return embeddings
    }

    private func generateBio(
        personaName: String,
        sourceType: SourceType,
        chunks: [ChunkWithMetadata],
        llmManager: FoundationLLMManager?
    ) async throws -> PersonaDescription? {
        // For now, return nil - bio generation can be added later
        // TODO: Implement bio generation using FoundationLLMManager
        return nil
    }

    private func storePersona(
        name: String,
        displayName: String,
        sourceType: SourceType,
        sourceFormat: SourceFormat,
        sourcePath: String,
        messageCount: Int,
        chunks: [ChunkWithMetadata],
        embeddings: [[Float]],
        description: PersonaDescription?
    ) async throws -> Int64 {
        // Generate unique internal name (handles duplicates)
        let uniqueName = try await database.generateUniqueName(baseName: name)
        // Keep the original displayName - don't overwrite with internal name

        // Create persona
        let personaId = try await database.createPersona(
            name: uniqueName,
            displayName: displayName,
            sourceType: sourceType,
            sourceFormat: sourceFormat,
            sourcePath: sourcePath,
            messageCount: messageCount,
            chunkCount: chunks.count,
            bio: description?.bio,
            speakingStyle: description?.speakingStyle,
            systemPrompt: description?.systemPrompt
        )

        // Store chunks with embeddings
        let chunkMetadata = chunks.map { chunk in
            PersonaChunkMetadata(
                text: chunk.text,
                startTimestamp: chunk.startTimestamp,
                endTimestamp: chunk.endTimestamp,
                sectionHierarchy: chunk.sectionHierarchy,
                messageCount: chunk.messageCount,
                tokenCount: chunk.tokenCount,
                chunkIndex: chunk.chunkIndex
            )
        }

        try await database.storePersonaChunks(
            personaId: personaId,
            chunks: chunkMetadata,
            embeddings: embeddings
        )

        return personaId
    }

    private func extractPersonaName(from url: URL) -> String {
        // Use last path component as persona name
        return url.lastPathComponent
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
    }

    private func extractDisplayName(from url: URL) -> String {
        // Capitalize first letter
        let name = extractPersonaName(from: url)
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    /// Extract keywords from query (filter stopwords)
    private func extractKeywords(from text: String) -> [String] {
        let stopWords: Set<String> = [
            "a", "an", "the", "is", "are", "was", "were", "be", "been", "being",
            "what", "which", "who", "when", "where", "why", "how",
            "i", "you", "he", "she", "it", "we", "they", "me", "him", "her", "us", "them",
            "my", "your", "his", "her", "its", "our", "their",
            "to", "from", "in", "on", "at", "by", "for", "with", "about", "against",
            "do", "does", "did", "have", "has", "had"
        ]

        return text.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count >= 2 && !stopWords.contains($0) }
    }

    /// Detect owner name for Meta parser (needed for extractMessages)
    private nonisolated func detectOwnerName(for parser: MetaParser) throws -> String {
        // List colocutors first to detect owner (it's done internally)
        // Then re-detect owner using the same logic
        let messagesURL = parser.baseURL.appendingPathComponent("messages")
        let folders = ["inbox", "archived_threads", "filtered_threads", "message_requests", "e2ee_cutover"]

        var nameCounts: [String: Int] = [:]

        for folder in folders {
            let folderURL = messagesURL.appendingPathComponent(folder)
            guard FileManager.default.fileExists(atPath: folderURL.path) else { continue }

            let conversations = try FileManager.default.contentsOfDirectory(
                at: folderURL,
                includingPropertiesForKeys: nil
            ).filter { $0.hasDirectoryPath }.prefix(50)

            for convDir in conversations {
                let firstFile = convDir.appendingPathComponent("message_1.json")
                guard FileManager.default.fileExists(atPath: firstFile.path) else { continue }

                let data = try Data(contentsOf: firstFile)
                let messageFile = try JSONDecoder().decode(MetaMessageFile.self, from: data)

                for participant in messageFile.participants {
                    if let name = participant.name?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !name.isEmpty {
                        nameCounts[name, default: 0] += 1
                    }
                }
            }
        }

        guard let (owner, _) = nameCounts.max(by: { $0.value < $1.value }) else {
            throw PersonaError.unknownFormat
        }

        return owner
    }

    // MARK: - Helper Types

    private struct ParseResult {
        let messages: [RawMessage]?
        let bookChunks: [BookChunk]?
        let personaName: String
        let displayName: String
        let sourceType: SourceType
        let sourceFormat: SourceFormat
        let messageCount: Int

        init(messages: [RawMessage], personaName: String, displayName: String,
             sourceType: SourceType, sourceFormat: SourceFormat, messageCount: Int) {
            self.messages = messages
            self.bookChunks = nil
            self.personaName = personaName
            self.displayName = displayName
            self.sourceType = sourceType
            self.sourceFormat = sourceFormat
            self.messageCount = messageCount
        }

        init(bookChunks: [BookChunk], personaName: String, displayName: String,
             sourceType: SourceType, sourceFormat: SourceFormat, messageCount: Int) {
            self.messages = nil
            self.bookChunks = bookChunks
            self.personaName = personaName
            self.displayName = displayName
            self.sourceType = sourceType
            self.sourceFormat = sourceFormat
            self.messageCount = messageCount
        }
    }

    private struct ChunkWithMetadata {
        let text: String
        let startTimestamp: Date?
        let endTimestamp: Date?
        let sectionHierarchy: [String]?
        let messageCount: Int
        let tokenCount: Int
        let chunkIndex: Int
    }

    enum PersonaError: LocalizedError {
        case unknownFormat
        case noBookFilesFound

        var errorDescription: String? {
            switch self {
            case .unknownFormat:
                return "Unknown file format. Please import Instagram/Facebook ZIP, WhatsApp .txt, or book files."
            case .noBookFilesFound:
                return "No book files found in directory. Expected .md, .markdown, or .txt files."
            }
        }
    }
}
