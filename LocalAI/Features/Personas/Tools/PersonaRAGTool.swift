//
//  PersonaRAGTool.swift
//  PersonaBuilder Integration
//
//  Tool for LLM to retrieve persona memories via RAG
//

import Foundation
import FoundationModels

@available(iOS 26.0, *)
/// Tool that enables persona LLM to search its own memories
struct PersonaRAGTool: Tool {
    typealias Output = String

    let name = "retrievePersonaMemories"

    let description = """
    Search your memories for relevant information about past conversations or experiences. \
    Use this when the user asks about something you said or did in the past. \
    Returns the most relevant conversation chunks or book sections with timeframes.
    """

    // Arguments schema
    @available(iOS 26.0, *)
    @Generable
    struct Arguments {
        @Guide(description: "What to search for in your memories - describe the topic, event, or conversation")
        let query: String

        @Guide(description: "Number of memory chunks to retrieve (default 5, min 3, max 10)")
        let topK: Int?
    }

    private let personaManager: PersonaManager
    private let personaId: Int64
    private let defaultTopK: Int

    /// Initialize with PersonaManager and persona ID
    init(personaManager: PersonaManager, personaId: Int64, defaultTopK: Int = 5) {
        self.personaManager = personaManager
        self.personaId = personaId
        self.defaultTopK = min(max(defaultTopK, 3), 10)  // Clamp 3-10
        let finalTopK = self.defaultTopK
        LogtailLogger.shared.debug("🔧 Initialized for persona ID: \(personaId) (default topK: \(finalTopK))", category: "persona.rag")
    }

    /// Execute memory search when LLM calls this tool
    func call(arguments: Arguments) async throws -> String {
        let topK = arguments.topK ?? defaultTopK
        let limitedTopK = min(max(topK, 3), 10)  // Clamp between 3-10

        LogtailLogger.shared.info("🧠 Searching memories: \"\(arguments.query)\" topK: \(limitedTopK)", category: "persona.rag")

        let startTime = Date()

        do {
            let results = try await personaManager.search(
                personaId: personaId,
                query: arguments.query,
                topK: limitedTopK
            )

            let elapsed = Date().timeIntervalSince(startTime)
            LogtailLogger.shared.info("🧠 Found \(results.count) memories in \(String(format: "%.2f", elapsed))s", category: "persona.rag")

            // Log detailed results for debugging
            for (index, result) in results.enumerated() {
                let timeframe = result.dateRange ?? "unknown time"
                let fullText = result.chunk.text.replacingOccurrences(of: "\n", with: " ↵ ")
                LogtailLogger.shared.debug("   [\(index + 1)] \(timeframe) | similarity: \(Int(result.similarity * 100))% | distance: \(String(format: "%.3f", result.distance))", category: "persona.rag")
                LogtailLogger.shared.debug("       TEXT: \(fullText)", category: "persona.rag")
            }

            // Format results for LLM
            guard !results.isEmpty else {
                return """
                I don't have any clear memories about "\(arguments.query)".

                This might be because:
                - I haven't talked about this topic before
                - The conversation happened but isn't in my available memories
                - The query doesn't match how I would describe this
                """
            }

            // Build formatted response
            var response = """
            I found \(results.count) relevant memor\(results.count == 1 ? "y" : "ies") about "\(arguments.query)":


            """

            for (index, result) in results.enumerated() {
                let memoryNumber = index + 1
                let score = Int(result.similarity * 100)
                let timeframe = result.dateRange ?? "sometime in the past"

                response += """
                Memory [\(memoryNumber)] - \(timeframe) (confidence: \(score)%)
                \(result.chunk.text)


                """
            }

            response += """
            ---
            Note: Base your response on these memories. If they don't fully answer the question, \
            acknowledge what you do remember and what you're uncertain about.
            """

            return response

        } catch {
            print("❌ [PersonaRAGTool] Memory search failed: \(error)")
            return "I'm having trouble accessing my memories right now: \(error.localizedDescription)"
        }
    }
}
