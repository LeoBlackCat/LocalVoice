//
//  PDFViewerFromCitationSheet.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI


// MARK: - PDF Viewer Sheet (for source citations)

@available(iOS 18.0, *)
struct PDFViewerFromCitationSheet: View {
    let pdfPath: String
    let initialPage: Int
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            PDFKitView(pdfPath: pdfPath, initialPage: initialPage)
                .navigationTitle("Document")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Done") {
                            dismiss()
                        }
                    }
                }
        }
    }
}
