import PDFKit
import Foundation

#if canImport(FoundationModels)
import FoundationModels
#endif

/// Generates conversational explanations for chapters
@available(macOS 26.0, iOS 18.0, *)
public class ChapterExplainer {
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

    /// Generate friendly introduction
    public func createIntro(title: String, author: String, chapters: [String]) async throws -> String {
        let chapterList = chapters.isEmpty ? "" : chapters.prefix(10).joined(separator: ", ")
        let prompt = Prompts.bookIntroduction(title: title, author: author, chapterList: chapterList)

        let modelName = useLocalLLM ? "local-llm" : "apple-foundation"
        let requestLog = """
        Model: \(modelName)
        Task: Create introduction

        Prompt:
        \(prompt)
        """

        do {
            if useLocalLLM, let context = llamaContext {
                // Use local LLM
                let fullPrompt = buildLocalLLMPrompt(system: SystemInstructions.friendlyPodcastNarrator, user: prompt)
                let result = try context.generate(
                    prompt: fullPrompt,
                    maxTokens: 512,
                    temperature: 0.5,
                    topK: 40,
                    topP: 0.9,
                    stopSequences: ["<|im_end|>", "<|endoftext|>", "<end_of_turn>"],
                    useRandomSeed: false
                )
                let intro = result.text.trimmingCharacters(in: .whitespacesAndNewlines)
                logger.log(request: requestLog, response: intro)
                return intro
            } else if #available(iOS 26.0, *) {
                let session = LanguageModelSession(instructions: SystemInstructions.friendlyPodcastNarrator)
                let options = GenerationOptions(sampling: .greedy)
                let response = try await session.respond(to: prompt, options: options)
                let intro = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
                logger.log(request: requestLog, response: intro)
                return intro
            } else {
                return ""
            }
        } catch {
            logger.log(request: requestLog, response: "", error: error.localizedDescription)
            throw error
        }
    }

    /// Explain all chapters with progress callback
    public func explainChapters(
        _ chapterMappings: [(chapter: String, pages: [Int])],
        in pdf: PDFDocument,
        progressHandler: @escaping @Sendable (Int, Int) -> Void
    ) async throws -> [(chapter: String, explanation: String)] {
        var results: [(chapter: String, explanation: String)] = []

        for (index, mapping) in chapterMappings.enumerated() {
            progressHandler(index + 1, chapterMappings.count)

            // Extract text from pages
            var chapterText = ""
            for pageNum in mapping.pages.prefix(10) {  // Max 10 pages per chapter
                if let page = pdf.page(at: pageNum - 1), let text = page.string {
                    chapterText += text + " "
                }
            }

            if chapterText.isEmpty {
                continue
            }

            // Try to explain, skip if safety filter triggers
            if let explanation = try await explainChapter(
                title: mapping.chapter,
                text: chapterText,
                index: index
            ) {
                results.append((chapter: mapping.chapter, explanation: explanation))
            } else {
                // Chapter was skipped due to safety filter
                print("    ⚠️  Skipped chapter '\(mapping.chapter)' (safety filter)")
            }
        }

        return results
    }

    /// Explain a single chapter
    private func explainChapter(title: String, text: String, index: Int) async throws -> String? {
        // Limit text to fit in context
        let limitedText = text.count > 3000 ? String(text.prefix(3000)) : text
        let prompt = Prompts.chapterExplanation(content: limitedText)

        let modelName = useLocalLLM ? "local-llm" : "apple-foundation"
        let requestLog = """
        Model: \(modelName)
        Task: Explain chapter
        Chapter: \(title)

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
                    return nil  // Skip this chapter
                }

                logger.log(request: requestLog, response: explanation)
            }

            return explanation.isEmpty ? nil : explanation

        } catch let error as NSError {
            // Check if it's a safety filter error
            let errorMsg = error.localizedDescription.lowercased()
            if errorMsg.contains("unsafe") || errorMsg.contains("cannot") || errorMsg.contains("sorry") {
                // Safety filter triggered - skip this chapter
                logger.log(request: requestLog, response: "", error: "Safety filter: \(error.localizedDescription)")
                return nil  // Return nil to skip
            }

            // Other errors - propagate
            logger.log(request: requestLog, response: "", error: error.localizedDescription)
            throw error
        }
    }
}
