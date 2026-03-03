//
//  SmartChunker.swift
//  tts
//
//  Created by Leo on 11/22/25.
//


// MARK: - Smart Chunker (Hierarchical)

/// Ported from Python "smart" strategy
/// Hierarchical splitting: sentences → clauses → words
/// With smart overlap preservation
class SmartChunker: TextChunker {
    let strategy = "smart"
    private let tokenCounter = TokenCounter()

    func chunk(_ text: String, chunkSize: Int, overlap: Int) async throws -> [ChunkedText] {
        print("🔪 [Smart] Chunking with size=\(chunkSize), overlap=\(overlap)")

        try await tokenCounter.loadTokenizer()

        // 1. Build text units (sentences, clauses, words)
        let units = try buildUnits(from: text, chunkSize: chunkSize)

        print("   Built \(units.count) units")

        // 2. Assemble into chunks with overlap
        let chunks = try assembleChunks(
            units: units,
            chunkSize: chunkSize,
            overlap: overlap
        )

        print("✅ [Smart] Created \(chunks.count) chunks")

        return chunks
    }

    // MARK: - Build Units

    private func buildUnits(from text: String, chunkSize: Int) throws -> [TextUnit] {
        var units: [TextUnit] = []

        // Split into sentences
        let sentences = splitSentences(text)

        for sentence in sentences {
            let sentenceTokens = try tokenCounter.count(sentence)

            if sentenceTokens <= chunkSize {
                // Sentence fits, add as-is
                units.append(TextUnit(text: sentence, level: .sentence, tokens: sentenceTokens))
            } else {
                // Sentence too large, split into clauses
                let clauses = splitIntoClauses(sentence)

                if clauses.count == 1 {
                    // Can't split further, go to words
                    units.append(contentsOf: try splitIntoWords(sentence, chunkSize: chunkSize))
                } else {
                    for clause in clauses {
                        let clauseTokens = try tokenCounter.count(clause)

                        if clauseTokens <= chunkSize {
                            units.append(TextUnit(text: clause, level: .clause, tokens: clauseTokens))
                        } else {
                            units.append(contentsOf: try splitIntoWords(clause, chunkSize: chunkSize))
                        }
                    }
                }
            }
        }

        return units
    }

    // MARK: - Assemble Chunks

    private func assembleChunks(units: [TextUnit], chunkSize: Int, overlap: Int) throws -> [ChunkedText] {
        var chunks: [ChunkedText] = []
        var currentUnits: [TextUnit] = []
        var currentCharPos = 0

        func flush() throws {
            guard !currentUnits.isEmpty else { return }

            let text = currentUnits.map { $0.text }.joined(separator: " ")
            let normalized = normalizeWhitespace(text)

            guard !normalized.isEmpty else {
                currentUnits = []
                return
            }

            let tokens = try tokenCounter.count(normalized)

            chunks.append(ChunkedText(
                text: normalized,
                charStart: currentCharPos,
                charEnd: currentCharPos + normalized.count,
                estimatedTokens: tokens
            ))

            currentCharPos += normalized.count + 2 // Account for separator

            // Extract overlap units
            let overlapUnits = try extractOverlapUnits(
                from: currentUnits,
                overlapTokens: overlap,
                chunkSize: chunkSize
            )

            currentUnits = overlapUnits
        }

        for unit in units {
            if unit.tokens > chunkSize {
                // Unit larger than chunk size, flush and add separately
                try flush()

                chunks.append(ChunkedText(
                    text: unit.text,
                    charStart: currentCharPos,
                    charEnd: currentCharPos + unit.text.count,
                    estimatedTokens: unit.tokens
                ))

                currentCharPos += unit.text.count + 2
                currentUnits = []
                continue
            }

            let candidateUnits = currentUnits + [unit]
            let candidateText = candidateUnits.map { $0.text }.joined(separator: " ")
            let candidateTokens = try tokenCounter.count(candidateText)

            if candidateTokens > chunkSize && !currentUnits.isEmpty {
                // Would exceed limit, flush current
                try flush()
            }

            currentUnits.append(unit)
        }

        try flush()

        return chunks
    }

    // MARK: - Overlap Extraction

    private func extractOverlapUnits(
        from units: [TextUnit],
        overlapTokens: Int,
        chunkSize: Int
    ) throws -> [TextUnit] {
        guard overlapTokens > 0 else { return [] }

        var collected: [TextUnit] = []
        var remaining = overlapTokens

        for unit in units.reversed() {
            if remaining <= 0 { break }

            if unit.tokens <= remaining {
                collected.append(unit)
                remaining -= unit.tokens
            } else {
                // Take partial from this unit
                break
            }
        }

        return collected.reversed()
    }

    // MARK: - Splitting Helpers

    private func splitSentences(_ text: String) -> [String] {
        // Split on sentence boundaries
        let pattern = #"(?<=[.!?。！？])\s+"#
        let sentences = text.split(using: pattern)
        return sentences.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    private func splitIntoClauses(_ sentence: String) -> [String] {
        var segments = [sentence]

        // Apply clause separators in order
        let clauseSeparators: [(pattern: String, keepPrevious: Bool)] = [
            (#"\n\n"#, false),          // Double newline
            (#"\n"#, false),             // Single newline
            (#"…"#, true),               // Ellipsis
            (#"[—–]"#, true),            // Em/en dash
            (#"(?<=[,;:])\s+"#, true),   // After punctuation
            (#"\("#, false),             // Opening paren
            (#"\)"#, true),              // Closing paren
        ]

        for (pattern, _) in clauseSeparators {
            var nextSegments: [String] = []
            for segment in segments {
                let parts = segment.split(using: pattern)
                nextSegments.append(contentsOf: parts)
            }
            segments = nextSegments
        }

        let clauses = segments.map { normalizeWhitespace($0) }.filter { !$0.isEmpty }
        return clauses.isEmpty ? [sentence] : clauses
    }

    private func splitIntoWords(_ text: String, chunkSize: Int) throws -> [TextUnit] {
        let words = text.split(separator: " ").map(String.init)
        var units: [TextUnit] = []
        var current: [String] = []
        var currentTokens = 0

        for word in words {
            let wordTokens = try tokenCounter.count(word)

            if !current.isEmpty && currentTokens + wordTokens > chunkSize {
                let groupText = current.joined(separator: " ")
                let tokens = try tokenCounter.count(groupText)
                units.append(TextUnit(text: groupText, level: .word, tokens: tokens))

                current = [word]
                currentTokens = wordTokens
            } else {
                current.append(word)
                currentTokens += wordTokens
            }
        }

        if !current.isEmpty {
            let groupText = current.joined(separator: " ")
            let tokens = try tokenCounter.count(groupText)
            units.append(TextUnit(text: groupText, level: .word, tokens: tokens))
        }

        return units
    }
}

// MARK: - Helper Types

enum UnitLevel {
    case sentence
    case clause
    case word
}

struct TextUnit {
    let text: String
    let level: UnitLevel
    let tokens: Int
}
