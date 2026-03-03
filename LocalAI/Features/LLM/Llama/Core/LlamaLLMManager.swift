//
//  LlamaLLMManager.swift
//  Local LLM Manager using llama.cpp
//
//  Manages conversation sessions with downloaded GGUF models
//

import Foundation
import Observation
#if canImport(Metal)
import Metal
#endif

@available(iOS 26.0, *)
@MainActor
@Observable
class LlamaLLMManager: LLMProvidingWithRAG {

    // MARK: - Shared Instance (for PDF Explainer fallback)

    nonisolated(unsafe) static var shared: LlamaLLMManager?

    // MARK: - LLMProvidingWithRAG Protocol Properties

    var isAvailable: Bool = false
    var errorMessage: String?
    var conversationHistory: [ConversationMessage] = []
    var contextUsagePercent: Double = 0.0
    var isCompacting: Bool = false
    var onContextReset: ((String) -> Void)?

    // MARK: - Llama-specific State

    private var _llamaContext: LlamaContext?

    /// Public access to llamaContext for PDF Explainer fallback
    var context: LlamaContext? { _llamaContext }
    private var currentModelId: String?
    private let downloadManager = ModelDownloadManager.shared

    // Generation parameters
    var temperature: Float = 0.7
    var topK: Int32 = 40
    var topP: Float = 0.95
    var maxTokens: Int32 = 1024

    // System prompt
    private var systemPrompt: String = ""
    private var currentPromptFormat: DownloadableModel.PromptFormat = .llama3

    // Context tracking
    private var estimatedTokens: Int = 0
    private var maxContextTokens: Int = 4096
    private let maxHistoryEntries: Int = 20

    // RAG support
    private var ragManagerReference: RAGManager?
    private var isRAGEnabled: Bool = false

    // Observation tracking
    private var observationTask: Task<Void, Never>?

    // MARK: - Initialization

    init() {
        print("[LlamaLLM] Initializing LlamaLLMManager")
        LlamaLLMManager.shared = self  // Set shared instance for PDF Explainer
        checkAvailability()
        startObservingDownloadManager()
    }

