//
//  PDFParser.swift
//  PDF text extraction with page tracking
//
//  Extracts text from PDFs with precise page-level metadata
//

import Foundation
import PDFKit

/// Result of PDF parsing with page-level structure
struct ExtractedDocument {
    let text: String              // Full document text
    let pageTexts: [PageText]     // Per-page text with metadata
    let metadata: PDFMetadata
}

/// Text from a single page
struct PageText {
    let pageNumber: Int           // 1-indexed page number
    let text: String              // Raw text from this page
    let charStart: Int            // Start position in full document
    let charEnd: Int              // End position in full document
}

/// PDF metadata
struct PDFMetadata {
    let filename: String
    let pageCount: Int
    let title: String?
    let author: String?
    let creationDate: Date?
    let fileSize: Int64           // Bytes
}

enum PDFParserError: LocalizedError {
    case cannotOpenPDF
    case emptyDocument
    case pageExtractionFailed(Int)

    var errorDescription: String? {
        switch self {
        case .cannotOpenPDF:
            return "Cannot open PDF file"
        case .emptyDocument:
            return "PDF contains no extractable text"
        case .pageExtractionFailed(let page):
            return "Failed to extract text from page \(page)"
        }
    }
}

class PDFParser {

    /// Extract text from PDF with full page tracking
    func extractText(from url: URL) throws -> ExtractedDocument {
        print("📄 [PDF] Parsing: \(url.lastPathComponent)")

        // Load PDF
        guard let document = PDFDocument(url: url) else {
            throw PDFParserError.cannotOpenPDF
        }

        let pageCount = document.pageCount
        print("   Pages: \(pageCount)")

        guard pageCount > 0 else {
            throw PDFParserError.emptyDocument
        }

        // Extract text page by page
        var pageTexts: [PageText] = []
        var fullText = ""
        var currentCharPos = 0

        for pageIndex in 0..<pageCount {
            guard let page = document.page(at: pageIndex) else {
                print("⚠️  [PDF] Warning: Could not load page \(pageIndex + 1)")
                continue
            }

            let pageText = page.string ?? ""

            // Clean up page text (normalize whitespace)
            let cleanedText = normalizeWhitespace(pageText)

            let charStart = currentCharPos
            let charEnd = currentCharPos + cleanedText.count

            pageTexts.append(PageText(
                pageNumber: pageIndex + 1,
                text: cleanedText,
                charStart: charStart,
                charEnd: charEnd
            ))

            // Add to full document
            if !fullText.isEmpty && !cleanedText.isEmpty {
                fullText += "\n\n"  // Page separator
                currentCharPos += 2
            }
            fullText += cleanedText
            currentCharPos += cleanedText.count
        }

        guard !fullText.isEmpty else {
            throw PDFParserError.emptyDocument
        }

        // Extract metadata
        let metadata = extractMetadata(from: document, url: url)

        print("✅ [PDF] Extracted \(fullText.count) chars from \(pageCount) pages")

        return ExtractedDocument(
            text: fullText,
            pageTexts: pageTexts,
            metadata: metadata
        )
    }

    /// Find which page a character position belongs to
    func findPage(for charPosition: Int, in pageTexts: [PageText]) -> Int? {
        guard !pageTexts.isEmpty else { return nil }

        for page in pageTexts {
            if charPosition >= page.charStart && charPosition < page.charEnd {
                return page.pageNumber
            }
        }

        // If position is beyond all pages, assign to the last page
        // This handles cases where final pages are empty or chunks extend past page boundaries
        if let lastPage = pageTexts.last, charPosition >= lastPage.charEnd {
            return lastPage.pageNumber
        }

        return nil
    }

    /// Find page range for a text span
    func findPageRange(start: Int, end: Int, in pageTexts: [PageText]) -> (start: Int, end: Int)? {
        guard let startPage = findPage(for: start, in: pageTexts),
              let endPage = findPage(for: end - 1, in: pageTexts) else {
            return nil
        }
        return (startPage, endPage)
    }

    // MARK: - Private Helpers

    private func extractMetadata(from document: PDFDocument, url: URL) -> PDFMetadata {
        // Get file size
        let fileSize = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? 0

        return PDFMetadata(
            filename: url.lastPathComponent,
            pageCount: document.pageCount,
            title: document.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String,
            author: document.documentAttributes?[PDFDocumentAttribute.authorAttribute] as? String,
            creationDate: document.documentAttributes?[PDFDocumentAttribute.creationDateAttribute] as? Date,
            fileSize: fileSize
        )
    }

    private func normalizeWhitespace(_ text: String) -> String {
        // Replace multiple whitespace with single space
        let normalized = text.replacingOccurrences(
            of: #"\s+"#,
            with: " ",
            options: .regularExpression
        )
        return normalized.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
