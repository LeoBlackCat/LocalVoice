//
//  Folder.swift
//  tts
//
//  Created by Leo on 11/22/25.
//


struct Folder: Identifiable {
    let id: Int64
    let name: String
    let color: String?  // Hex color for UI
    let icon: String?   // SF Symbol name
    let summary: String?  // Generated from all doc summaries
    let summaryDate: Date?
    let createdDate: Date
    let documentCount: Int
}