    /// Observe ModelDownloadManager for changes to selectedModelId and downloadedModels
    private func startObservingDownloadManager() {
        observationTask = Task { @MainActor [weak self] in
            var lastSelectedId: String? = nil
            var lastDownloadedCount = 0

            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 500_000_000)  // 500ms
                guard let self = self else { break }

                let currentSelectedId = downloadManager.selectedModelId
                let currentDownloadedCount = downloadManager.downloadedModels.count

                // Only update if something changed
                if currentSelectedId != lastSelectedId || currentDownloadedCount != lastDownloadedCount {
                    lastSelectedId = currentSelectedId
                    lastDownloadedCount = currentDownloadedCount
                    self.checkAvailability()
                    print("[LlamaLLM] Model state changed - available: \(self.isAvailable)")
                }
            }
        }
    }

    func stopObserving() {
        observationTask?.cancel()
        observationTask = nil
    }

    func checkAvailability() {
        if let selectedId = downloadManager.selectedModelId,
           downloadManager.downloadedModels.contains(selectedId) {
            isAvailable = true
            errorMessage = nil

            // Update prompt format based on selected model
            if let model = downloadManager.getModel(for: selectedId) {
                currentPromptFormat = model.promptFormat
                maxContextTokens = min(model.contextLength, 8192)  // Cap for mobile
            }
        } else if downloadManager.downloadedModels.isEmpty {
            isAvailable = false
            errorMessage = "No models downloaded."
        } else {
            isAvailable = false
            errorMessage = "No model selected. Go to Models to select one."
        }
    }

    // MARK: - Model Loading

    func loadModel() async throws {
        guard let modelId = downloadManager.selectedModelId,
              let modelPath = downloadManager.getModelPath(for: modelId) else {
            throw LlamaLLMError.noModelSelected
        }

        // Check if already loaded
        if currentModelId == modelId && _llamaContext != nil {
            print("[LlamaLLM] Model already loaded: \(modelId)")
            return
        }

        // Unload existing model
        _llamaContext = nil
        currentModelId = nil

        print("[LlamaLLM] Loading model: \(modelId)")

        // Load new model
        do {
            _llamaContext = try LlamaContext(modelPath: modelPath.path)
            currentModelId = modelId

            // Update settings from model info
            if let model = downloadManager.getModel(for: modelId) {
                currentPromptFormat = model.promptFormat
                maxContextTokens = min(model.contextLength, 8192)
            }

            isAvailable = true
            errorMessage = nil
            print("[LlamaLLM] Model loaded successfully: \(modelId)")
        } catch {
            isAvailable = false
            errorMessage = "Failed to load model: \(error.localizedDescription)"
            throw error
        }
    }

    func unloadModel() {
        _llamaContext = nil
        currentModelId = nil
        print("[LlamaLLM] Model unloaded")
    }

    // Temporary context to inject before user message (for RAG)
    private var injectedContext: String?

    /// Set context to be injected in the next response (cleared after use)
    func setContextForNextResponse(_ context: String?) {
        self.injectedContext = context
    }

    // MARK: - LLMProviding Protocol

    func respond(to text: String) async throws -> (text: String, sources: [SourceCitation]?) {
        guard isAvailable else {
            throw LlamaLLMError.notAvailable(errorMessage ?? "Model not available")
        }

        // Load model if not loaded
        if _llamaContext == nil {
            try await loadModel()
        }

        guard let context = _llamaContext else {
            throw LlamaLLMError.notInitialized
        }

        // Add user message to history (without injected context)
        let userMessage = ConversationMessage(role: .user, content: text, timestamp: Date())
        conversationHistory.append(userMessage)

        // Build prompt with conversation history and optional injected context
        let prompt = buildPrompt(userMessage: text, injectedContext: injectedContext)

        // Clear injected context after use
        injectedContext = nil

        print("[LlamaLLM] Generating response for: \(text.prefix(50))...")

        // Generate response
        let result = try await context.generate(
            prompt: prompt,
            maxTokens: maxTokens,
            temperature: temperature,
            topK: topK,
            topP: topP,
            stopSequences: getStopSequences(),
            useRandomSeed: true
        )

        // Log performance metrics
        let m = result.metrics

        // Save to metrics store for Developer settings display
        let modelName = downloadManager.getModel(for: currentModelId ?? "")?.name ?? "Unknown"
        LLMMetricsStore.shared.update(
            promptTokens: m.promptTokens,
            generatedTokens: m.generatedTokens,
            promptProcessingTime: m.promptProcessingTime,
            generationTime: m.generationTime,
            totalTime: m.totalTime,
            stopReason: m.stopReason,
            modelName: modelName,
            metalEnabled: LLMBackendType.useMetalGPU,
            gpuName: getGPUName()
        )

        // Clean up response
        let cleanedResponse = cleanResponse(result.text)

        return (cleanedResponse, nil)
    }

    func appendAssistantMessage(_ text: String, sources: [SourceCitation]? = nil) throws {
        let message = ConversationMessage(role: .assistant, content: text, timestamp: Date(), sources: sources)
        conversationHistory.append(message)
        // Trim history if needed
        trimHistoryIfNeeded()
        // Update context usage
        updateContextUsage()
    }

    func resetConversation() {
        conversationHistory.removeAll()
        estimatedTokens = 0
        contextUsagePercent = 0.0
        print("[LlamaLLM] Conversation reset")
    }

    // MARK: - RAG Support

    func initializeSessionWithRAG(ragManager: RAGManager, context: ChatContext) {
        self.ragManagerReference = ragManager
        self.isRAGEnabled = context.usesRAG

        // Build system prompt based on context
        switch context {
        case .assistant:
            systemPrompt = buildDefaultSystemPrompt()
        case .global:
            systemPrompt = buildDefaultSystemPrompt()
        case .document(_, let name, _):
            systemPrompt = buildDocumentContextPrompt(documentName: name ?? "Document")
        case .folder(_, let name, _):
            systemPrompt = buildFolderContextPrompt(folderName: name ?? "Folder")
        case .persona(_, let name, let bio):
            systemPrompt = buildPersonaPrompt(name: name, bio: bio)
        }

        conversationHistory.removeAll()
        print("[LlamaLLM] Session initialized\(context.usesRAG ? " with RAG" : ""), context: \(context.displayName)")
    }

    // MARK: - Prompt Building

    private func buildPrompt(userMessage: String, injectedContext: String? = nil) -> String {
        switch currentPromptFormat {
        case .llama3:
            return buildLlama3Prompt(userMessage: userMessage, injectedContext: injectedContext)
        case .qwen2:
            return buildQwen2Prompt(userMessage: userMessage, injectedContext: injectedContext)
        case .gemma:
            return buildGemmaPrompt(userMessage: userMessage, injectedContext: injectedContext)
        }
    }

    private func buildLlama3Prompt(userMessage: String, injectedContext: String? = nil) -> String {
        var prompt = "<|begin_of_text|>"

        // System prompt
        prompt += "<|start_header_id|>system<|end_header_id|>\n\n"
        prompt += systemPrompt.isEmpty ? buildDefaultSystemPrompt() : systemPrompt
        prompt += "<|eot_id|>"

        // Conversation history (limited)
        let recentHistory = conversationHistory.suffix(10)
        for message in recentHistory.dropLast() {  // Exclude the just-added user message
            switch message.role {
            case .user:
                prompt += "<|start_header_id|>user<|end_header_id|>\n\n\(message.content)<|eot_id|>"
            case .assistant:
                prompt += "<|start_header_id|>assistant<|end_header_id|>\n\n\(message.content)<|eot_id|>"
            case .system:
                continue
            }
        }

        // Inject RAG context if available (as a context turn before user message)
        if let context = injectedContext, !context.isEmpty {
            prompt += "<|start_header_id|>user<|end_header_id|>\n\n[Relevant memories to reference:]\n\(context)<|eot_id|>"
            prompt += "<|start_header_id|>assistant<|end_header_id|>\n\nI'll keep these memories in mind.<|eot_id|>"
        }

        // Current user message and generation prompt
        prompt += "<|start_header_id|>user<|end_header_id|>\n\n\(userMessage)<|eot_id|>"
        prompt += "<|start_header_id|>assistant<|end_header_id|>\n\n"

        return prompt
    }

    private func buildQwen2Prompt(userMessage: String, injectedContext: String? = nil) -> String {
        var prompt = ""

        // System prompt
        prompt += "<|im_start|>system\n"
        prompt += systemPrompt.isEmpty ? buildDefaultSystemPrompt() : systemPrompt
        prompt += "<|im_end|>\n"

        // Conversation history
        let recentHistory = conversationHistory.suffix(10)
        for message in recentHistory.dropLast() {
            switch message.role {
            case .user:
                prompt += "<|im_start|>user\n\(message.content)<|im_end|>\n"
            case .assistant:
                prompt += "<|im_start|>assistant\n\(message.content)<|im_end|>\n"
            case .system:
                continue
            }
        }

        // Inject RAG context if available (as a context exchange before user message)
        if let context = injectedContext, !context.isEmpty {
            prompt += "<|im_start|>user\n[Relevant memories to reference:]\n\(context)<|im_end|>\n"
            prompt += "<|im_start|>assistant\nI'll keep these memories in mind.<|im_end|>\n"
        }

        // Current user message
        prompt += "<|im_start|>user\n\(userMessage)<|im_end|>\n"
        prompt += "<|im_start|>assistant\n"

        return prompt
    }

    private func buildGemmaPrompt(userMessage: String, injectedContext: String? = nil) -> String {
        var prompt = ""

        // System context (Gemma doesn't have explicit system role, use context)
        let sysPrompt = systemPrompt.isEmpty ? buildDefaultSystemPrompt() : systemPrompt
        prompt += "<start_of_turn>user\nContext: \(sysPrompt)<end_of_turn>\n"
        prompt += "<start_of_turn>model\nUnderstood. I'll follow these guidelines.<end_of_turn>\n"

        // Conversation history
        let recentHistory = conversationHistory.suffix(10)
        for message in recentHistory.dropLast() {
            switch message.role {
            case .user:
                prompt += "<start_of_turn>user\n\(message.content)<end_of_turn>\n"
            case .assistant:
                prompt += "<start_of_turn>model\n\(message.content)<end_of_turn>\n"
            case .system:
                continue
            }
        }

        // Inject RAG context if available (as a context exchange before user message)
        if let context = injectedContext, !context.isEmpty {
            prompt += "<start_of_turn>user\n[Relevant memories to reference:]\n\(context)<end_of_turn>\n"
            prompt += "<start_of_turn>model\nI'll keep these memories in mind.<end_of_turn>\n"
        }

        // Current user message
        prompt += "<start_of_turn>user\n\(userMessage)<end_of_turn>\n"
        prompt += "<start_of_turn>model\n"

        return prompt
    }

    private func getStopSequences() -> [String] {
        switch currentPromptFormat {
        case .llama3:
            return ["<|eot_id|>", "<|end_of_text|>", "<|start_header_id|>"]
        case .qwen2:
            return ["<|im_end|>", "<|endoftext|>"]
        case .gemma:
            return ["<end_of_turn>", "<start_of_turn>"]
        }
    }

    private func buildDefaultSystemPrompt() -> String {
        """
        You are a helpful, friendly AI assistant running locally on the user's device. \
        Keep your responses concise and conversational - aim for 2-3 sentences unless more detail is needed. \
        Be natural and engaging. Current date: \(formatCurrentDateTime())
        """
    }

    private func buildDocumentContextPrompt(documentName: String) -> String {
        """
        You are a helpful assistant focused on the document "\(documentName)". \
        Answer questions based on this document. Be concise and cite relevant sections when helpful. \
        Current date: \(formatCurrentDateTime())
        """
    }

    private func buildFolderContextPrompt(folderName: String) -> String {
        """
        You are a helpful assistant focused on documents in the "\(folderName)" folder. \
        Answer questions based on these documents. Be concise and cite sources when helpful. \
        Current date: \(formatCurrentDateTime())
        """
    }

    private func buildPersonaPrompt(name: String, bio: String?) -> String {
        """
        You are \(name). \(bio ?? "Be helpful and friendly.") \
        Respond as this persona would. Stay in character and be natural. \
        Keep responses conversational and concise.
        """
    }

    private func formatCurrentDateTime() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, MMMM d, yyyy"
        return formatter.string(from: Date())
    }

    // MARK: - Response Cleaning

    private func cleanResponse(_ text: String) -> String {
        var cleaned = text

        // Remove common stop tokens and artifacts
        let artifacts = [
            "<|eot_id|>", "<|end_of_text|>", "<|start_header_id|>",
            "<|im_end|>", "<|endoftext|>",
            "<end_of_turn>", "<start_of_turn>",
            "</s>", "<s>",
            "User:", "Human:", "Assistant:", "Model:"
        ]

        for artifact in artifacts {
            cleaned = cleaned.replacingOccurrences(of: artifact, with: "")
        }

        return cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Context Management

    private func trimHistoryIfNeeded() {
        while conversationHistory.count > maxHistoryEntries {
            conversationHistory.removeFirst()
        }
    }

    private func updateContextUsage() {
        // Rough estimate: 4 chars per token
        estimatedTokens = conversationHistory.reduce(0) { $0 + ($1.content.count / 4) }
        estimatedTokens += systemPrompt.count / 4
        contextUsagePercent = min(1.0, Double(estimatedTokens) / Double(maxContextTokens))
    }

    // MARK: - Errors

    enum LlamaLLMError: LocalizedError {
        case noModelSelected
        case notAvailable(String)
        case notInitialized
        case generationFailed(String)

        var errorDescription: String? {
            switch self {
            case .noModelSelected: return "No model selected. Download and select a model in Settings."
            case .notAvailable(let msg): return msg
            case .notInitialized: return "Model not initialized"
            case .generationFailed(let msg): return "Generation failed: \(msg)"
            }
        }
    }

    // MARK: - GPU Info

    private func getGPUName() -> String {
#if canImport(Metal) && !targetEnvironment(simulator)
        if let device = MTLCreateSystemDefaultDevice() {
            return device.name
        }
#endif
        return "N/A"
    }
}
