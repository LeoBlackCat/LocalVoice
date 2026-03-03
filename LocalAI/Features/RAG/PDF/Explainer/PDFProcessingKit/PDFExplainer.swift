import PDFKit
import Foundation

#if canImport(FoundationModels)
import FoundationModels
#endif

/// Main coordinator for PDF processing pipeline
@available(macOS 26.0, iOS 18.0, *)
public class PDFExplainer {
    public typealias ProgressHandler = @Sendable (PDFProcessingStage) -> Void

    // Constants for page-based processing
    private static let pagesPerChunk = 10
    private static let maxPagesToCheck = 15

    private let logger: Logger
    private let tocDetector: TOCDetector
    private let chapterExtractor: ChapterExtractor
    private let pageMapper: PageMapper
    private let chapterExplainer: ChapterExplainer

    // Local LLM fallback
    private weak var llamaContext: LlamaContext?
    private let useLocalLLM: Bool

    /// Error thrown when no AI model is available
    enum InitError: LocalizedError {
        case noModelAvailable

        var errorDescription: String? {
            "No AI model available. Please load a local LLM model in Chat settings, or wait for Foundation Models to download."
        }
    }

    init(logDirectory: URL? = nil, llamaContext: LlamaContext? = nil) throws {
        self.llamaContext = llamaContext

        // Check if Foundation Models are available
        var foundationAvailable = false
        if #available(iOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                foundationAvailable = true
            default:
                foundationAvailable = false
            }
        }

        // Use local LLM if Foundation Models unavailable and we have a context
        self.useLocalLLM = !foundationAvailable && llamaContext != nil

        // Fail early if neither option is available
        guard foundationAvailable || llamaContext != nil else {
            throw InitError.noModelAvailable
        }

        let modelName = useLocalLLM ? "local-llm" : "apple-foundation"
        self.logger = Logger(model: modelName, logDirectory: logDirectory)
        self.tocDetector = TOCDetector(logger: logger, llamaContext: llamaContext, useLocalLLM: useLocalLLM)
        self.chapterExtractor = ChapterExtractor(logger: logger, llamaContext: llamaContext, useLocalLLM: useLocalLLM)
        self.pageMapper = PageMapper()
        self.chapterExplainer = ChapterExplainer(logger: logger, llamaContext: llamaContext, useLocalLLM: useLocalLLM)

        if useLocalLLM {
            print("📄 [PDFExplainer] Using local LLM fallback (Foundation Models unavailable)")
        } else {
            print("📄 [PDFExplainer] Using Apple Foundation Models")
        }
    }

    /// Process PDF and return conversational explanation
    public func explain(
        pdf: PDFDocument,
        pdfURL: URL? = nil,
        forcePageMode: Bool = false,
        progressHandler: @escaping ProgressHandler
    ) async throws -> String {
        // Get title and author using smart fallback
        let (title, author, method) = try await getTitleAndAuthor(pdf: pdf, url: pdfURL)

        print("  📖 Title: \(title)")
        print("  ✍️  Author: \(author)")
        print("  🔍 Method: \(method)")

        // Check if we should use page-based processing
        if forcePageMode {
            print("  📄 Mode: Page-based (forced)")
            return try await explainByPages(pdf: pdf, title: title, author: author, progressHandler: progressHandler)
        }

        // Step 1: Find TOC pages
        let tocPages = try await tocDetector.detectTOCPages(in: pdf) { current, total in
            progressHandler(.findingTOC(currentPage: current, totalPages: total))
        }

        if tocPages.isEmpty {
            print("  📄 Mode: Page-based (no TOC found)")
            return try await explainByPages(pdf: pdf, title: title, author: author, progressHandler: progressHandler)
        }

        print("  📄 Mode: Chapter-based")

        print("  ✓ Found TOC on pages: \(tocPages.map(String.init).joined(separator: ", "))")

        // Step 2: Extract chapters
        progressHandler(.extractingChapters)
        let tocText = tocDetector.extractTOCText(from: pdf, pages: tocPages)
        let chapters = try await chapterExtractor.extractChapters(from: tocText)

        if chapters.isEmpty {
            throw NSError(
                domain: "PDFExplainer",
                code: -2,
                userInfo: [NSLocalizedDescriptionKey: "No chapters found in TOC"]
            )
        }

        // Step 3: Map pages to chapters
        progressHandler(.mappingPages)
        let chapterPages = pageMapper.mapPages(to: chapters, in: pdf)

        // Step 4: Generate explanation
        let intro = try await chapterExplainer.createIntro(title: title, author: author, chapters: chapters)
        let explanations = try await chapterExplainer.explainChapters(chapterPages, in: pdf) { current, total in
            progressHandler(.explainingChapters(current: current, total: total))
        }

        // Build final text
        var result = intro + "\n\n"
        for item in explanations {
            // Add chapter title with period, then explanation
            result += "\(item.chapter).\n\(item.explanation)\n\n"
        }

        progressHandler(.complete)
        return result
    }

    /// Get detailed chapter mappings (for debugging/inspection)
    public func getChapterMappings(pdf: PDFDocument) async throws -> [(chapter: String, pages: [Int])] {
        let tocPages = try await tocDetector.detectTOCPages(in: pdf) { _, _ in }
        let tocText = tocDetector.extractTOCText(from: pdf, pages: tocPages)
        let chapters = try await chapterExtractor.extractChapters(from: tocText)
        return pageMapper.mapPages(to: chapters, in: pdf)
    }

    /// Process very small documents (1-4 pages) with special handling
    private func explainSmallDocument(
        pdf: PDFDocument,
        title: String,
        author: String
    ) async throws -> String {
        // Extract all text
        var allText = ""
        for i in 0..<pdf.pageCount {
            if let page = pdf.page(at: i), let text = page.string {
                allText += text + " "
            }
        }

        let limitedText = allText.count > 3000 ? String(allText.prefix(3000)) : allText
        let prompt = Prompts.smallDocumentDescription(title: title, author: author, content: limitedText)

        let modelName = useLocalLLM ? "local-llm" : "apple-foundation"
        let requestLog = """
        Model: \(modelName)
        Task: Describe small document (\(pdf.pageCount) pages)

        Prompt:
        \(prompt)
        """

        do {
            if useLocalLLM, let context = llamaContext {
                // Use local LLM
                let fullPrompt = buildLocalLLMPrompt(system: SystemInstructions.documentAnalyzer, user: prompt)
                let result = try context.generate(
                    prompt: fullPrompt,
                    maxTokens: 1024,
                    temperature: 0.3,
                    topK: 40,
                    topP: 0.9,
                    stopSequences: ["<|im_end|>", "<|endoftext|>", "<end_of_turn>"],
                    useRandomSeed: false
                )
                let description = result.text.trimmingCharacters(in: .whitespacesAndNewlines)
                logger.log(request: requestLog, response: description)
                return description
            } else if #available(iOS 26.0, *) {
                let session = LanguageModelSession(instructions: SystemInstructions.documentAnalyzer)
                let options = GenerationOptions(sampling: .greedy)
                let response = try await session.respond(to: prompt, options: options)
                let description = response.content.trimmingCharacters(in: .whitespacesAndNewlines)

                logger.log(request: requestLog, response: description)
                return description
            } else {
                return ""
            }

        } catch {
            logger.log(request: requestLog, response: "", error: error.localizedDescription)
            throw error
        }
    }

    /// Build prompt for local LLM (Qwen2 format)
    private func buildLocalLLMPrompt(system: String, user: String) -> String {
        """
        <|im_start|>system
        \(system)<|im_end|>
        <|im_start|>user
        \(user)<|im_end|>
        <|im_start|>assistant
        """
    }

    /// Process PDF by pages when no TOC is available
    private func explainByPages(
        pdf: PDFDocument,
        title: String,
        author: String,
        progressHandler: @escaping ProgressHandler
    ) async throws -> String {
        let pageCount = pdf.pageCount

        // Very small documents (1-4 pages) - special handling
        if pageCount <= 4 {
            return try await explainSmallDocument(pdf: pdf, title: title, author: author)
        }

        // Determine chunking strategy
        let chunks: [(start: Int, end: Int)]
        let showPageNumbers: Bool

        if pageCount < 12 {
            // Small (5-11 pages) - single chunk, no page numbers
            chunks = [(0, pageCount)]
            showPageNumbers = false
        } else if pageCount < 20 {
            // Medium (12-19 pages) - split into 2 parts
            let midPoint = pageCount / 2
            chunks = [(0, midPoint), (midPoint, pageCount)]
            showPageNumbers = true
        } else if pageCount < 40 {
            // Large (20-39 pages) - split into 3 parts
            let third = pageCount / 3
            chunks = [(0, third), (third, third * 2), (third * 2, pageCount)]
            showPageNumbers = true
        } else {
            // Very large (40+ pages) - use 10-page chunks
            var tempChunks: [(start: Int, end: Int)] = []
            var start = 0
            while start < pageCount {
                let end = min(start + Self.pagesPerChunk, pageCount)
                tempChunks.append((start, end))
                start = end
            }
            chunks = tempChunks
            showPageNumbers = true
        }

        // Generate intro
        let intro = try await chapterExplainer.createIntro(
            title: title,
            author: author,
            chapters: [] // No chapters for page-based mode
        )

        var result = intro + "\n\n"

        // Process chunks
        for (chunkIndex, chunk) in chunks.enumerated() {
            progressHandler(.explainingPages(current: chunkIndex + 1, total: chunks.count))

            // Extract text from chunk
            var chunkText = ""
            for pageNum in chunk.start..<chunk.end {
                if let page = pdf.page(at: pageNum), let text = page.string {
                    chunkText += text + " "
                }
            }

            if chunkText.isEmpty {
                continue
            }

            // Limit text to fit in context
            let limitedText = chunkText.count > 3000 ? String(chunkText.prefix(3000)) : chunkText
            let prompt = Prompts.chapterExplanation(content: limitedText)

            let modelName = useLocalLLM ? "local-llm" : "apple-foundation"
            let requestLog = """
            Model: \(modelName)
            Task: Explain pages \(chunk.start + 1)-\(chunk.end)

            Prompt:
            \(prompt)
            """

            do {
                var explanation: String = ""

                if useLocalLLM, let context = llamaContext {
                    // Use local LLM
                    let fullPrompt = buildLocalLLMPrompt(system: SystemInstructions.friendlyBookNarrator, user: prompt)
                    let result = try context.generate(
                        prompt: fullPrompt,
                        maxTokens: 1024,
                        temperature: 0.5,
                        topK: 40,
                        topP: 0.9,
                        stopSequences: ["<|im_end|>", "<|endoftext|>", "<end_of_turn>"],
                        useRandomSeed: false
                    )
                    explanation = result.text.trimmingCharacters(in: .whitespacesAndNewlines)
                    logger.log(request: requestLog, response: explanation)
                } else if #available(iOS 26.0, *) {
                    let session = LanguageModelSession(instructions: SystemInstructions.friendlyBookNarrator)
                    let options = GenerationOptions(sampling: .greedy)
                    let response = try await session.respond(to: prompt, options: options)
                    explanation = response.content.trimmingCharacters(in: .whitespacesAndNewlines)

                    // Check if response contains safety filter messages
                    let lowerExplanation = explanation.lowercased()
                    if lowerExplanation.contains("sorry") && (lowerExplanation.contains("can't") || lowerExplanation.contains("cannot")) {
                        logger.log(request: requestLog, response: explanation, error: "Safety filter in response")
                        print("    ⚠️  Skipped pages \(chunk.start + 1)-\(chunk.end) (safety filter)")
                        continue
                    }

                    logger.log(request: requestLog, response: explanation)
                }

                // Add to result (with or without page numbers)
                if !explanation.isEmpty {
                    if showPageNumbers {
                        result += "Pages \(chunk.start + 1)-\(chunk.end).\n" + explanation + "\n\n"
                    } else {
                        result += explanation + "\n\n"
                    }
                }
            } catch let error as NSError {
                let errorMsg = error.localizedDescription.lowercased()
                if errorMsg.contains("unsafe") || errorMsg.contains("cannot") || errorMsg.contains("sorry") {
                    logger.log(request: requestLog, response: "", error: "Safety filter: \(error.localizedDescription)")
                    print("    ⚠️  Skipped pages \(chunk.start + 1)-\(chunk.end) (safety filter)")
                    continue
                }
                logger.log(request: requestLog, response: "", error: error.localizedDescription)
                throw error
            }
        }

        progressHandler(.complete)
        return result
    }

    // MARK: - Title/Author Extraction Helpers

    /// Check if metadata value is valid (not generic/empty)
    private func isValidMetadata(_ value: String?) -> Bool {
        guard let value = value, !value.isEmpty else { return false }

        let blacklist = ["(none)", "untitled", "unknown", "document", "microsoft word"]
        let lowerValue = value.lowercased()

        // Check blacklist
        for invalid in blacklist {
            if lowerValue == invalid || lowerValue.hasPrefix(invalid + " ") {
                return false
            }
        }

        // Check for file extensions
        let fileExtensions = [".indd", ".pdf", ".docx", ".doc", ".txt"]
        for ext in fileExtensions {
            if lowerValue.contains(ext) {
                return false
            }
        }

        // Must be at least 3 characters
        return value.count >= 3
    }

    /// Extract title from filename as last resort
    private func titleFromFilename(_ url: URL?) -> String {
        guard let url = url else { return "Unknown Title" }

        let filename = url.deletingPathExtension().lastPathComponent
        // Clean up common patterns
        return filename
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .trimmingCharacters(in: .whitespaces)
    }

    /// Get title and author using fallback chain: metadata -> LLM -> filename
    private func getTitleAndAuthor(pdf: PDFDocument, url: URL?) async throws -> (title: String, author: String, method: String) {
        var finalTitle = "Unknown Title"
        var finalAuthor = "Unknown Author"
        var method = "none"

        // Step 1: Try metadata
        if let attrs = pdf.documentAttributes {
            let metaTitle = attrs[PDFDocumentAttribute.titleAttribute] as? String
            let metaAuthor = attrs[PDFDocumentAttribute.authorAttribute] as? String

            let titleValid = isValidMetadata(metaTitle)
            let authorValid = isValidMetadata(metaAuthor)

            if titleValid && authorValid {
                // Both valid - use metadata
                finalTitle = metaTitle!
                finalAuthor = metaAuthor!
                method = "metadata"
                return (finalTitle, finalAuthor, method)
            } else if titleValid {
                // Only title valid - use it, try LLM for author
                finalTitle = metaTitle!
                method = "metadata+llm"
            } else if authorValid {
                // Only author valid - save it, try LLM for title
                finalAuthor = metaAuthor!
                method = "metadata+llm"
            }
        }

        // Step 2: Try LLM extraction if we don't have both
        if finalTitle == "Unknown Title" || finalAuthor == "Unknown Author" {
            do {
                let (llmTitle, llmAuthor) = try await extractTitleAndAuthorWithLLM(doc: pdf, logger: logger)

                // Use LLM results for missing fields
                if finalTitle == "Unknown Title" && llmTitle != "Unknown Title" {
                    finalTitle = llmTitle
                    method = method == "metadata+llm" ? "metadata+llm" : "llm"
                }
                if finalAuthor == "Unknown Author" && llmAuthor != "Unknown Author" {
                    finalAuthor = llmAuthor
                    method = method == "metadata+llm" ? "metadata+llm" : "llm"
                }
            } catch {
                // LLM failed, continue to filename fallback
            }
        }

        // Step 3: Use filename as last resort for title only
        if finalTitle == "Unknown Title" {
            finalTitle = titleFromFilename(url)
            method = finalAuthor != "Unknown Author" ? "filename+metadata" : "filename"
        }

        return (finalTitle, finalAuthor, method)
    }

    /// Extract title and author using LLM
    private func extractTitleAndAuthorWithLLM(doc: PDFDocument, logger: Logger) async throws -> (title: String, author: String) {
        // Extract first 3 pages
        var text = ""
        for i in 0..<min(3, doc.pageCount) {
            if let page = doc.page(at: i), let pageText = page.string {
                text += pageText + "\n"
            }
        }

        let limitedText = text.count > 2000 ? String(text.prefix(2000)) : text
        let prompt = Prompts.titleAndAuthorExtraction(text: limitedText)

        let modelName = useLocalLLM ? "local-llm" : "apple-foundation"
        let requestLog = """
        Model: \(modelName)
        Task: Extract title and author

        Prompt:
        \(prompt)
        """

        do {
            var result: String = ""

            if useLocalLLM, let context = llamaContext {
                // Use local LLM
                let fullPrompt = buildLocalLLMPrompt(system: SystemInstructions.documentAnalyzer, user: prompt)
                let genResult = try context.generate(
                    prompt: fullPrompt,
                    maxTokens: 256,
                    temperature: 0.3,
                    topK: 40,
                    topP: 0.9,
                    stopSequences: ["<|im_end|>", "<|endoftext|>", "<end_of_turn>"],
                    useRandomSeed: false
                )
                result = genResult.text.trimmingCharacters(in: .whitespacesAndNewlines)
                logger.log(request: requestLog, response: result)
            } else if #available(iOS 26.0, *) {
                let session = LanguageModelSession(instructions: SystemInstructions.documentAnalyzer)
                let options = GenerationOptions(sampling: .greedy)
                let response = try await session.respond(to: prompt, options: options)
                result = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
                logger.log(request: requestLog, response: result)
            }

            // Parse result
            var title = "Unknown Title"
            var author = "Unknown Author"

            let lines = result.components(separatedBy: "\n")
            for line in lines {
                if line.lowercased().hasPrefix("title:") {
                    title = line.replacingOccurrences(of: "Title:", with: "")
                        .replacingOccurrences(of: "title:", with: "")
                        .trimmingCharacters(in: .whitespaces)
                } else if line.lowercased().hasPrefix("author:") {
                    author = line.replacingOccurrences(of: "Author:", with: "")
                        .replacingOccurrences(of: "author:", with: "")
                        .trimmingCharacters(in: .whitespaces)
                }
            }

            return (title, author)
        } catch {
            logger.log(request: requestLog, response: "", error: error.localizedDescription)
            throw error
        }
    }
}
