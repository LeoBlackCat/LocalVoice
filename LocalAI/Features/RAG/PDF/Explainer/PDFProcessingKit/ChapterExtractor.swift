import Foundation

#if canImport(FoundationModels)
import FoundationModels
#endif

/// Extracts chapter titles from TOC text
@available(macOS 26.0, iOS 18.0, *)
public class ChapterExtractor {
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

    /// Extract chapter titles from TOC text
    public func extractChapters(from tocText: String) async throws -> [String] {
        // Limit to 5000 chars to fit in 4K context
        let limitedText = tocText.count > 5000
            ? String(tocText.prefix(5000))
            : tocText

        let prompt = Prompts.chapterExtraction(tocText: limitedText)

        let modelName = useLocalLLM ? "local-llm" : "apple-foundation"
        let requestLog = """
        Model: \(modelName)
        Task: Extract chapter titles
        Content length: \(limitedText.count) chars

        Prompt:
        \(prompt)
        """

        do {
            var titles: String = ""

            if useLocalLLM, let context = llamaContext {
                // Use local LLM
                let fullPrompt = buildLocalLLMPrompt(system: SystemInstructions.structuredExtractor, user: prompt)
                let result = try context.generate(
                    prompt: fullPrompt,
                    maxTokens: 512,
                    temperature: 0.3,
                    topK: 40,
                    topP: 0.9,
                    stopSequences: ["<|im_end|>", "<|endoftext|>", "<end_of_turn>"],
                    useRandomSeed: false
                )
                titles = result.text.trimmingCharacters(in: .whitespacesAndNewlines)
                logger.log(request: requestLog, response: titles)
            } else if #available(iOS 26.0, *) {
                let session = LanguageModelSession(instructions: SystemInstructions.structuredExtractor)
                let options = GenerationOptions(sampling: .greedy)
                let response = try await session.respond(to: prompt, options: options)
                titles = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
                logger.log(request: requestLog, response: titles)
            }

            // Parse into array and normalize
            let chapters = titles.components(separatedBy: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .map { normalizeTitle($0) }  // Normalize for TTS

            // Filter out front matter
            return filterFrontMatter(chapters)

        } catch {
            logger.log(request: requestLog, response: "", error: error.localizedDescription)
            throw error
        }
    }

    /// Normalize chapter title for TTS
    private func normalizeTitle(_ title: String) -> String {
        // Remove special characters but keep letters, numbers, spaces, apostrophes, commas, hyphens
        let allowedCharacters = CharacterSet.alphanumerics
            .union(CharacterSet.whitespaces)
            .union(CharacterSet(charactersIn: "'-,"))

        let filtered = title.unicodeScalars.filter { allowedCharacters.contains($0) }
        var cleaned = String(String.UnicodeScalarView(filtered))

        // Normalize whitespace
        cleaned = cleaned.components(separatedBy: .whitespaces)
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        // Convert to title case (capitalize first letter of each word)
        let words = cleaned.components(separatedBy: " ")
        let titleCased = words.map { word -> String in
            guard !word.isEmpty else { return word }

            // Keep certain small words lowercase unless they're first
            let smallWords = ["a", "an", "the", "and", "but", "or", "for", "nor", "on", "at", "to", "from", "by", "of", "in"]
            let lowerWord = word.lowercased()

            if smallWords.contains(lowerWord) && words.first != word {
                return lowerWord
            }

            // Capitalize first letter, lowercase the rest
            return word.prefix(1).uppercased() + word.dropFirst().lowercased()
        }

        return titleCased.joined(separator: " ")
    }

    /// Filter out common front matter titles
    private func filterFrontMatter(_ chapters: [String]) -> [String] {
        let frontMatterKeywords = [
            "introduction", "professor biography", "biography",
            "course scope", "scope", "preface", "foreword",
            "about the author", "acknowledgments", "contents"
        ]

        return chapters.filter { chapter in
            let lower = chapter.lowercased()
            // Skip if it's a short title matching front matter
            if chapter.count < 25 {
                for keyword in frontMatterKeywords {
                    if lower == keyword || lower.hasPrefix(keyword + " ") {
                        return false
                    }
                }
            }
            return true
        }
    }
}
