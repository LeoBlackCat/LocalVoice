//
//  RAGManager.swift
//  High-level RAG manager
//
//  Orchestrates document indexing, embedding, and search
//

import Foundation
import SwiftUI
import Embeddings
import CoreML
import FoundationModels



// MARK: - RAG Manager

@available(iOS 26.0, *)
@Observable
class RAGManager {
    static let shared = RAGManager()
    private static let lexicalStopWords: Set<String> = [
        "the","and","for","from","with","this","that","these","those","are","was","were",
        "is","am","be","been","being","have","has","had","do","does","did","not","but",
        "him","her","his","hers","its","our","ours","your","yours","their","theirs",
        "you","me","my","mine","we","they","them","he","she","it","an","a","of","in",
        "on","at","as","or","if","so","than","then","there","here","when","where","why",
        "how","what","which","who","whom","whose","because","while","into","about",
        "can","could","should","would","may","might","also","too","very","just","ever",
        "each","such","some","any","all","more","most","much","many","few","lot","lots",
        "per","via","vs","versus","between","across","toward","towards","over","under",
        "again","once","same","both","either","neither","upon","without","within","out",
        "up","down","off","only","even","still","own"
    ]

    internal let database: RAGDatabase  // Internal for PersonaDatabase initialization
    private var onnxEmbedder: OnnxEmbeddings?
    private var mlTensorModel: Bert.ModelBundle?

    // Configuration
    var defaultChunkSize = 256
    var defaultOverlap = 30
    var defaultChunkerStrategy: ChunkerStrategy = .smart
    var defaultEmbeddingMethod: EmbeddingMethodType = .onnx

    // State
    var isInitialized = false
    var isIndexing = false
    var indexingProgress: Double = 0.0
    var indexingStatus: String = ""

    // Tool call history (for debugging/UI)
    var toolCallHistory: [ToolCallLog] = []

    private init() {
        self.database = RAGDatabase()
    }

    // MARK: - Initialization

    func initialize() async throws {
        guard !isInitialized else { return }

        print("🚀 [RAGManager] Initializing...")

        // Initialize database (schema only, no migrations needed for initial release)
        try await database.initialize()

        isInitialized = true
        print("✅ [RAGManager] Initialized")
    }

    /// Lazy-loaded ONNX embedder (only initialized when first needed)
    func getEmbedder() async throws -> OnnxEmbeddings {
        if let embedder = onnxEmbedder {
            return embedder
        }

        print("🔧 [RAGManager] Loading ONNX embedder on first use...")
        let embedder = try OnnxEmbeddings()
        try await embedder.loadTokenizer()
        self.onnxEmbedder = embedder
        print("✅ [RAGManager] ONNX embedder loaded")
        return embedder
    }

    // MARK: - Document Indexing

