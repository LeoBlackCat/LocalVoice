//
//  SearchResult.swift
//  tts
//
//  Created by Leo on 11/22/25.
//


struct SearchResult {
    let chunk: StoredChunk
    let document: StoredDocument
    let distance: Float  // Lower = more similar

    var similarity: Float {
        // Convert distance to similarity score (0-1)
        return 1.0 / (1.0 + distance)
    }
}