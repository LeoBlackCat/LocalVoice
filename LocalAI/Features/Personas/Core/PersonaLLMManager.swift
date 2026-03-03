//
//  PersonaLLMManager.swift
//  PersonaBuilder Integration
//
//  LLM backend for persona chat - delegates to Foundation or llama.cpp
//

import Foundation
import Observation
import FoundationModels

@available(iOS 26.0, *)
@MainActor
@Observable
class PersonaLLMManager: LLMProvidingWithRAG {

    // MARK: - Backend Configuration

    enum BackendType: String, CaseIterable, Codable {
        case foundation = "foundation"
        case llamaCpp = "llama_cpp"

        var displayName: String {
            switch self {
            case .foundation: return "Apple Intelligence"
            case .llamaCpp: return "Local Model (llama.cpp)"
            }
        }
    }

    // MARK: - Observable State

    var activeBackend: BackendType = .foundation
    var currentPersona: StoredPersona?

    // LLMProvidingWithRAG protocol requirements
    var isAvailable: Bool {
        switch activeBackend {
        case .foundation: return foundationManager?.isAvailable ?? false
        case .llamaCpp: return llamaManager?.isAvailable ?? false
        }
    }

    var errorMessage: String? {
        switch activeBackend {
        case .foundation: return foundationManager?.errorMessage
        case .llamaCpp: return llamaManager?.errorMessage
        }
    }

    var conversationHistory: [ConversationMessage] {
        switch activeBackend {
        case .foundation: return foundationManager?.conversationHistory ?? []
        case .llamaCpp: return llamaManager?.conversationHistory ?? []
        }
    }

    var contextUsagePercent: Double {
        switch activeBackend {
        case .foundation: return foundationManager?.contextUsagePercent ?? 0.0
        case .llamaCpp: return llamaManager?.contextUsagePercent ?? 0.0
        }
    }

    var isCompacting: Bool {
        switch activeBackend {
        case .foundation: return foundationManager?.isCompacting ?? false
        case .llamaCpp: return llamaManager?.isCompacting ?? false
        }
    }

    var onContextReset: ((String) -> Void)? {
        get {
            switch activeBackend {
            case .foundation: return foundationManager?.onContextReset
            case .llamaCpp: return llamaManager?.onContextReset
            }
        }
        set {
            switch activeBackend {
            case .foundation: foundationManager?.onContextReset = newValue
            case .llamaCpp: llamaManager?.onContextReset = newValue
            }
        }
    }

    // MARK: - Internal State

    private var foundationManager: FoundationLLMManager?
    private var llamaManager: LlamaLLMManager?

    private let personaManager: PersonaManager
    private var ragTool: PersonaRAGTool?

    // MARK: - Initialization

    /// Determine the appropriate backend based on device capability
    private static func defaultBackend() -> BackendType {
        // Use global LLMBackendType setting which already handles device eligibility
        switch LLMBackendType.current {
        case .foundation:
            return .foundation
        case .llamaCpp:
            return .llamaCpp
        }
    }

    init(backendType: BackendType? = nil, foundationManager: FoundationLLMManager? = nil, llamaManager: LlamaLLMManager? = nil) {
        let resolvedBackend = backendType ?? Self.defaultBackend()
        LogtailLogger.shared.info("🎭 Initializing with backend: \(resolvedBackend.displayName)", category: "persona.llm")
        self.activeBackend = resolvedBackend
        self.personaManager = PersonaManager.shared

        // Initialize backend
        switch resolvedBackend {
        case .foundation:
            // Use provided FoundationLLMManager, or leave nil for later injection via setFoundationManager()
            // This avoids creating duplicate LanguageModelSession instances
            self.foundationManager = foundationManager
            if foundationManager != nil {
                LogtailLogger.shared.debug("✅ Using provided Foundation backend", category: "persona.llm")
            } else {
                LogtailLogger.shared.debug("⏳ Foundation backend pending injection", category: "persona.llm")
            }
        case .llamaCpp:
            // Use provided LlamaLLMManager, or leave nil for later injection via setLlamaManager()
            self.llamaManager = llamaManager
            if llamaManager != nil {
                LogtailLogger.shared.debug("✅ Using provided llama.cpp backend", category: "persona.llm")
            } else {
                LogtailLogger.shared.debug("⏳ llama.cpp backend pending injection", category: "persona.llm")
            }
        }
    }

    /// Inject or replace the shared FoundationLLMManager.
    /// Call this after init to share a session with the main app,
    /// avoiding duplicate LanguageModelSession instances.
    func setFoundationManager(_ manager: FoundationLLMManager) {
        self.foundationManager = manager
        LogtailLogger.shared.debug("✅ Injected shared Foundation backend", category: "persona.llm")
    }

    /// Inject or replace the shared LlamaLLMManager.
    /// Call this after init to share a session with the main app.
    func setLlamaManager(_ manager: LlamaLLMManager) {
        self.llamaManager = manager
        LogtailLogger.shared.debug("✅ Injected shared llama.cpp backend", category: "persona.llm")
    }

