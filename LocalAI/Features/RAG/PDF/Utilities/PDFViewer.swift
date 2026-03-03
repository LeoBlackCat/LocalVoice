//
//  PDFViewer.swift
//  PDF viewer with page navigation
//
//  Displays PDF documents and allows navigation to specific pages
//

import SwiftUI
import PDFKit

@available(iOS 18.0, *)
struct PDFViewerSheet: View {
    let document: StoredDocument
    let initialPage: Int?  // Optional initial page to jump to
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PDFKitView(pdfPath: document.filePath, initialPage: initialPage)
                .navigationTitle(document.title ?? document.filename)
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

struct PDFKitView: UIViewRepresentable {
    let pdfPath: String
    let initialPage: Int?

    func makeUIView(context: Context) -> PDFView {
        let pdfView = PDFView()
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displayDirection = .vertical

        // Resolve PDF path (handles app reinstalls/container ID changes)
        guard let resolvedPath = PDFFileManager.shared.resolvePDFPath(pdfPath) else {
            print("❌ [PDFViewer] Could not resolve PDF path: \(pdfPath)")
            return pdfView
        }

        // Load PDF document
        let url = URL(fileURLWithPath: resolvedPath)
        print("📄 [PDFViewer] Loading PDF from: \(url.path)")

        if let pdfDocument = PDFDocument(url: url) {
            pdfView.document = pdfDocument
            print("✅ [PDFViewer] PDF loaded successfully, pages: \(pdfDocument.pageCount)")

            // Jump to initial page if specified (delayed to ensure view is ready)
            if let page = initialPage,
               page > 0,
               page <= pdfDocument.pageCount,
               let pdfPage = pdfDocument.page(at: page - 1) {  // Page index is 0-based
                print("📄 [PDFViewer] Will jump to page \(page)")

                // Delay the jump until after the view is fully laid out
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    pdfView.go(to: pdfPage)
                    print("✅ [PDFViewer] Jumped to page \(page)")
                }
            }
        } else {
            print("❌ [PDFViewer] Failed to load PDF from: \(resolvedPath)")
        }

        return pdfView
    }

    func updateUIView(_ pdfView: PDFView, context: Context) {
        // Update if needed
    }
}
