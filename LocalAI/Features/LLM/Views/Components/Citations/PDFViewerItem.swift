//
//  PDFViewerItem.swift
//  tts
//
//  Created by Leo on 11/22/25.
//


// MARK: - PDF Viewer Item

struct PDFViewerItem: Identifiable {
    let id = UUID()
    let path: String
    let page: Int
}