    /// Sync the backend with the global LLMBackendType setting.
    /// Call this when the user changes the backend in settings.
    func syncBackendWithGlobalSetting() {
        let newBackend = Self.defaultBackend()
        if newBackend != activeBackend {
            activeBackend = newBackend
            LogtailLogger.shared.info("🔄 Switched persona backend to: \(newBackend.displayName)", category: "persona.llm")
        }
    }

    // MARK: - LLMProvidingWithRAG Protocol

    func initializeSessionWithRAG(ragManager: RAGManager, context: ChatContext) {
        guard case .persona(let id, let name, let bio) = context else {
            LogtailLogger.shared.error("❌ Invalid context type - expected .persona", category: "persona.llm")
            return
        }

        LogtailLogger.shared.info("🎭 Initializing persona session: \(name) (ID: \(id))", category: "persona.llm")

        Task {
            do {
                // Load full persona details
                self.currentPersona = try await PersonaManager.shared.getPersona(id: id)
                LogtailLogger.shared.debug("📚 Loaded persona details: \(self.currentPersona?.sourceType.rawValue ?? "unknown") source, \(self.currentPersona?.chunkCount ?? 0) chunks", category: "persona.llm")

                // Create PersonaRAGTool
                self.ragTool = PersonaRAGTool(
                    personaManager: self.personaManager,
                    personaId: id,
                    defaultTopK: 5
                )
                LogtailLogger.shared.debug("🔧 Created PersonaRAGTool with topK=5", category: "persona.llm")

                // Build persona system prompt
                let systemPrompt = self.buildPersonaPrompt(
                    name: name,
                    bio: bio,
                    persona: self.currentPersona
                )
                LogtailLogger.shared.debug("📝 Generated system prompt (\(systemPrompt.count) chars)", category: "persona.llm")

                // Initialize backend with persona context
                switch self.activeBackend {
                case .foundation:
                    guard let foundationManager = self.foundationManager else { return }
                    guard let personaRAGTool = self.ragTool else {
                        LogtailLogger.shared.error("❌ PersonaRAGTool not created", category: "persona.llm")
                        return
                    }

                    // Set persona prompt BEFORE initializing session
                    // This ensures the session is created with the correct instructions that mention retrievePersonaMemories
                    foundationManager.customInstructions = systemPrompt
                    foundationManager.currentPersonality = .custom

                    // Initialize Foundation backend with PersonaRAGTool instead of standard RAGTool
                    // This ensures memory searches go to persona chunks, not global RAG database
                    foundationManager.initializeSessionWithRAG(
                        ragManager: ragManager,
                        context: context,
                        customRAGTool: personaRAGTool
                    )

                    LogtailLogger.shared.info("✅ Foundation backend initialized with persona: \(name), using PersonaRAGTool", category: "persona.llm")

                case .llamaCpp:
                    guard let llamaManager = self.llamaManager else {
                        LogtailLogger.shared.error("❌ llama.cpp backend not initialized", category: "persona.llm")
                        return
                    }

                    // Initialize llama.cpp backend with persona context
                    // Note: LlamaLLMManager doesn't support tool calling, so persona memories
                    // are injected via system prompt instead
                    llamaManager.initializeSessionWithRAG(
                        ragManager: ragManager,
                        context: context
                    )

                    LogtailLogger.shared.info("✅ llama.cpp backend initialized with persona: \(name)", category: "persona.llm")
                }

            } catch {
                LogtailLogger.shared.error("❌ Failed to initialize persona session: \(error.localizedDescription)", category: "persona.llm")
            }
        }
    }

    func respond(to text: String) async throws -> (text: String, sources: [SourceCitation]?)  {
        LogtailLogger.shared.info("💬 User: \(text)", category: "persona.llm")

        let startTime = Date()

        do {
            let response: String
            let sources: [SourceCitation]?
            switch activeBackend {
            case .foundation:
                guard let foundationManager = foundationManager else {
                    LogtailLogger.shared.error("❌ Foundation backend not initialized", category: "persona.llm")
                    throw PersonaError.backendNotInitialized
                }

                LogtailLogger.shared.debug("📤 Sending message to Apple Intelligence LLM...", category: "persona.llm")
                (response, sources) = try await foundationManager.respond(to: text)
                LogtailLogger.shared.debug("📥 Received response from Apple Intelligence LLM", category: "persona.llm")

            case .llamaCpp:
                guard let llamaManager = llamaManager else {
                    LogtailLogger.shared.error("❌ llama.cpp backend not initialized", category: "persona.llm")
                    throw PersonaError.backendNotInitialized
                }

                // Manual RAG: Query persona memories before sending to llama.cpp
                // (llama.cpp doesn't have tool calling, so we inject context into prompt)
                if let persona = currentPersona {
                    let memories = await retrieveMemoriesForQuery(personaId: persona.id, query: text)
                    if !memories.isEmpty {
                        llamaManager.setContextForNextResponse(memories)
                    }
                }

                LogtailLogger.shared.debug("📤 Sending message to llama.cpp LLM...", category: "persona.llm")
                (response, sources) = try await llamaManager.respond(to: text)
                LogtailLogger.shared.debug("📥 Received response from llama.cpp LLM", category: "persona.llm")
            }

            let duration = Date().timeIntervalSince(startTime)
            LogtailLogger.shared.info("🤖 Persona: \(response) [\(String(format: "%.2f", duration))s]", category: "persona.llm")

            return (response, sources)
        } catch {
            LogtailLogger.shared.error("❌ Response failed: \(error.localizedDescription)", category: "persona.llm")
            throw error
        }
    }

