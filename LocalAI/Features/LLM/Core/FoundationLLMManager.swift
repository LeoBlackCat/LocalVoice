//
//  FoundationLLMManager.swift
//  LLM wrapper for Apple FoundationModels
//
//  Manages conversation sessions with personality presets
//

import Foundation
import FoundationModels

/// Manager for Apple's FoundationModels (LanguageModelSession)
@available(iOS 26.0, *)
@MainActor
@Observable
class FoundationLLMManager: LLMProvidingWithRAG {

    // MARK: - Personality Presets

    enum Personality: String, CaseIterable, Codable {
        case helpful
        case witty
        case professional
        case concise
        case custom

        var displayName: String {
            switch self {
            case .helpful: return "Helpful"
            case .witty: return "Witty"
            case .professional: return "Professional"
            case .concise: return "Concise"
            case .custom: return "Custom"
            }
        }

        var systemInstructions: String {
            switch self {
            case .helpful:
                return """
                You are a helpful voice assistant. Keep responses concise and conversational \
                since they will be spoken aloud. Aim for 2-3 sentences per response. \
                Be friendly and natural. Avoid long lists or technical jargon unless asked.
                """

            case .witty:
                return """
                You are a witty and playful assistant with a good sense of humor. \
                Keep responses short, punchy, and entertaining. Add light jokes when appropriate. \
                Stay helpful while being fun. 2-3 sentences max.
                """

            case .professional:
                return """
                You are a professional assistant focused on clarity and accuracy. \
                Provide concise, well-structured responses. Maintain a formal but friendly tone. \
                Keep responses brief and to the point. 2-3 sentences.
                """

            case .concise:
                return """
                You are ultra-concise. Every response must be 1-2 sentences maximum. \
                Get straight to the point. No elaboration unless asked. Brief is best.
                """

            case .custom:
                return "" // Will be set by user
            }
        }

        var description: String {
            switch self {
            case .helpful:
                return "Friendly and natural, 2-3 sentences"
            case .witty:
                return "Playful with humor, short responses"
            case .professional:
                return "Formal but friendly, clear and accurate"
            case .concise:
                return "Ultra-brief, 1-2 sentences max"
            case .custom:
                return "User-defined personality"
            }
        }
    }

    // MARK: - Observable State

    var currentPersonality: Personality = .helpful
    var customInstructions: String = ""
    var temperature: Double = 0.7
    var isAvailable: Bool = false
    var errorMessage: String?
    var conversationHistory: [ConversationMessage] = []
    var onContextReset: ((String) -> Void)?

    // Context management
    var estimatedTokens: Int = 0
    var contextUsagePercent: Double = 0.0
    var isCompacting: Bool = false
    var lastCompactionTime: Date?

    // Memory extraction
    var extractedMemory: String = ""
    var lastMemoryExtractionTime: Date?

    // RAG settings
    var ragTopK: Int = 5  // Number of chunks to retrieve (3-10)

    // MARK: - Internal State

    internal var session: LanguageModelSession?
    private let maxHistoryEntries: Int = 50

    // RAG support tracking
    internal var ragManagerReference: RAGManager?
    internal var isRAGEnabled: Bool = false
    private var pendingRagResults: [SearchResult] = []  // Store results from last RAG tool call

    // Context limits (FoundationModels actual limit)
    private let maxContextTokens: Int = 4096  // Actual FoundationModels context window
    private let compactionThreshold: Double = 0.8  // Compact at 80%
    private let memoryExtractionInterval: Int = 10  // Extract every 10 messages

    // MARK: - Initialization

    init() {
        print("🤖 [LLM] Initializing FoundationLLMManager")
        checkAvailability()
        //seedRandomHistoryIfNeeded()
    }
    