    /// Index a document with specified settings
    func indexDocument(
        url: URL,
        chunkerStrategy: ChunkerStrategy? = nil,
        embeddingMethod: EmbeddingMethodType? = nil,
        chunkSize: Int? = nil,
        overlap: Int? = nil,
        llmManager: FoundationLLMManager? = nil,
        folderId: Int64? = nil
    ) async throws -> Int64 {
        guard isInitialized else {
            throw RAGDatabaseError.notInitialized
        }

        let strategy = chunkerStrategy ?? defaultChunkerStrategy
        let method = embeddingMethod ?? defaultEmbeddingMethod
        let size = chunkSize ?? defaultChunkSize
        let over = overlap ?? defaultOverlap

        print("📋 [RAGManager] indexDocument called")
        print("   File: \(url.lastPathComponent)")
        print("   Folder ID: \(folderId?.description ?? "nil (uncategorized)")")

        await MainActor.run {
            isIndexing = true
            indexingProgress = 0.0
            indexingStatus = "Copying PDF..."
        }

        // 0. Copy PDF to app storage
        print("📋 [RAGManager] Copying PDF to app storage...")
        let storedPDFURL = try PDFFileManager.shared.copyPDF(from: url)
        let storedPath = storedPDFURL.path

        do {
            await MainActor.run {
                indexingProgress = 0.1
                indexingStatus = "Parsing PDF..."
            }

            // 1. Parse PDF from stored location
            let parser = PDFParser()
            let extracted = try parser.extractText(from: storedPDFURL)

            await MainActor.run {
                indexingProgress = 0.2
                indexingStatus = "Chunking text..."
            }

            // 2. Chunk text
            let chunker = strategy.createChunker()
            let textChunks = try await chunker.chunk(
                extracted.text,
                chunkSize: size,
                overlap: over
            )

            await MainActor.run {
                indexingProgress = 0.4
                indexingStatus = "Creating chunk metadata..."
            }

            // 3. Build metadata
            let chunkMetadata = textChunks.enumerated().map { (index, chunk) in
                let pageRange = parser.findPageRange(
                    start: chunk.charStart,
                    end: chunk.charEnd,
                    in: extracted.pageTexts
                )

                // Log page range for debugging (first 5 chunks only)
                if index < 5 {
                    if let range = pageRange {
                        print("   📄 Chunk \(index): chars \(chunk.charStart)-\(chunk.charEnd) → pages \(range.start)-\(range.end)")
                    } else {
                        print("   ❌ Chunk \(index): chars \(chunk.charStart)-\(chunk.charEnd) → NO PAGE RANGE!")
                    }
                }

                return DocumentChunkMetadata(
                    chunkId: index,
                    strategy: strategy.rawValue,
                    text: chunk.text,
                    charStart: chunk.charStart,
                    charEnd: chunk.charEnd,
                    estimatedTokens: chunk.estimatedTokens,
                    pageStart: pageRange?.start,
                    pageEnd: pageRange?.end,
                    documentName: url.lastPathComponent
                )
            }

            await MainActor.run {
                indexingProgress = 0.5
                indexingStatus = "Generating embeddings (0/\(chunkMetadata.count))..."
            }

            // 4. Generate embeddings
            print("🔄 [RAGManager] Generating \(chunkMetadata.count) embeddings (\(method.rawValue))...")
            var embeddings: [[Float]] = []

            for (index, chunk) in chunkMetadata.enumerated() {
                let embedding: [Float]

                switch method {
                case .onnx:
                    let embedder = try await getEmbedder()
                    embedding = try await embedder.encode(chunk.text)

                case .mltensor:
                    // Ensure MLTensor model is loaded
                    if mlTensorModel == nil {
                        mlTensorModel = try await Bert.loadModelBundle(
                            from: "sentence-transformers/all-MiniLM-L6-v2"
                        )
                    }

                    let encoded = try mlTensorModel!.encode(chunk.text)
                    embedding = try await encoded.cast(to: Float.self)
                        .shapedArray(of: Float.self)
                        .scalars
                }

                embeddings.append(embedding)

                // Update progress
                let progress = 0.5 + (0.4 * Double(index + 1) / Double(chunkMetadata.count))
                await MainActor.run {
                    indexingProgress = progress
                    indexingStatus = "Generating embeddings (\(index + 1)/\(chunkMetadata.count))..."
                }

                // Log every 100 chunks
                if (index + 1) % 100 == 0 || index + 1 == chunkMetadata.count {
                    print("   \(index + 1)/\(chunkMetadata.count)")
                }
            }

            // 5. Generate summary and title (optional)
            var summary: String? = nil
            var title: String? = nil
            if let llmManager = llmManager {
                await MainActor.run {
                    indexingProgress = 0.9
                    indexingStatus = "Generating summary..."
                }

                print("📝 [RAGManager] Generating document summary...")
                do {
                    summary = try await summarizeDocument(text: extracted.text, llmManager: llmManager)
                    print("✅ [RAGManager] Summary generated: \(summary?.count ?? 0) chars")

                    // Generate title from summary
                    if let summaryText = summary {
                        await MainActor.run {
                            indexingStatus = "Generating title..."
                            indexingProgress = 0.93
                        }

                        print("📝 [RAGManager] Generating document title...")
                        title = try await generateTitle(from: summaryText, llmManager: llmManager)
                        print("✅ [RAGManager] Title generated: '\(title ?? "")'")
                    }
                } catch {
                    print("⚠️ [RAGManager] Summary/title generation failed (non-critical): \(error)")
                    // Use fallback values instead of NULL
                    let filename = url.deletingPathExtension().lastPathComponent
                    title = filename.count > 50 ? String(filename.prefix(50)) + "..." : filename
                    summary = "Document summary unavailable (unsupported language or processing error)"
                    print("   Using fallback title: '\(title ?? "")'")
                }
            }

            await MainActor.run {
                indexingProgress = 0.95
                indexingStatus = "Storing in database..."
            }

            // 6. Store in database
            print("💾 [RAGManager] Storing document in database...")
            let docId = try await database.indexDocument(
                filename: url.lastPathComponent,
                filePath: storedPath,  // Use stored path in app storage
                chunks: chunkMetadata,
                embeddings: embeddings,
                chunkerStrategy: strategy.rawValue,
                embeddingMethod: method.rawValue,
                title: title,
                summary: summary,
                folderId: folderId
            )

            print("✅ [RAGManager] Document indexed successfully with ID: \(docId)")

            // 7. Generate folder summary if document was added to a folder
            if let folderId = folderId, let llm = llmManager {
                print("📝 [RAGManager] Generating folder summary...")
                try? await generateFolderSummary(folderId: folderId, llmManager: llm)
            }

            await MainActor.run {
                indexingProgress = 1.0
                indexingStatus = "Complete!"
                isIndexing = false
            }

            return docId

        } catch {
            print("❌ [RAGManager] Indexing failed: \(error)")
            await MainActor.run {
                isIndexing = false
                indexingStatus = "Failed: \(error.localizedDescription)"
            }
            throw error
        }
    }

