//
//  RAGDatabaseError.swift
//  tts
//
//  Created by Leo on 11/22/25.
//


// MARK: - Database Errors

enum RAGDatabaseError: Error, LocalizedError {
    case notInitialized
    case documentNotFound
    case invalidEmbeddingDimension
    case queryFailed(String)
    case insertFailed(String)

    var errorDescription: String? {
        switch self {
        case .notInitialized:
            return "Database not initialized"
        case .documentNotFound:
            return "Document not found"
        case .invalidEmbeddingDimension:
            return "Embedding dimension mismatch (expected 384)"
        case .queryFailed(let msg):
            return "Query failed: \(msg)"
        case .insertFailed(let msg):
            return "Insert failed: \(msg)"
        }
    }
}