    private func seedRandomHistoryIfNeeded() {
        guard conversationHistory.isEmpty else { return }

        let sampleUserPrompts = [
            "What's the weather like today?",
            "Tell me a fun fact!",
            "Any tips for staying productive?",
            "What's a good book to read?",
            "How do I brew better coffee?",
            "What's new in iOS lately?",
            "Help me plan a 3-day trip.",
            "Explain quantum computing simply.",
            "What's a quick healthy dinner?",
            "How do I improve my sleep?"
        ]

        let sampleAssistantReplies = [
            "It's sunny with a light breeze. Great day for a walk!",
            "Octopuses have three hearts and blue blood.",
            "Use time blocks and batch similar tasks to stay focused.",
            "Try 'Project Hail Mary' by Andy Weir—fast-paced and clever.",
            "Use fresh beans, a consistent grind, and the right water temp.",
            "Apple added improvements to widgets and SwiftUI this cycle.",
            "Start with highlights, local food, and one unique activity daily.",
            "Think of it as tiny building blocks that can be in multiple states at once.",
            "Stir-fry veggies and tofu with garlic and soy—ready in 15 minutes.",
            "Keep a consistent schedule, reduce screens before bed, and keep it cool."
        ]

        var seeded: [ConversationMessage] = []
        let now = Date()

        // Alternate user and assistant messages
        for i in 0..<50 {
            let isUser = i % 2 == 0
            if isUser {
                let text = sampleUserPrompts.randomElement() ?? "Hello?"
                seeded.append(ConversationMessage(role: .user,
                                                  content: text,
                                                  timestamp: now.addingTimeInterval(TimeInterval(-600 + i * 10))))
            } else {
                let text = sampleAssistantReplies.randomElement() ?? "Sure! How can I help?"
                seeded.append(ConversationMessage(role: .assistant,
                                                  content: text,
                                                  timestamp: now.addingTimeInterval(TimeInterval(-600 + i * 10))))
            }
        }

        conversationHistory = seeded
        updateContextUsage()
    }

    /// Check if FoundationModels is available on this device
    func checkAvailability() {
        print("🔍 [LLM] Checking FoundationModels availability")

        switch SystemLanguageModel.default.availability {
        case .available:
            isAvailable = true
            errorMessage = nil
            print("✅ [LLM] FoundationModels available")

        case .unavailable(.appleIntelligenceNotEnabled):
            isAvailable = false
            errorMessage = "Enable Foundation Models in settings"
            print("⚠️ [LLM] Apple Intelligence not enabled")

        case .unavailable(.modelNotReady):
            isAvailable = false
            errorMessage = "Foundation Models not ready, please wait or restart"
            print("⚠️ [LLM] Model not ready")

        case .unavailable(.deviceNotEligible):
            isAvailable = false
            errorMessage = "Device not eligible for Foundation Models"
            print("❌ [LLM] Device not eligible")

        case .unavailable(let other):
            isAvailable = false
            errorMessage = "Foundation Models unavailable: \(other)"
            print("❌ [LLM] Unavailable: \(other)")
        }
    }

    // MARK: - Session Management

    /// Initialize or reset the conversation session
    func initializeSession(personality: Personality? = nil) {
        print("🔄 [LLM] Initializing session")

        let selectedPersonality = personality ?? currentPersonality
        let instructions = selectedPersonality == .custom ? customInstructions : selectedPersonality.systemInstructions

        guard !instructions.isEmpty else {
            print("⚠️ [LLM] Empty instructions for personality: \(selectedPersonality.displayName)")
            errorMessage = "Custom personality requires instructions"
            return
        }

        // Inject current date/time into instructions
        let currentDateTime = formatCurrentDateTime()
        let enhancedInstructions = """
        \(instructions)

        IMPORTANT: Current date and time: \(currentDateTime)
        Always use this as the reference for "today", "now", "current", etc.
        """

        print("📝 [LLM] Creating session with personality: \(selectedPersonality.displayName)")
        print("   Instructions: \(instructions)...")
        print("   📅 Injected current date: \(currentDateTime)")

        session = LanguageModelSession(instructions: enhancedInstructions)

        conversationHistory.removeAll()
        errorMessage = nil

        // Clear RAG tracking (session initialized without RAG)
        ragManagerReference = nil
        isRAGEnabled = false

        // Reset context tracking
        updateContextUsage()

        print("✅ [LLM] Session initialized")
    }

    /// Switch personality (creates new session)
    func switchPersonality(to personality: Personality) {
        print("🔄 [LLM] Switching personality from \(currentPersonality.displayName) to \(personality.displayName)")
        currentPersonality = personality
        initializeSession(personality: personality)
    }

    /// Reset conversation (keeps personality)
    func resetConversation() {
        print("🗑️ [LLM] Resetting conversation")
        initializeSession(personality: currentPersonality)
    }