    // MARK: - Search

    /// Search across all indexed documents
    func search(query: String, topK: Int = 5) async throws -> [SearchResult] {
        guard isInitialized else {
            throw RAGDatabaseError.notInitialized
        }

        print("🔍 [RAGManager] Searching for: '\(query)' (topK: \(topK))")

        // Generate query embedding using default method
        print("   Generating query embedding using \(defaultEmbeddingMethod.rawValue)...")
        let queryEmbedding: [Float]

        switch defaultEmbeddingMethod {
        case .onnx:
            let embedder = try await getEmbedder()
            queryEmbedding = try await embedder.encode(query)

        case .mltensor:
            if mlTensorModel == nil {
                mlTensorModel = try await Bert.loadModelBundle(
                    from: "sentence-transformers/all-MiniLM-L6-v2"
                )
            }

            let encoded = try mlTensorModel!.encode(query)
            queryEmbedding = try await encoded.cast(to: Float.self)
                .shapedArray(of: Float.self)
                .scalars
        }

        // Search in database
        print("   Performing vector search in database...")
        let results = try await database.search(
            queryEmbedding: queryEmbedding,
            topK: topK
        )

        let rerankOutcome = rerankResults(results, query: query)
        logRerankDiagnostics(
            original: results,
            reranked: rerankOutcome.results,
            query: query,
            keywords: rerankOutcome.keywords,
            applied: rerankOutcome.applied
        )

        print("✅ [RAGManager] Returning \(rerankOutcome.results.count) results after lexical filtering")
        return rerankOutcome.results
    }

    /// Search within a specific document
    func search(query: String, documentId: Int64, topK: Int = 5) async throws -> [SearchResult] {
        guard isInitialized else {
            throw RAGDatabaseError.notInitialized
        }

        // Generate query embedding
        let queryEmbedding: [Float]

        switch defaultEmbeddingMethod {
        case .onnx:
            let embedder = try await getEmbedder()
            queryEmbedding = try await embedder.encode(query)

        case .mltensor:
            if mlTensorModel == nil {
                mlTensorModel = try await Bert.loadModelBundle(
                    from: "sentence-transformers/all-MiniLM-L6-v2"
                )
            }

            let encoded = try mlTensorModel!.encode(query)
            queryEmbedding = try await encoded.cast(to: Float.self)
                .shapedArray(of: Float.self)
                .scalars
        }

        // Search in specific document
        let results = try await database.search(
            queryEmbedding: queryEmbedding,
            topK: topK,
            documentId: documentId
        )

        let rerankOutcome = rerankResults(results, query: query)
        logRerankDiagnostics(
            original: results,
            reranked: rerankOutcome.results,
            query: query,
            keywords: rerankOutcome.keywords,
            applied: rerankOutcome.applied,
            scopeDescription: "document \(documentId)"
        )
        return rerankOutcome.results
    }

