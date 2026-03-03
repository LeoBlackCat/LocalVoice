//
//  StoredDocument.swift
//  tts
//
//  Created by Leo on 11/22/25.
//


struct StoredDocument: Identifiable {
    let id: Int64
    let filename: String
    let filePath: String
    let indexedDate: Date
    let chunkCount: Int
    let totalTokens: Int
    let chunkerStrategy: String  // "smart", "sentence", "fixed"
    let embeddingMethod: String  // "mltensor", "onnx"
    let title: String?  // Short generated title (2-5 words)
    let summary: String?  // Brief summary of document
    let summaryDate: Date?  // When summary was generated
    let folderId: Int64?  // Folder this document belongs to (nil = uncategorized)
    let folderName: String?  // Cached folder name for display
}