    /// Initialize session with RAG support and context scoping (protocol conformance)
    func initializeSessionWithRAG(
        ragManager: RAGManager,
        context: ChatContext = .global
    ) {
        initializeSessionWithRAG(ragManager: ragManager, context: context, customRAGTool: nil)
    }

    /// Initialize session with RAG support and optional custom RAG tool (extended version)
    func initializeSessionWithRAG(
        ragManager: RAGManager,
        context: ChatContext = .global,
        customRAGTool: (any Tool)? = nil
    ) {
        print("🔄 [LLM] Initializing session with RAG support, context: \(context.displayName)")

        let instructions = currentPersonality == .custom ? customInstructions : currentPersonality.systemInstructions

        guard !instructions.isEmpty else {
            print("⚠️ [LLM] Empty instructions for personality: \(currentPersonality.displayName)")
            errorMessage = "Custom personality requires instructions"
            return
        }

        // Inject current date/time and RAG instructions
        let currentDateTime = formatCurrentDateTime()

        // Only add RAG instructions if context uses RAG
        let ragInstructions: String
        if context.usesRAG && customRAGTool == nil {
            ragInstructions = """

            You have access to the user's indexed documents via the retrieveChunks tool.
            When asked about content in their PDFs or documents, use retrieveChunks to search for relevant information.
            Always cite sources with document name and page number when referencing document content.
            """
        } else {
            ragInstructions = ""
        }

        let enhancedInstructions = """
        \(instructions)

        IMPORTANT: Current date and time: \(currentDateTime)
        Always use this as the reference for "today", "now", "current", etc.

        \(context.contextDescription)\(ragInstructions)
        """

        print("📝 [LLM] Creating session with personality: \(currentPersonality.displayName)")
        print("   Context: \(context.displayName) \(context.isScoped ? "(scoped)" : "") \(context.usesRAG ? "(RAG)" : "(no RAG)")")
        print("   📅 Injected current date: \(currentDateTime)")

        // Store RAG reference for context overflow recovery
        ragManagerReference = ragManager
        isRAGEnabled = context.usesRAG

        // Create session with appropriate tools based on context
        let tools: [any Tool]

        if !context.usesRAG {
            // Assistant mode: No RAG tool
            tools = []
            print("   🔧 Tools: none (assistant mode - no RAG)")
        } else {
            // Scoped chat: RAG only
            let ragTool: any Tool = customRAGTool ?? RAGTool(ragManager: ragManager, context: context, defaultTopK: ragTopK)
            tools = [ragTool]
            print("   🔧 Tools: RAG only")
        } 

        session = LanguageModelSession(
            tools: tools,
            instructions: enhancedInstructions
        )

        conversationHistory.removeAll()
        errorMessage = nil
        updateContextUsage()

        print("✅ [LLM] Session initialized\(context.usesRAG ? " with RAG support" : "")")
    }

    // MARK: - Message Handling

    /// Send message and get response
    func respond(to userInput: String) async throws -> (text: String, sources: [SourceCitation]?) {
        return try await respondInternal(to: userInput, shouldAppendUserMessage: true)
    }

    private func respondInternal(to userInput: String, shouldAppendUserMessage: Bool) async throws -> (text: String, sources: [SourceCitation]?) {
        if shouldAppendUserMessage {
            LogtailLogger.shared.debug("📤 Sending message: \"\(userInput.prefix(100))...\"", category: "foundation.llm")
        } else {
            LogtailLogger.shared.debug("🔄 Retrying message after context reset", category: "foundation.llm")
        }

        guard isAvailable else {
            let error = "FoundationModels not available on this device"
            print("❌ [LLM] \(error)")
            throw LLMError.notAvailable(error)
        }

        guard !userInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            print("⚠️ [LLM] Empty input")
            throw LLMError.emptyInput
        }

        // Initialize session if needed
        if session == nil {
            print("⚠️ [LLM] Session not initialized, creating new session")
            initializeSession()
        }

        guard let session = session else {
            throw LLMError.sessionNotInitialized
        }

        // Add user message to history unless we're retrying the same input
        if shouldAppendUserMessage {
            let userMessage = ConversationMessage(role: .user, content: userInput, timestamp: Date())
            conversationHistory.append(userMessage)
        }

