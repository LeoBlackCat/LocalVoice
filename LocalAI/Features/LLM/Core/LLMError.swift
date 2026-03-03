//
//  LLMError.swift
//  Shared LLM Error Types
//
//  Common error types for all LLM implementations
//

import Foundation

enum LLMError: LocalizedError {
    case notAvailable(String)
    case sessionNotInitialized
    case emptyInput
    case unsupportedLanguage
    case generationFailed(String)
    case contextOverflow
    case guardrailViolation
    case insufficientResources

    var errorDescription: String? {
        switch self {
        case .notAvailable(let reason):
            return "LLM not available: \(reason)"
        case .sessionNotInitialized:
            return "Session not initialized"
        case .emptyInput:
            return "Input cannot be empty"
        case .unsupportedLanguage:
            return "Language not supported"
        case .generationFailed(let reason):
            return "Generation failed: \(reason)"
        case .contextOverflow:
            return "Context window size exceeded"
        case .guardrailViolation:
            return "Response blocked by safety guardrails"
        case .insufficientResources:
            return "Insufficient system resources"
        }
    }
}