    /// Search with ChatContext (scoped to document/folder or global)
    func search(query: String, context: ChatContext, topK: Int = 5) async throws -> [SearchResult] {
        guard isInitialized else {
            throw RAGDatabaseError.notInitialized
        }

        print("🔍 [RAGManager] Searching with context: \(context.displayName)")

        // Generate query embedding
        let queryEmbedding: [Float]

        switch defaultEmbeddingMethod {
        case .onnx:
            let embedder = try await getEmbedder()
            queryEmbedding = try await embedder.encode(query)

        case .mltensor:
            if mlTensorModel == nil {
                mlTensorModel = try await Bert.loadModelBundle(
                    from: "sentence-transformers/all-MiniLM-L6-v2"
                )
            }

            let encoded = try mlTensorModel!.encode(query)
            queryEmbedding = try await encoded.cast(to: Float.self)
                .shapedArray(of: Float.self)
                .scalars
        }

        let rawResults: [SearchResult]

        // Search based on context
        switch context {
        case .assistant:
            // Assistant mode doesn't use RAG - should not reach here
            print("⚠️ [RAGManager] Assistant context does not use RAG")
            rawResults = []
        case .global:
            rawResults = try await database.search(
                queryEmbedding: queryEmbedding,
                topK: topK
            )
        case .document(let id, _, _):
            rawResults = try await database.search(
                queryEmbedding: queryEmbedding,
                topK: topK,
                documentId: id
            )
        case .folder(let id, _, _):
            rawResults = try await database.search(
                queryEmbedding: queryEmbedding,
                topK: topK,
                folderId: id
            )
        case .persona:
            // Personas use their own PersonaRAGTool, not document RAG
            // Return empty results as this shouldn't be called for persona contexts
            print("⚠️ [RAGManager] Persona context should use PersonaRAGTool, not document RAG")
            rawResults = []
        }

        let rerankOutcome = rerankResults(rawResults, query: query)
        logRerankDiagnostics(
            original: rawResults,
            reranked: rerankOutcome.results,
            query: query,
            keywords: rerankOutcome.keywords,
            applied: rerankOutcome.applied,
            scopeDescription: context.displayName
        )
        return rerankOutcome.results
    }

    /// Re-rank semantic search results by requiring lexical matches when possible
    private func rerankResults(_ results: [SearchResult], query: String) -> (results: [SearchResult], keywords: [String], applied: Bool) {
        let keywords = extractKeywords(from: query)
        guard !keywords.isEmpty else {
            return (results, [], false)
        }

        var scored: [(score: Int, originalIndex: Int, result: SearchResult)] = []
        scored.reserveCapacity(results.count)

        for (index, result) in results.enumerated() {
            let text = result.chunk.text.lowercased()
            let score = keywords.reduce(0) { partialResult, keyword in
                text.contains(keyword) ? partialResult + 1 : partialResult
            }
            scored.append((score, index, result))
        }

        let matches = scored.filter { $0.score > 0 }

        guard !matches.isEmpty else {
            return ([], keywords, true)
        }

        let sortedMatches = matches.sorted { lhs, rhs in
            if lhs.score == rhs.score {
                return lhs.originalIndex < rhs.originalIndex
            }
            return lhs.score > rhs.score
        }

        return (sortedMatches.map { $0.result }, keywords, true)
    }

    /// Log diagnostics for lexical re-ranking so we know when semantic hits were dropped
    private func logRerankDiagnostics(
        original: [SearchResult],
        reranked: [SearchResult],
        query: String,
        keywords: [String],
        applied: Bool,
        scopeDescription: String? = nil
    ) {
        let scopeText = scopeDescription.map { " (\($0))" } ?? ""

        guard !original.isEmpty else {
            print("   [RAGManager] No results to filter\(scopeText)")
            return
        }

        if !applied {
            print("   [RAGManager] Lexical filter skipped for '\(query)'\(scopeText) (query too short or no keywords)")
            return
        }

        if reranked.isEmpty {
            let keywordList = keywords.joined(separator: ", ")
            print("   [RAGManager] ⚠️ Lexical filter removed all results for '\(query)'\(scopeText). Keywords: [\(keywordList)]")
            return
        }

        if reranked.count < original.count {
            print("   [RAGManager] Filtered \(original.count - reranked.count) semantic-only chunk(s) for '\(query)'\(scopeText)")
        }

        let originalIDs = original.map { $0.chunk.id }
        let rerankedIDs = reranked.map { $0.chunk.id }
        if originalIDs != rerankedIDs && rerankedIDs.count == originalIDs.count {
            print("   [RAGManager] Reordered results based on lexical relevance for '\(query)'\(scopeText)")
        }
    }

