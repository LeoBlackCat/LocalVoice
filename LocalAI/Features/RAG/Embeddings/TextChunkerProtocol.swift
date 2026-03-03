//
//  TextChunker.swift
//  Text chunking strategies for RAG
//
//  Ported from Python chunker.py with three strategies:
//  - Smart: Hierarchical (sentences → clauses → words) with overlap
//  - Sentence: Sentence-based packing without overlap
//  - FixedWindow: Sliding window with fixed token count
//

import Foundation
import Tokenizers

// MARK: - Protocol

protocol TextChunker {
    var strategy: String { get }
    func chunk(_ text: String, chunkSize: Int, overlap: Int) async throws -> [ChunkedText]
}

// MARK: - Models

struct ChunkedText {
    let text: String
    let charStart: Int
    let charEnd: Int
    let estimatedTokens: Int
}

// MARK: - Token Counter

class TokenCounter {
    private var tokenizer: Tokenizers.Tokenizer?

    init() {}

    func loadTokenizer() async throws {
        guard tokenizer == nil else { return }

        print("📥 [Chunker] Loading tokenizer from bundle...")

        // Try folder reference first (blue folder in Xcode)
        if let tokenizerPath = Bundle.main.path(
            forResource: "all-minilm-l6-v2-tokenizer",
            ofType: nil
        ) {
            let tokenizerURL = URL(fileURLWithPath: tokenizerPath)
            self.tokenizer = try await AutoTokenizer.from(modelFolder: tokenizerURL)
            print("✅ [Chunker] Tokenizer loaded from folder reference")
            return
        }

        // Fallback: files copied to bundle root (individual files in Copy Bundle Resources)
        if let resourceURL = Bundle.main.resourceURL,
           FileManager.default.fileExists(atPath: resourceURL.appendingPathComponent("tokenizer.json").path) {
            self.tokenizer = try await AutoTokenizer.from(modelFolder: resourceURL)
            print("✅ [Chunker] Tokenizer loaded from bundle root")
            return
        }

        print("⚠️ [Chunker] Tokenizer not found, using fallback")
        // Will use char count / 4 fallback
    }

    func count(_ text: String) throws -> Int {
        guard let tokenizer = tokenizer else {
            // Fallback: char count / 4
            return max(1, text.count / 4)
        }

        let tokens = try tokenizer.encode(text: text)
        return tokens.count
    }
}

// MARK: - String Extensions

extension String {
    func split(using pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return [self]
        }

        let range = NSRange(startIndex..., in: self)
        let matches = regex.matches(in: self, range: range)

        guard !matches.isEmpty else {
            return [self]
        }

        var results: [String] = []
        var lastEnd = startIndex

        for match in matches {
            guard let matchRange = Range(match.range, in: self) else {
                continue
            }

            if lastEnd < matchRange.lowerBound {
                results.append(String(self[lastEnd..<matchRange.lowerBound]))
            }

            lastEnd = matchRange.upperBound
        }

        if lastEnd < endIndex {
            results.append(String(self[lastEnd...]))
        }

        return results.filter { !$0.isEmpty }
    }
}

// MARK: - Utilities

func normalizeWhitespace(_ text: String) -> String {
    text.replacingOccurrences(
        of: #"\s+"#,
        with: " ",
        options: .regularExpression
    ).trimmingCharacters(in: .whitespacesAndNewlines)
}
