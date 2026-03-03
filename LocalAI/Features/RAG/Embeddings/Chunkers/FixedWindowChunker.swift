//
//  FixedWindowChunker.swift
//  tts
//
//  Created by Leo on 11/22/25.
//


// MARK: - Fixed Window Chunker

/// Sliding window with fixed token count and overlap
class FixedWindowChunker: TextChunker {
    let strategy = "fixed-window"
    private let tokenCounter = TokenCounter()

    func chunk(_ text: String, chunkSize: Int, overlap: Int) async throws -> [ChunkedText] {
        print("🔪 [FixedWindow] Chunking with size=\(chunkSize), overlap=\(overlap)")

        try await tokenCounter.loadTokenizer()

        // Split into tokens (approximate with words for simplicity)
        let words = text.split(separator: " ").map(String.init)
        var chunks: [ChunkedText] = []
        var i = 0
        var currentCharPos = 0

        while i < words.count {
            var current: [String] = []
            var currentTokens = 0
            var j = i

            // Collect words until we hit chunk size
            while j < words.count && currentTokens < chunkSize {
                let word = words[j]
                let wordTokens = try tokenCounter.count(word)

                if currentTokens + wordTokens > chunkSize && !current.isEmpty {
                    break
                }

                current.append(word)
                currentTokens += wordTokens
                j += 1
            }

            if current.isEmpty {
                break
            }

            let chunkText = current.joined(separator: " ")

            chunks.append(ChunkedText(
                text: chunkText,
                charStart: currentCharPos,
                charEnd: currentCharPos + chunkText.count,
                estimatedTokens: currentTokens
            ))

            currentCharPos += chunkText.count + 2

            // Slide window by (chunkSize - overlap)
            let step = max(1, chunkSize - overlap)

            // Find position to step forward (in tokens)
            var stepTokens = 0
            var stepCount = 0

            for k in i..<j {
                let wordTokens = try tokenCounter.count(words[k])
                stepTokens += wordTokens
                stepCount += 1

                if stepTokens >= step {
                    break
                }
            }

            i += max(1, stepCount)
        }

        print("✅ [FixedWindow] Created \(chunks.count) chunks")

        return chunks
    }
}