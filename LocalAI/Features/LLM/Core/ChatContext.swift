//
//  ChatContext.swift
//  Chat context model for scoped RAG conversations
//
//  Defines the scope of a chat session: global, specific document, or folder
//

import Foundation

@available(iOS 18.0, *)
enum ChatContext: Equatable {
    case assistant  // Plain chat without RAG
    case global  // Search all documents
    case document(id: Int64, title: String?, summary: String?)  // Search within specific document
    case folder(id: Int64, name: String, summary: String?)  // Search within folder's documents
    case persona(id: Int64, name: String, bio: String?)  // Chat with AI persona

    var displayName: String {
        switch self {
        case .assistant:
            return "AI Assistant"
        case .global:
            return "All Documents"
        case .document(_, let title, _):
            return title ?? "Document"
        case .folder(_, let name, _):
            return name
        case .persona(_, let name, _):
            return "Chat with \(name)"
        }
    }

    var isScoped: Bool {
        switch self {
        case .assistant, .global:
            return false
        case .document, .folder, .persona:
            return true
        }
    }

    /// Whether this context uses RAG (document search)
    var usesRAG: Bool {
        switch self {
        case .assistant:
            return false
        case .global, .document, .folder:
            return true
        case .persona:
            return false  // Persona uses PersonaRAGTool, not document RAG
        }
    }

    var contextDescription: String {
        switch self {
        case .assistant:
            return "You are a helpful AI assistant."
        case .global:
            return "You have access to all indexed documents."
        case .document(_, let title, let summary):
            let titleStr = title ?? "this document"
            if let summary = summary {
                return "You are chatting about \(titleStr). Document summary: \(summary)"
            } else {
                return "You are chatting about \(titleStr)."
            }
        case .folder(_, let name, let summary):
            if let summary = summary {
                return "You are chatting about the '\(name)' folder. Folder summary: \(summary)"
            } else {
                return "You are chatting about the '\(name)' folder."
            }
        case .persona(_, let name, let bio):
            return "You are \(name). \(bio ?? "") Respond in first person as this persona."
        }
    }

}
