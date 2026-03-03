import PDFKit
import Foundation

#if canImport(FoundationModels)
import FoundationModels
#endif

/// Detects Table of Contents pages in a PDF
@available(macOS 26.0, iOS 18.0, *)
public class TOCDetector {
    private let logger: Logger
    private weak var llamaContext: LlamaContext?
    private let useLocalLLM: Bool

    init(logger: Logger, llamaContext: LlamaContext? = nil, useLocalLLM: Bool = false) {
        self.logger = logger
        self.llamaContext = llamaContext
        self.useLocalLLM = useLocalLLM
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

    /// Detect TOC pages with progress callback
    public func detectTOCPages(
        in pdf: PDFDocument,
        progressHandler: @escaping @Sendable (Int, Int) -> Void
    ) async throws -> [Int] {
        let pageCount = pdf.pageCount
        let pagesToCheck = min(15, pageCount)

        var tocPages: [Int] = []

        for pageNum in 0..<pagesToCheck {
            progressHandler(pageNum + 1, pagesToCheck)

            guard let page = pdf.page(at: pageNum),
                  let pageText = page.string,
                  pageText.count > 100 else {
                continue
            }

            // Limit page text to fit in context
            let truncatedText = pageText.count > 3000
                ? String(pageText.prefix(3000))
                : pageText

            let prompt = Prompts.tocDetection(pageText: truncatedText)

            let modelName = useLocalLLM ? "local-llm" : "apple-foundation"
            let requestLog = """
            Model: \(modelName)
            Page: \(pageNum + 1)

            Prompt:
            \(prompt)
            """

            var answer: String = ""

            if useLocalLLM, let context = llamaContext {
                // Use local LLM
                let fullPrompt = buildLocalLLMPrompt(system: SystemInstructions.documentAnalyzer, user: prompt)
                let result = try context.generate(
                    prompt: fullPrompt,
                    maxTokens: 32,
                    temperature: 0.1,
                    topK: 40,
                    topP: 0.9,
                    stopSequences: ["<|im_end|>", "<|endoftext|>", "<end_of_turn>"],
                    useRandomSeed: false
                )
                answer = result.text.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                logger.log(request: requestLog, response: answer)
            } else if #available(iOS 26.0, *) {
                let session = LanguageModelSession(instructions: SystemInstructions.documentAnalyzer)
                let options = GenerationOptions(sampling: .greedy)
                let response = try await session.respond(to: prompt, options: options)
                answer = response.content.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                logger.log(request: requestLog, response: answer)
            }

            if answer.contains("YES") {
                tocPages.append(pageNum + 1)  // 1-indexed
            }
        }

        // Fill in gaps: if we found pages 10 and 12, include 11
        if !tocPages.isEmpty {
            let minPage = tocPages.min()!
            let maxPage = tocPages.max()!
            return Array(minPage...maxPage)
        }

        return tocPages
    }

    /// Extract text from TOC pages
    public func extractTOCText(from pdf: PDFDocument, pages: [Int]) -> String {
        var output = ""

        for pageNum in pages {
            if let page = pdf.page(at: pageNum - 1), let text = page.string {
                output += "=== PAGE \(pageNum) ===\n\(text)\n\n"
            }
        }

        return output
    }
}
