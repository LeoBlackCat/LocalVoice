//
//  MessageChunker.swift
//  PersonaBuilder Integration
//
//  Chunks messages by time gap and token limit
//  Adapted from: /Users/leo/dev/personal/extractor/persona_builder/Sources/PersonaBuilder/MessageChunker.swift
//

import Foundation

@available(iOS 18.0, *)
class MessageChunker {

    // Configuration
    let maxTokens: Int
    let maxTimeGapSeconds: TimeInterval

    init(maxTokens: Int = 240, maxTimeGapHours: Int = 24) {
        self.maxTokens = maxTokens
        self.maxTimeGapSeconds = TimeInterval(maxTimeGapHours * 3600)
    }

    /// Chunk messages by time gap and token limit
    func chunk(_ messages: [RawMessage]) -> [MessageChunk] {
        guard !messages.isEmpty else { return [] }

        var chunks: [MessageChunk] = []
        var currentMessages: [RawMessage] = []
        var currentTokens = 0

        for message in messages {
            let messageTokens = estimateTokens(message.content)

            // Check if we need to start a new chunk
            var shouldStartNewChunk = false

            if !currentMessages.isEmpty {
                // Check time gap
                let lastTimestamp = currentMessages.last!.timestamp
                let timeGap = message.timestamp.timeIntervalSince(lastTimestamp)

                if timeGap > maxTimeGapSeconds {
                    shouldStartNewChunk = true
                }

                // Check token limit
                if currentTokens + messageTokens > maxTokens {
                    shouldStartNewChunk = true
                }
            }

            if shouldStartNewChunk && !currentMessages.isEmpty {
                // Flush current chunk
                chunks.append(buildChunk(from: currentMessages, tokens: currentTokens))
                currentMessages = []
                currentTokens = 0
            }

            currentMessages.append(message)
            currentTokens += messageTokens
        }

        // Flush remaining
        if !currentMessages.isEmpty {
            chunks.append(buildChunk(from: currentMessages, tokens: currentTokens))
        }

        return chunks
    }

    private func buildChunk(from messages: [RawMessage], tokens: Int) -> MessageChunk {
        let text = messages.map { $0.content }.joined(separator: "\n")

        return MessageChunk(
            messages: messages,
            text: text,
            startTimestamp: messages.first!.timestamp,
            endTimestamp: messages.last!.timestamp,
            messageCount: messages.count,
            estimatedTokens: tokens
        )
    }

    /// Estimate tokens (rough: ~4 chars per token for English, ~2 for mixed)
    private func estimateTokens(_ text: String) -> Int {
        // Simple heuristic: count words + some overhead
        let words = text.split(separator: " ").count
        // Roughly 1.3 tokens per word on average
        return max(1, Int(Double(words) * 1.3))
    }
}
