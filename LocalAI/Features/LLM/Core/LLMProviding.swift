//
//  LLMProviding.swift
//  tts
//
//  Abstraction for LLM inference so VoiceConversationManager
//  can fall back to a stub on platforms without llama.cpp support.
//

import Foundation

@MainActor
protocol LLMProviding: AnyObject {
    // Core functionality
    func respond(to text: String) async throws -> (text: String, sources: [SourceCitation]?)
    func appendAssistantMessage(_ text: String, sources: [SourceCitation]?) throws

    // Session management
    func resetConversation()
}

// Extended protocol for iOS 26+ with RAG support
// Note: Conforming types must be @Observable classes with the required properties
@available(iOS 26.0, *)
protocol LLMProvidingWithRAG: LLMProviding {
    var isAvailable: Bool { get }
    var errorMessage: String? { get }
    var conversationHistory: [ConversationMessage] { get }
    var contextUsagePercent: Double { get }
    var isCompacting: Bool { get }
    var onContextReset: ((String) -> Void)? { get set }

    func initializeSessionWithRAG(ragManager: RAGManager, context: ChatContext)
    func compactContext() async throws
    func checkAvailability()
}

// Default implementations (not all backends support these)
@available(iOS 26.0, *)
extension LLMProvidingWithRAG {
    func compactContext() async throws {
        // Default: do nothing - only FoundationLLMManager has full implementation
    }

    func checkAvailability() {
        // Default: do nothing - only FoundationLLMManager needs to re-check
    }
}

enum LLMUnavailableError: LocalizedError {
    case unsupportedPlatform

    var errorDescription: String? {
        switch self {
        case .unsupportedPlatform:
            return "Local LLM inference is not supported on this iOS version."
        }
    }
}

@MainActor
final class StubLLMManager: LLMProviding {
    func respond(to text: String) async throws -> (text: String, sources: [SourceCitation]?) {
        throw LLMUnavailableError.unsupportedPlatform
    }

    func appendAssistantMessage(_ text: String, sources: [SourceCitation]? = nil) throws {
        throw LLMUnavailableError.unsupportedPlatform
    }

    func resetConversation() {
        // Stub - does nothing
    }
}