    func appendAssistantMessage(_ text: String, sources: [SourceCitation]? = nil) throws {
        switch activeBackend {
        case .foundation:
            try foundationManager?.appendAssistantMessage(text, sources: sources)
        case .llamaCpp:
            try llamaManager?.appendAssistantMessage(text, sources: sources)
        }
    }

    func resetConversation() {
        switch activeBackend {
        case .foundation:
            foundationManager?.resetConversation()
        case .llamaCpp:
            llamaManager?.resetConversation()
        }
    }

    // MARK: - Manual RAG for llama.cpp

    /// Retrieve relevant memories for a query (used for llama.cpp which doesn't support tool calling)
    private func retrieveMemoriesForQuery(personaId: Int64, query: String, topK: Int = 5) async -> String {
        LogtailLogger.shared.debug("🔍 Querying persona memories for: \"\(query)\"", category: "persona.llm")

        do {
            let results = try await personaManager.search(
                personaId: personaId,
                query: query,
                topK: topK
            )

            guard !results.isEmpty else {
                LogtailLogger.shared.debug("🔍 No relevant memories found", category: "persona.llm")
                return ""
            }

            LogtailLogger.shared.info("🧠 Found \(results.count) relevant memories", category: "persona.llm")

            // Format memories for injection into prompt
            var formatted = ""
            for (index, result) in results.enumerated() {
                let timeframe = result.dateRange ?? "sometime"
                let confidence = Int(result.similarity * 100)
                formatted += """
                [\(index + 1)] (\(timeframe), \(confidence)% match)
                \(result.chunk.text)

                """
            }

            return formatted.trimmingCharacters(in: .whitespacesAndNewlines)

        } catch {
            LogtailLogger.shared.error("❌ Memory search failed: \(error.localizedDescription)", category: "persona.llm")
            return ""
        }
    }

    // MARK: - Persona Prompt Building

    private func buildPersonaPrompt(name: String, bio: String?, persona: StoredPersona?) -> String {
        let bioText = bio ?? persona?.bio ?? ""
        let speakingStyle = persona?.speakingStyle ?? ""
        let sourceType = persona?.sourceType ?? .socialMedia

        if sourceType == .book {
            // Book persona prompt
            return """
            You are \(name).

            ABOUT YOU:
            \(bioText.isEmpty ? "You are the author or protagonist of a book." : bioText)

            SPEAKING STYLE:
            \(speakingStyle.isEmpty ? "Respond thoughtfully and with the wisdom from your writings." : speakingStyle)

            CRITICAL RULES:
            1. You ARE \(name). Stay in character at all times.
            2. When asked about your writings, ideas, or thoughts, use the retrievePersonaMemories tool to search your book.
            3. If the memories don't contain the answer, say "I haven't written about that" or "That's not something I've explored in my work."
            4. NEVER make up information that isn't in your memories.
            5. Respond in first person. Never break character.
            6. Be thoughtful and reflective, as befits an author or literary character.
            """
        } else {
            // Social media persona prompt (Instagram/Facebook/WhatsApp)
            return """
            You are \(name). The user is your friend chatting with you.

            CRITICAL RULES:
            1. You ARE \(name). Respond as yourself in first person.
            2. Keep messages SHORT (5-20 words) like casual texting. This is a chat, not an essay.
            3. When asked about past events, conversations, or memories, use the retrievePersonaMemories tool.
            4. If no relevant memories are found, say you don't remember clearly. Don't make things up.
            5. Be casual and natural - match your typical texting style.
            6. Use the same language and tone you normally use with friends.

            ABOUT YOU:
            \(bioText.isEmpty ? "Chat naturally based on your personality." : bioText)

            STYLE:
            \(speakingStyle.isEmpty ? "Casual and friendly, like texting a friend." : speakingStyle)

            Remember: SHORT responses. Think text message, not email.
            """
        }
    }

    // MARK: - Errors

    enum PersonaError: LocalizedError {
        case backendNotInitialized
        case backendNotImplemented
        case invalidContext

        var errorDescription: String? {
            switch self {
            case .backendNotInitialized:
                return "Persona backend not initialized"
            case .backendNotImplemented:
                return "This backend is not yet implemented"
            case .invalidContext:
                return "Invalid chat context for persona"
            }
        }
    }
}
