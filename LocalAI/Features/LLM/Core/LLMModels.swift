//
//  LLMModels.swift
//  Shared LLM data models
//
//  Shared types used by all LLM providers
//

import Foundation

// MARK: - Conversation Message

struct ConversationMessage: Identifiable, Codable {
    let id = UUID()
    let role: Role
    let content: String
    let timestamp: Date
    let sources: [SourceCitation]?
    let isError: Bool
    let errorType: ErrorType?

    enum Role: String, Codable {
        case user
        case assistant
        case system
    }

    enum ErrorType: String, Codable {
        case guardrailViolation
        case generationFailed
        case contextOverflow
        case insufficientResources
    }

    // Default initializer for regular messages
    init(role: Role, content: String, timestamp: Date, sources: [SourceCitation]? = nil) {
        self.role = role
        self.content = content
        self.timestamp = timestamp
        self.sources = sources
        self.isError = false
        self.errorType = nil
    }

    // Initializer for error messages
    init(role: Role, content: String, timestamp: Date, errorType: ErrorType) {
        self.role = role
        self.content = content
        self.timestamp = timestamp
        self.sources = nil
        self.isError = true
        self.errorType = errorType
    }
}

// MARK: - Source Citation

struct SourceCitation: Identifiable, Codable {
    let id = UUID()
    let documentId: Int64
    let documentName: String
    let pageStart: Int64?
    let pageEnd: Int64?
    let similarity: Float
    let filePath: String

    var pageDisplay: String {
        if let start = pageStart, let end = pageEnd, start != end {
            return "pp. \(start)-\(end)"
        } else if let start = pageStart {
            return "p. \(start)"
        } else {
            return "no page info"
        }
    }
}

// MARK: - Tool Call

struct ToolCall: Identifiable, Codable {
    let id = UUID()
    let toolName: String
    let arguments: String
    let result: String
    let timestamp: Date
    let duration: TimeInterval

    var formattedDuration: String {
        String(format: "%.2f", duration) + "s"
    }
}