        do {
            // Generate response with options
            let options: GenerationOptions
            if temperature == 0 {
                options = GenerationOptions(sampling: .greedy)
            } else {
                options = GenerationOptions(temperature: temperature)
            }

            LogtailLogger.shared.debug("🤖 Generating response (temp=\(temperature))...", category: "foundation.llm")
            let startTime = Date()

            let response = try await session.respond(to: userInput, options: options)

            let elapsed = Date().timeIntervalSince(startTime)
            LogtailLogger.shared.info("✅ Response generated in \(String(format: "%.2f", elapsed))s", category: "foundation.llm")
            LogtailLogger.shared.debug("📝 Response: \"\(response.content.prefix(200))...\"", category: "foundation.llm")

            // Check if any tools were used (FoundationModels handles this internally)
            // We can inspect this via the session's properties if available
            var sourceCitations: [SourceCitation]? = nil

            if isRAGEnabled, let ragManager = ragManagerReference {
                LogtailLogger.shared.debug("🔧 RAG was enabled during this response", category: "foundation.llm")

                // Check if RAG tool was called - look at the most recent tool call
                if let lastToolCall = ragManager.toolCallHistory.last,
                   lastToolCall.timestamp > Date().addingTimeInterval(-10) {  // Within last 10 seconds
                    LogtailLogger.shared.info("📚 RAG tool was used, extracting source citations...", category: "foundation.llm")
                    LogtailLogger.shared.debug("📚 Total results in tool call: \(lastToolCall.results.count)", category: "foundation.llm")

                    // Extract unique documents with page info
                    var seenDocs = Set<Int64>()
                    var sources: [SourceCitation] = []

                    for (index, result) in lastToolCall.results.enumerated() {
                        let pageInfo = if let start = result.chunk.pageStart, let end = result.chunk.pageEnd {
                            "pages \(start)-\(end)"
                        } else if let start = result.chunk.pageStart {
                            "page \(start)"
                        } else {
                            "NO PAGE INFO ❌"
                        }
                        print("   [\(index + 1)] Creating citation: \(result.document.filename) | \(pageInfo)")

                        if !seenDocs.contains(result.document.id) {
                            seenDocs.insert(result.document.id)

                            let citation = SourceCitation(
                                documentId: result.document.id,
                                documentName: result.document.filename,
                                pageStart: result.chunk.pageStart,
                                pageEnd: result.chunk.pageEnd,
                                similarity: result.similarity,
                                filePath: result.document.filePath
                            )
                            sources.append(citation)
                            print("      ✓ Added citation for doc \(result.document.id)")
                        } else {
                            print("      ⊘ Skipped (duplicate doc \(result.document.id))")
                        }
                    }

                    if !sources.isEmpty {
                        sourceCitations = sources
                        print("   ✅ Extracted \(sources.count) source citation(s)")
                    } else {
                        print("   ⚠️ No source citations extracted")
                    }
                }
            }

            errorMessage = nil
            return (response.content, sourceCitations)

        } catch let error as LanguageModelSession.GenerationError {
            print("❌ [LLM] Generation error: \(error)")

            switch error {
            case .exceededContextWindowSize:
                print("⚠️ [LLM] Context window exceeded, condensing conversation")
                try await handleContextOverflow()
                onContextReset?("Conversation got long, so I trimmed earlier context to keep things running.")
                // Retry with condensed context without re-appending the user message
                return try await respondInternal(to: userInput, shouldAppendUserMessage: false)

            case .unsupportedLanguageOrLocale:
                errorMessage = "Language or locale not supported"
                throw LLMError.unsupportedLanguage

            case .guardrailViolation:
                print("🚫 [LLM] Guardrails violation detected")
                errorMessage = "Response blocked by safety guardrails"

                // Add error message to conversation history
                let errorMsg = ConversationMessage(
                    role: .assistant,
                    content: "Response blocked by safety guardrails. The content may be sensitive or unsafe. Please try rephrasing your question.",
                    timestamp: Date(),
                    errorType: .guardrailViolation
                )
                conversationHistory.append(errorMsg)

                throw LLMError.guardrailViolation

            case .assetsUnavailable:
                print("⚠️ [LLM] Assets unavailable - user may have disabled Apple Intelligence")
                // Re-check availability to update isAvailable and show the banner
                checkAvailability()
                errorMessage = "Apple Intelligence is no longer available"
                throw LLMError.notAvailable("Model assets are unavailable")

            @unknown default:
                errorMessage = "Generation error: \(error.localizedDescription)"
                throw LLMError.generationFailed(error.localizedDescription)
            }

        } catch {
            print("❌ [LLM] Unexpected error: \(error)")

            // Check for insufficient resources error (code 1012)
            let nsError = error as NSError
            if nsError.domain.contains("ModelManager") && nsError.code == 1012 {
                print("⚠️ [LLM] Insufficient system resources")
                errorMessage = "Insufficient system resources"

                let errorMsg = ConversationMessage(
                    role: .assistant,
                    content: "The system doesn't have enough resources right now. Please try again in a moment.",
                    timestamp: Date(),
                    errorType: .insufficientResources
                )
                conversationHistory.append(errorMsg)

                throw LLMError.insufficientResources
            }

            errorMessage = "Error: \(error.localizedDescription)"
            throw error
        }
    }

    // MARK: - Context Management

    /// Handle context window overflow by condensing conversation
    private func handleContextOverflow() async throws {
        print("llm: handling context overflow")

        guard session != nil else {
            throw LLMError.sessionNotInitialized
        }

        // Strategy: Create new session and replay last few messages
        let recentMessages = conversationHistory.suffix(6).map { $0 }

        // Reinitialize session - preserve RAG if it was enabled
        if isRAGEnabled, let ragManager = ragManagerReference {
            print("llm: handling context overflow, re-initializing with RAG support preserved")
            initializeSessionWithRAG(ragManager: ragManager)
        } else {
            print("llm: handling context overflow, re-initializing without RAG support")
            initializeSession()
        }

        // Note: We lose the old context but keep our local history
        // The next message will start fresh with condensed history
        conversationHistory = Array(recentMessages)

        print("llm: context reset, kept last \(conversationHistory.count) messages")
        updateContextUsage()
    }

    /// Trim conversation history if it gets too long
    private func trimHistoryIfNeeded() {
        if conversationHistory.count > maxHistoryEntries {
            let removeCount = conversationHistory.count - maxHistoryEntries
            conversationHistory.removeFirst(removeCount)
            print("🗑️ [LLM] Trimmed \(removeCount) old messages from history")
        }
    }

    // MARK: - Transcript Access

    /// Get transcript entry count
    func getTranscriptCount() -> Int {
        guard let session = session else {
            return 0
        }
        // Note: FoundationModels Transcript doesn't expose entries directly
        // We'll use conversation history count as approximation
        return conversationHistory.count
    }

    /// Get conversation history as formatted text
    func getConversationText() -> String {
        conversationHistory.map { message in
            let role = message.role == .user ? "User" : "Assistant"
            return "\(role): \(message.content)"
        }.joined(separator: "\n\n")
    }

    // MARK: - Context Management

    /// Estimate token count for text (rough approximation: 1 token ≈ 4 characters)
    private func estimateTokenCount(_ text: String) -> Int {
        return max(1, text.count / 4)
    }

    /// Update context usage statistics
    internal func updateContextUsage() {
        // System instructions
        let systemTokens = estimateTokenCount(
            currentPersonality == .custom ? customInstructions : currentPersonality.systemInstructions
        )

        // Conversation history
        let historyTokens = conversationHistory.reduce(0) { total, message in
            total + estimateTokenCount(message.content) + 10  // +10 for role/formatting
        }

        // Extracted memory
        let memoryTokens = estimateTokenCount(extractedMemory)

        estimatedTokens = systemTokens + historyTokens + memoryTokens
        contextUsagePercent = min(1.0, Double(estimatedTokens) / Double(maxContextTokens))

        print("llm context: \(estimatedTokens)/\(maxContextTokens) tokens (\(Int(contextUsagePercent * 100))%)")
    }

    /// Check if context should be compacted
    private func shouldCompact() -> Bool {
        return contextUsagePercent >= compactionThreshold && conversationHistory.count > 4
    }

    /// Compact context by summarizing old messages
    func compactContext() async throws {
        print("🗜️ [LLM] Starting context compaction...")
        isCompacting = true

        guard conversationHistory.count > 4 else {
            print("⚠️ [LLM] Not enough messages to compact")
            isCompacting = false
            return
        }

        // Take messages 2 to N-2 (skip first/last to preserve context)
        let startIndex = 2
        let endIndex = conversationHistory.count - 2
        guard endIndex > startIndex else {
            isCompacting = false
            return
        }

        let messagesToSummarize = Array(conversationHistory[startIndex..<endIndex])
        let conversationText = messagesToSummarize.map { message in
            let role = message.role == .user ? "User" : "Assistant"
            return "\(role): \(message.content)"
        }.joined(separator: "\n")

        print("   Summarizing \(messagesToSummarize.count) messages...")

        // Create temporary session for summarization
        let summarizerSession = LanguageModelSession(
            instructions: "You are a conversation summarizer. Create a brief, factual summary of the conversation below in 2-3 sentences. Focus on key topics and decisions."
        )

        do {
            let summary = try await summarizerSession.respond(
                to: "Summarize this conversation:\n\n\(conversationText)",
                options: GenerationOptions(temperature: 0.3)
            )

            print("   Summary: \(summary.content)...")

            // Create summary message to place at beginning
            let summaryMessage = ConversationMessage(
                role: .system,
                content: "📝 Previous conversation summary: \(summary.content)",
                timestamp: Date()
            )

            // Remove compacted messages (keep first 2, last 2)
            let newHistory = Array(conversationHistory.prefix(startIndex)) +
                            Array(conversationHistory.suffix(conversationHistory.count - endIndex))

            // Insert summary at the very beginning
            conversationHistory = [summaryMessage] + newHistory
            lastCompactionTime = Date()

            // Update context usage
            updateContextUsage()

            print("✅ [LLM] Compacted: \(messagesToSummarize.count) messages → 1 summary")
            print("   New token count: \(estimatedTokens) (\(Int(contextUsagePercent * 100))%)")

        } catch {
            print("❌ [LLM] Compaction failed: \(error)")
            throw error
        }

        isCompacting = false
    }

    // MARK: - Memory Extraction

    /// Extract key facts and memories from conversation
    func extractMemory() async throws {
        print("🧠 [LLM] Extracting conversation memory...")

        guard conversationHistory.count >= 3 else {
            print("⚠️ [LLM] Not enough messages for memory extraction")
            return
        }

        let conversationText = conversationHistory.map { message in
            let role = message.role == .user ? "User" : "Assistant"
            return "\(role): \(message.content)"
        }.joined(separator: "\n")

        // Create temporary session for memory extraction
        let memorySession = LanguageModelSession(
            instructions: """
            You extract key facts and information from conversations. Create a concise bullet-point list of:
            - User preferences and traits
            - Important topics discussed
            - Key decisions or agreements
            - Factual information shared
            Keep it brief and factual.
            """
        )

        do {
            let memory = try await memorySession.respond(
                to: "Extract key facts from this conversation:\n\n\(conversationText)",
                options: GenerationOptions(temperature: 0.2)
            )

            extractedMemory = memory.content
            lastMemoryExtractionTime = Date()

            print("✅ [LLM] Memory extracted: \(extractedMemory)...")

        } catch {
            print("❌ [LLM] Memory extraction failed: \(error)")
            throw error
        }
    }

    /// Clear extracted memory
    func clearMemory() {
        extractedMemory = ""
        lastMemoryExtractionTime = nil
        print("🗑️ [LLM] Memory cleared")
    }

    // MARK: - Date/Time Injection

    /// Format current date and time for injection into prompts
    internal func formatCurrentDateTime() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, MMMM d, yyyy 'at' h:mm a"
        formatter.timeZone = TimeZone.current

        let dateString = formatter.string(from: Date())
        let timeZoneName = TimeZone.current.abbreviation() ?? "Local"

        return "\(dateString) \(timeZoneName)"
    }

    // MARK: - Tool Management
    
    /// Default protocol entry point - routes to the richer API that can handle citations.
//    func appendAssistantMessage(_ text: String) throws {
//        appendAssistantMessage(text, sources: nil)
//    }

    /// Adding messages per paragraph with optional source metadata.
    func appendAssistantMessage(_ text: String, sources: [SourceCitation]? = nil) {
        let message = ConversationMessage(role: .assistant,
                                          content: text,
                                          timestamp: Date(),
                                          sources: sources)
        conversationHistory.append(message)
        
        // Update context usage
        updateContextUsage()

        // Check if we should compact context
        if shouldCompact() {
            Task {
                print("⚠️ [LLM] Context at \(Int(contextUsagePercent * 100))%, triggering compaction...")
                try await compactContext()
            }
        }

        // Trim history if too long
        trimHistoryIfNeeded()
    }
}
