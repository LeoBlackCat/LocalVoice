//
//  SentenceChunker.swift
//  tts
//
//  Created by Leo on 11/22/25.
//


// MARK: - Sentence Chunker (Simple)

/// Ported from Python "sentence" strategy
/// Packs sentences without overlap
class SentenceChunker: TextChunker {
    let strategy = "sentence"
    private let tokenCounter = TokenCounter()

    func chunk(_ text: String, chunkSize: Int, overlap: Int) async throws -> [ChunkedText] {
        print("🔪 [Sentence] Chunking with size=\(chunkSize)")

        try await tokenCounter.loadTokenizer()

        let sentences = splitSentences(text)
        var chunks: [ChunkedText] = []
        var current: [String] = []
        var currentTokens = 0
        var currentCharPos = 0

        for sentence in sentences {
            let sentenceTokens = try tokenCounter.count(sentence)

            if currentTokens + sentenceTokens > chunkSize && !current.isEmpty {
                // Flush current chunk
                let chunkText = current.joined(separator: " ")
                let normalized = normalizeWhitespace(chunkText)

                chunks.append(ChunkedText(
                    text: normalized,
                    charStart: currentCharPos,
                    charEnd: currentCharPos + normalized.count,
                    estimatedTokens: currentTokens
                ))

                currentCharPos += normalized.count + 2
                current = []
                currentTokens = 0
            }

            current.append(sentence)
            currentTokens += sentenceTokens
        }

        // Flush remaining
        if !current.isEmpty {
            let chunkText = current.joined(separator: " ")
            let normalized = normalizeWhitespace(chunkText)

            chunks.append(ChunkedText(
                text: normalized,
                charStart: currentCharPos,
                charEnd: currentCharPos + normalized.count,
                estimatedTokens: currentTokens
            ))
        }

        print("✅ [Sentence] Created \(chunks.count) chunks")

        return chunks
    }

    private func splitSentences(_ text: String) -> [String] {
        let pattern = #"(?<=[.!?。！？])\s+"#
        let sentences = text.split(using: pattern)
        return sentences.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    }
}