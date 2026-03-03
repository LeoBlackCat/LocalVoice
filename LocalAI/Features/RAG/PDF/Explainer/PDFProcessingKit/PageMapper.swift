import PDFKit
import Foundation

/// Maps PDF pages to chapters using text matching
public class PageMapper {

    public init() {}

    /// Map pages to chapters
    public func mapPages(
        to chapters: [String],
        in pdf: PDFDocument
    ) -> [(chapter: String, pages: [Int])] {
        let pageCount = pdf.pageCount
        var chapterPages: [[Int]] = Array(repeating: [], count: chapters.count)
        var currentChapterIndex = 0

        for pageNum in 0..<pageCount {
            guard let page = pdf.page(at: pageNum),
                  let pageText = page.string else {
                continue
            }

            // Check if we should switch to next chapter
            if let newChapterIndex = detectChapterOnPage(
                pageText: pageText,
                chapters: chapters,
                currentChapterIndex: currentChapterIndex
            ) {
                currentChapterIndex = newChapterIndex
            }

            chapterPages[currentChapterIndex].append(pageNum + 1)
        }

        // Build result
        var result: [(chapter: String, pages: [Int])] = []
        for (index, pages) in chapterPages.enumerated() {
            if !pages.isEmpty {
                result.append((chapter: chapters[index], pages: pages))
            }
        }

        return result
    }

    /// Detect if a page starts a new chapter (sequential only)
    private func detectChapterOnPage(
        pageText: String,
        chapters: [String],
        currentChapterIndex: Int
    ) -> Int? {
        // Only look for NEXT chapter (not all future chapters!)
        if currentChapterIndex + 1 >= chapters.count {
            return nil  // Already at last chapter
        }

        let nextChapterIndex = currentChapterIndex + 1
        let nextChapterTitle = chapters[nextChapterIndex]

        let normalizedPage = pageText.lowercased()
        let normalizedTitle = nextChapterTitle.lowercased()

        // Strategy 1: Look for chapter number markers like "LECTURE 23", "Chapter 23"
        let chapterNumber = nextChapterIndex + 1  // 1-indexed
        let patterns = [
            "lecture \(chapterNumber)",
            "chapter \(chapterNumber)",
            "lecture\(chapterNumber)",
            "chapter\(chapterNumber)",
            "\(chapterNumber).",
            "[\(chapterNumber)]"
        ]

        for pattern in patterns {
            if normalizedPage.contains(pattern) {
                return nextChapterIndex
            }
        }

        // Strategy 2: Look for 80% of title words
        let titleWords = normalizedTitle.components(separatedBy: .whitespaces)
            .filter { $0.count > 3 }

        if titleWords.count >= 3 {
            let matchCount = titleWords.filter { normalizedPage.contains($0) }.count

            // Require 80% match AND at least 3 words
            if matchCount >= max(3, (titleWords.count * 4) / 5) {
                return nextChapterIndex
            }
        }

        return nil  // Not confident - stay in current chapter
    }
}