    private func extractKeywords(from query: String) -> [String] {
        let tokens = query
            .lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count >= 3 }

        let filtered = tokens.filter { !Self.lexicalStopWords.contains($0) }

        if filtered.isEmpty {
            return tokens
        }

        return filtered
    }

    // MARK: - Document Summarization

    private static let BRIEF_SUMMARY_CHUNKS = 3  // Only summarize first 3 chunks for speed

    /// Generate a brief summary (first 3 chunks only) - fast for initial indexing
    func summarizeDocument(text: String, llmManager: FoundationLLMManager) async throws -> String {
        return try await summarizeDocument(text: text, llmManager: llmManager, briefMode: true)
    }

    /// Generate a full summary (all chunks) - comprehensive but slower
    func summarizeDocumentFull(text: String, llmManager: FoundationLLMManager) async throws -> String {
        return try await summarizeDocument(text: text, llmManager: llmManager, briefMode: false)
    }

    private func summarizeDocument(text: String, llmManager: FoundationLLMManager, briefMode: Bool) async throws -> String {
        print("📝 [RAGManager] Starting document summarization (\(briefMode ? "BRIEF" : "FULL"))...")

        let maxChunkChars = 10000  // ~3000 tokens worth of text per chunk

        // If document is short enough, summarize directly
        if text.count <= maxChunkChars {
            print("   Document is short (\(text.count) chars), summarizing directly")
            return try await summarizeSingleChunk(text: text, llmManager: llmManager)
        }

        // Split into manageable chunks
        let allChunks = splitTextForSummarization(text, maxChars: maxChunkChars)

        // In brief mode, only use first 3 chunks
        let chunks = briefMode ? Array(allChunks.prefix(Self.BRIEF_SUMMARY_CHUNKS)) : allChunks

        print("   Split into \(allChunks.count) total chunks")
        if briefMode {
            print("   📋 Brief mode: Using only first \(chunks.count) chunks for speed")
        } else {
            print("   📚 Full mode: Summarizing all \(chunks.count) chunks")
        }

        // Summarize each chunk
        var chunkSummaries: [String] = []
        for (index, chunk) in chunks.enumerated() {
            await MainActor.run {
                indexingStatus = "Summarizing section \(index + 1) of \(chunks.count)..."
                indexingProgress = 0.9 + (0.05 * Double(index) / Double(chunks.count))
            }

            let summary = try await summarizeSingleChunk(text: chunk, llmManager: llmManager)
            chunkSummaries.append(summary)
            print("   ✓ Summarized chunk \(index + 1)/\(chunks.count)")
        }

        // If we have many chunk summaries, combine them into a final summary
        if chunkSummaries.count > 1 {
            await MainActor.run {
                indexingStatus = "Creating final summary..."
                indexingProgress = 0.95
            }

            let combinedSummaries = chunkSummaries.enumerated().map { index, summary in
                "Section \(index + 1): \(summary)"
            }.joined(separator: "\n\n")

            let finalSummary = try await combineFinalSummary(
                summaries: combinedSummaries,
                llmManager: llmManager
            )

            print("✅ [RAGManager] Final summary generated (\(finalSummary.count) chars)")
            return finalSummary
        }

        // Single chunk summary
        return chunkSummaries[0]
    }

    private func summarizeSingleChunk(text: String, llmManager: FoundationLLMManager) async throws -> String {
        let prompt = """
        Summarize the following document excerpt concisely in 3-5 sentences. \
        Focus on the main ideas, key findings, and important details.

        Document excerpt:
        \(text)
        """

        // Create temporary session for summarization (no tools)
        let session = LanguageModelSession(instructions: "You are a helpful assistant that creates brief, accurate summaries.")

        do {
            let response = try await session.respond(to: prompt)
            return response.content.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
        } catch {
            print("❌ [RAGManager] Summary generation failed: \(error)")
            throw error
        }
    }

    private func combineFinalSummary(summaries: String, llmManager: FoundationLLMManager) async throws -> String {
        // Estimate token count (rough: 1 token ≈ 4 chars)
        let estimatedTokens = summaries.count / 4
        let maxSafeTokens = 3000  // Leave room for prompt (~500 tokens) + response (~500 tokens)

        print("   Combined summaries: ~\(estimatedTokens) tokens")

        // If summaries fit in context, combine normally
        if estimatedTokens <= maxSafeTokens {
            return try await performFinalCombination(summaries: summaries)
        }

        // Otherwise, use hierarchical combination
        print("   Too many summaries (\(estimatedTokens) tokens), using hierarchical combination...")

        // Split summaries into batches that fit
        let summaryLines = summaries.components(separatedBy: "\n\n")
        var batches: [[String]] = []
        var currentBatch: [String] = []
        var currentBatchTokens = 0

        for line in summaryLines {
            let lineTokens = line.count / 4
            if currentBatchTokens + lineTokens > maxSafeTokens && !currentBatch.isEmpty {
                batches.append(currentBatch)
                currentBatch = [line]
                currentBatchTokens = lineTokens
            } else {
                currentBatch.append(line)
                currentBatchTokens += lineTokens
            }
        }
        if !currentBatch.isEmpty {
            batches.append(currentBatch)
        }

        print("   Split into \(batches.count) batches for hierarchical combination")

        // Combine each batch
        var intermediateSummaries: [String] = []
        for (index, batch) in batches.enumerated() {
            print("   Combining batch \(index + 1)/\(batches.count)...")
            let batchText = batch.joined(separator: "\n\n")
            let summary = try await performFinalCombination(summaries: batchText)
            intermediateSummaries.append(summary)
        }

        // If we still have multiple summaries, combine them
        if intermediateSummaries.count > 1 {
            print("   Final combination of \(intermediateSummaries.count) intermediate summaries...")
            let finalCombined = intermediateSummaries.joined(separator: "\n\n")
            return try await performFinalCombination(summaries: finalCombined)
        } else {
            return intermediateSummaries.first ?? ""
        }
    }

    private func performFinalCombination(summaries: String) async throws -> String {
        let prompt = """
        Below are summaries of different sections of a document. \
        Combine them into a cohesive overall summary (5-7 sentences). \
        Maintain the key information from each section.

        Section summaries:
        \(summaries)
        """

        let session = LanguageModelSession(instructions: "You are a helpful assistant that creates brief, accurate summaries.")

        do {
            let response = try await session.respond(to: prompt)
            return response.content.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
        } catch {
            print("❌ [RAGManager] Summary combination failed: \(error)")
            throw error
        }
    }

    private func generateTitle(from summary: String, llmManager: FoundationLLMManager) async throws -> String {
        let prompt = """
        Based on the following document summary, create a concise title of 2-5 words. \
        The title should capture the main topic or theme. \
        Return ONLY the title, without quotes or extra text.

        Summary:
        \(summary)
        """

        let session = LanguageModelSession(instructions: "You are a helpful assistant that creates concise, descriptive titles.")

        do {
            let response = try await session.respond(to: prompt)
            let title = response.content.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)

            // Remove quotes if the LLM added them
            let cleanTitle = title.replacingOccurrences(of: "\"", with: "")
                .replacingOccurrences(of: "'", with: "")

            return cleanTitle
        } catch {
            print("❌ [RAGManager] Title generation failed: \(error)")
            throw error
        }
    }

    private func splitTextForSummarization(_ text: String, maxChars: Int) -> [String] {
        var chunks: [String] = []
        var currentChunk = ""

        // Split by paragraphs first
        let paragraphs = text.components(separatedBy: "\n\n")

        for paragraph in paragraphs {
            if (currentChunk.count + paragraph.count) > maxChars && !currentChunk.isEmpty {
                chunks.append(currentChunk)
                currentChunk = paragraph
            } else {
                if !currentChunk.isEmpty {
                    currentChunk += "\n\n"
                }
                currentChunk += paragraph
            }
        }

        if !currentChunk.isEmpty {
            chunks.append(currentChunk)
        }

        return chunks
    }

    // MARK: - Document Management

    func getAllDocuments() async throws -> [StoredDocument] {
        guard isInitialized else {
            throw RAGDatabaseError.notInitialized
        }

        return try await database.getAllDocuments()
    }

    func deleteDocument(id: Int64) async throws {
        guard isInitialized else {
            throw RAGDatabaseError.notInitialized
        }

        try await database.deleteDocument(id: id)
    }

    func clearOrphanedDocuments() async throws {
        guard isInitialized else {
            throw RAGDatabaseError.notInitialized
        }

        try await database.clearOrphanedDocuments()
    }

    /// Vacuum database to reclaim space after deletions
    func vacuum() async throws {
        guard isInitialized else {
            throw RAGDatabaseError.notInitialized
        }

        try await database.vacuum()
    }

    func getStats() async throws -> DatabaseStats {
        guard isInitialized else {
            throw RAGDatabaseError.notInitialized
        }

        return try await database.getStats()
    }

    /// Regenerate summary for an existing document
    func regenerateSummary(documentId: Int64, fullMode: Bool, llmManager: FoundationLLMManager) async throws {
        guard isInitialized else {
            throw RAGDatabaseError.notInitialized
        }

        print("🔄 [RAGManager] Regenerating summary for document \(documentId) (mode: \(fullMode ? "FULL" : "BRIEF"))...")

        // Get document
        let documents = try await database.getAllDocuments()
        guard let document = documents.first(where: { $0.id == documentId }) else {
            throw RAGDatabaseError.documentNotFound
        }

        // Read PDF file
        let url = URL(fileURLWithPath: document.filePath)
        let parser = PDFParser()
        let extracted = try parser.extractText(from: url)

        // Generate new summary
        let summary: String
        if fullMode {
            summary = try await summarizeDocumentFull(text: extracted.text, llmManager: llmManager)
        } else {
            summary = try await summarizeDocument(text: extracted.text, llmManager: llmManager)
        }

        print("✅ [RAGManager] New summary generated (\(summary.count) chars)")

        // Generate new title from summary
        let title = try await generateTitle(from: summary, llmManager: llmManager)
        print("✅ [RAGManager] New title generated: '\(title)'")

        // Update database
        try await database.updateDocumentSummary(
            documentId: documentId,
            title: title,
            summary: summary
        )

        print("✅ [RAGManager] Summary updated in database")
    }

    // MARK: - Folder Management

    /// Get all folders
    func getAllFolders() async throws -> [Folder] {
        guard isInitialized else {
            throw RAGDatabaseError.notInitialized
        }

        return try await database.getAllFolders()
    }

    /// Get all PDF explanations
    func getAllExplanations() async throws -> [StoredExplanation] {
        guard isInitialized else {
            throw RAGDatabaseError.notInitialized
        }

        return try await database.getAllExplanations()
    }

    /// Save a PDF explanation
    func saveExplanation(
        documentId: Int64,
        documentName: String,
        explanationText: String,
        audioFilePath: String,
        audioDuration: Double,
        voiceId: String
    ) async throws -> Int64 {
        guard isInitialized else {
            throw RAGDatabaseError.notInitialized
        }

        return try await database.saveExplanation(
            documentId: documentId,
            documentName: documentName,
            explanationText: explanationText,
            audioFilePath: audioFilePath,
            audioDuration: audioDuration,
            voiceId: voiceId
        )
    }

    /// Delete a PDF explanation
    func deleteExplanation(id: Int64) async throws {
        guard isInitialized else {
            throw RAGDatabaseError.notInitialized
        }

        try await database.deleteExplanation(id: id)
    }

    /// Create a new folder
    func createFolder(name: String, color: String? = nil, icon: String? = nil) async throws -> Int64 {
        guard isInitialized else {
            throw RAGDatabaseError.notInitialized
        }

        return try await database.createFolder(name: name, color: color, icon: icon)
    }

    /// Move document to folder (and update folder summary)
    func moveDocumentToFolder(documentId: Int64, folderId: Int64?, llmManager: FoundationLLMManager?) async throws {
        guard isInitialized else {
            throw RAGDatabaseError.notInitialized
        }

        // Get current document to check old folder
        let documents = try await database.getAllDocuments()
        guard let document = documents.first(where: { $0.id == documentId }) else {
            return
        }
        let oldFolderId = document.folderId

        // Move document
        try await database.moveDocumentToFolder(documentId: documentId, folderId: folderId)

        // Update folder summaries if LLM available
        if let llm = llmManager {
            // Update old folder summary
            if let oldId = oldFolderId {
                try? await generateFolderSummary(folderId: oldId, llmManager: llm)
            }

            // Update new folder summary
            if let newId = folderId {
                try? await generateFolderSummary(folderId: newId, llmManager: llm)
            }
        }
    }

    /// Delete folder (documents become uncategorized)
    func deleteFolder(id: Int64) async throws {
        guard isInitialized else {
            throw RAGDatabaseError.notInitialized
        }

        try await database.deleteFolder(id: id)
    }

    /// Delete folder AND all its documents (with full cleanup)
    func deleteFolderWithDocuments(id: Int64) async throws {
        guard isInitialized else {
            throw RAGDatabaseError.notInitialized
        }

        try await database.deleteFolderWithDocuments(id: id)
    }

    /// Get count of documents in a folder
    func getDocumentCountInFolder(folderId: Int64) async throws -> Int {
        guard isInitialized else {
            throw RAGDatabaseError.notInitialized
        }

        return try await database.getDocumentCountInFolder(folderId: folderId)
    }

    /// Get documents in a folder
    func getDocumentsInFolder(folderId: Int64?) async throws -> [StoredDocument] {
        guard isInitialized else {
            throw RAGDatabaseError.notInitialized
        }

        return try await database.getDocumentsInFolder(folderId: folderId)
    }

    /// Generate folder summary from all document summaries
    func generateFolderSummary(folderId: Int64, llmManager: FoundationLLMManager) async throws {
        print("📝 [RAGManager] Generating summary for folder ID: \(folderId)")

        // Get all documents in folder
        let documents = try await database.getDocumentsInFolder(folderId: folderId)

        guard !documents.isEmpty else {
            print("   Folder is empty, skipping summary generation")
            return
        }

        // Collect document summaries
        let docSummaries = documents.compactMap { $0.summary }

        guard !docSummaries.isEmpty else {
            print("   No document summaries available, skipping folder summary")
            return
        }

        // Create prompt to combine summaries
        let combinedText = docSummaries.enumerated().map { (index, summary) in
            "\(index + 1). \(documents[index].filename): \(summary)"
        }.joined(separator: "\n\n")

        let prompt = """
        Create a brief summary (2-3 sentences) of this folder based on the summaries of its documents.
        Focus on the common themes and main topics across all documents.

        Documents (\(documents.count)):
        \(combinedText)

        Folder summary:
        """

        // Generate summary using LLM
        guard let session = llmManager.session else {
            print("⚠️ [RAGManager] LLM session not available")
            return
        }

        let response = try await session.respond(to: prompt)
        let folderSummary = response.content.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)

        // Update database
        try await database.updateFolderSummary(folderId: folderId, summary: folderSummary)

        print("✅ [RAGManager] Folder summary generated (\(folderSummary.count) chars)")
    }

    // MARK: - Tool Call Logging

    /// Log a tool call for UI display
    func logToolCall(query: String, topK: Int, results: [SearchResult]) {
        let log = ToolCallLog(
            timestamp: Date(),
            query: query,
            topK: topK,
            results: results
        )
        toolCallHistory.append(log)

        let docCount = Set(results.map { $0.document.id }).count
        print("📞 [RAGManager] Tool call logged: '\(query)' (topK: \(topK), found \(results.count) chunks from \(docCount) docs)")

        // Keep only last 50 calls
        if toolCallHistory.count > 50 {
            toolCallHistory.removeFirst(toolCallHistory.count - 50)
        }
    }

    /// Clear tool call history
    func clearToolCallHistory() {
        toolCallHistory.removeAll()
        print("🗑️ [RAGManager] Tool call history cleared")
    }
}
