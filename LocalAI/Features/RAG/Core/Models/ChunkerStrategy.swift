//
//  ChunkerStrategy.swift
//  tts
//
//  Created by Leo on 11/22/25.
//


// MARK: - Chunker Strategy Enum

enum ChunkerStrategy: String, CaseIterable {
    case smart = "smart"
    case sentence = "sentence"
    case fixed = "fixed"

    var displayName: String {
        switch self {
        case .smart: return "Smart (Hierarchical)"
        case .sentence: return "Sentence"
        case .fixed: return "Fixed-Window"
        }
    }

    func createChunker() -> TextChunker {
        switch self {
        case .smart: return SmartChunker()
        case .sentence: return SentenceChunker()
        case .fixed: return FixedWindowChunker()
        }
    }
}