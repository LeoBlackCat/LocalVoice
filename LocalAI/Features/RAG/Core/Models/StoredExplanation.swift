//
//  StoredExplanation.swift
//  tts
//
//  Created by Leo on 11/22/25.
//


struct StoredExplanation {
    let id: Int64
    let documentId: Int64
    let documentName: String
    let explanationText: String
    let audioFilePath: String
    let audioDuration: Double
    let voiceId: String
    let createdDate: Date
}