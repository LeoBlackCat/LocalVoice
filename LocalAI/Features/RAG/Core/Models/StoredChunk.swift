//
//  StoredChunk.swift
//  tts
//
//  Created by Leo on 11/22/25.
//


struct StoredChunk {
    let id: Int64
    let documentId: Int64
    let text: String
    let embedding: [Float]
    let pageStart: Int64?
    let pageEnd: Int64?
    let charStart: Int
    let charEnd: Int
    let tokenCount: Int
    let chunkIndex: Int
}
