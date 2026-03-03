//
//  RAGTool.swift
//  RAG Tool for FoundationModels
//
//  Allows LLM to search indexed documents via tool calling
//

import Foundation
import FoundationModels

@available(iOS 26.0, *)
/// Tool that enables LLM to search indexed documents
struct RAGTool: Tool {
    typealias Output = String
    
    let name = "retrieveChunks"
    
    let description = """
    Search indexed documents for relevant information about a topic. \
    Use this when the user asks about content in their uploaded PDFs or documents. \
    Returns the most relevant text chunks with page numbers.
    """
    
    // Arguments schema
    @available(iOS 26.0, *)
    @Generable
    struct Arguments {
        @Guide(description: "The search query - what information to find in the documents")
        let query: String
        
        @Guide(description: "Number of results to return (default configurable, min 3, max 10)")
        let topK: Int?
    }
    
    private let ragManager: RAGManager
    private let defaultTopK: Int
    private let context: ChatContext
    
    /// Initialize with RAGManager instance and optional context
    init(ragManager: RAGManager, context: ChatContext = .global, defaultTopK: Int = 5) {
        self.ragManager = ragManager
        self.context = context
        self.defaultTopK = min(max(defaultTopK, 3), 10)  // Clamp 3-10
        print("🔧 [RAGTool] Initialized with RAG manager (context: \(context.displayName), default topK: \(self.defaultTopK))")
    }
    
    /// Execute search when LLM calls this tool
    func call(arguments: Arguments) async throws -> String {
        let topK = arguments.topK ?? defaultTopK  // Use configured default
        let limitedTopK = min(max(topK, 3), 10)  // Clamp between 3-10
        
        print("ragtool: query: \"\(arguments.query)\" topK: \(limitedTopK)")

        // Perform search with context
        let startTime = Date()
        
        do {
            let results = try await ragManager.search(query: arguments.query, context: context, topK: limitedTopK)
            
            // Log to RAGManager for UI display (with results)
            await MainActor.run {
                ragManager.logToolCall(query: arguments.query, topK: limitedTopK, results: results)
            }
            
            let elapsed = Date().timeIntervalSince(startTime)
            print("ragtool: found \(results.count) results in \(String(format: "%.2f", elapsed))s")
            
            // Log detailed chunk information for debugging
            print("ragtool: retrieved chunks:")
            for (index, result) in results.enumerated() {
                let pageInfo = if let start = result.chunk.pageStart, let end = result.chunk.pageEnd {
                    "pages \(start)-\(end)"
                } else if let start = result.chunk.pageStart {
                    "page \(start)"
                } else {
                    "no page info"
                }
                let sanitizedText = result.chunk.text
                    .replacingOccurrences(of: "\n", with: " ")
                    .replacingOccurrences(of: "\r", with: " ")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                print("   [\(index + 1)] \(result.document.filename) | \(pageInfo) | similarity: \(Int(result.similarity * 100))%")
                print("       chunk_id: \(result.chunk.id), doc_id: \(result.chunk.documentId)")
                print("       text: \(sanitizedText)")
            }
            
            // Format results for LLM
            guard !results.isEmpty else {
                return """
                No relevant information found in indexed documents for: "\(arguments.query)"
                
                Note: This search looked across all indexed PDFs. If you expected results, \
                the documents may not contain this information, or they haven't been indexed yet.
                """
            }
            
            // Build formatted response
            var response = """
            Found \(results.count) relevant chunk(s) for "\(arguments.query)":
            
            
            """
            
            for (index, result) in results.enumerated() {
                let chunkNumber = index + 1
                let score = Int(result.similarity * 100)
                
                let pageInfo = if let page = result.chunk.pageStart {
                    "Page \(page)"
                } else {
                    "No page info"
                }
                
                let docName = result.document.filename
                
                response += """
                [\(chunkNumber)] \(docName) - \(pageInfo) (relevance: \(score)%)
                \(result.chunk.text)
                
                
                """
            }
            
            response += """
            ---
            Tips for citing:
            - Reference the document name and page number
            - Use phrases like "According to \(results[0].document.filename) (page \(results[0].chunk.pageStart ?? 0))..."
            - Synthesize information from multiple chunks if relevant
            """
            
            return response
            
        } catch {
            print("❌ [RAGTool] Search failed: \(error)")
            return "Error searching documents: \(error.localizedDescription)"
        }
    }
}

// Note: initializeSessionWithRAG is implemented in LLMProviding conforming types
// as part of the LLMProvidingWithRAG protocol conformance
