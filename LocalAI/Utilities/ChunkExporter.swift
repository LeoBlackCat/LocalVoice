//
//  ChunkExporter.swift
//  Export chunks for validation
//
//  Exports chunks in two formats:
//  - JSONL: Machine-readable for analysis
//  - TXT: Human-readable for review
//

import Foundation

struct DocumentChunkMetadata {
    let chunkId: Int
    let strategy: String
    let text: String
    let charStart: Int
    let charEnd: Int
    let estimatedTokens: Int
    let pageStart: Int?
    let pageEnd: Int?
    let documentName: String
}

class ChunkExporter {

    /// Export chunks to JSONL format
    func exportToJSONL(chunks: [DocumentChunkMetadata], filename: String) throws -> URL {
        var jsonLines: [String] = []

        for chunk in chunks {
            let json: [String: Any] = [
                "chunk_id": chunk.chunkId,
                "strategy": chunk.strategy,
                "text": chunk.text,
                "char_start": chunk.charStart,
                "char_end": chunk.charEnd,
                "estimated_tokens": chunk.estimatedTokens,
                "page_start": chunk.pageStart as Any,
                "page_end": chunk.pageEnd as Any,
                "document": chunk.documentName
            ]

            let jsonData = try JSONSerialization.data(withJSONObject: json, options: [])
            if let jsonString = String(data: jsonData, encoding: .utf8) {
                jsonLines.append(jsonString)
            }
        }

        let content = jsonLines.joined(separator: "\n")

        return try saveToTemporaryFile(
            content: content,
            filename: "\(filename).jsonl"
        )
    }

    /// Export chunks to human-readable TXT format
    func exportToTXT(chunks: [DocumentChunkMetadata], filename: String, documentMetadata: PDFMetadata?) throws -> URL {
        var lines: [String] = []

        // Header
        lines.append("=" * 80)
        lines.append("CHUNK VALIDATION REPORT")
        lines.append("=" * 80)
        lines.append("")

        if let metadata = documentMetadata {
            lines.append("Document: \(metadata.filename)")
            lines.append("Pages: \(metadata.pageCount)")
            if let title = metadata.title {
                lines.append("Title: \(title)")
            }
            if let author = metadata.author {
                lines.append("Author: \(author)")
            }
            lines.append("File Size: \(formatBytes(metadata.fileSize))")
            lines.append("")
        }

        lines.append("Total Chunks: \(chunks.count)")
        lines.append("Strategy: \(chunks.first?.strategy ?? "unknown")")
        lines.append("")

        // Statistics
        let tokenCounts = chunks.map { $0.estimatedTokens }
        if !tokenCounts.isEmpty {
            let totalTokens = tokenCounts.reduce(0, +)
            let avgTokens = totalTokens / tokenCounts.count
            let minTokens = tokenCounts.min() ?? 0
            let maxTokens = tokenCounts.max() ?? 0

            lines.append("Chunk Statistics:")
            lines.append("  Total tokens: \(totalTokens)")
            lines.append("  Avg tokens: \(avgTokens)")
            lines.append("  Min tokens: \(minTokens)")
            lines.append("  Max tokens: \(maxTokens)")
            lines.append("")
        }

        lines.append("=" * 80)
        lines.append("")

        // Chunks
        for chunk in chunks {
            lines.append("-" * 80)
            lines.append("Chunk #\(chunk.chunkId)")
            lines.append("-" * 80)

            if let pageStart = chunk.pageStart, let pageEnd = chunk.pageEnd {
                if pageStart == pageEnd {
                    lines.append("Page: \(pageStart)")
                } else {
                    lines.append("Pages: \(pageStart)-\(pageEnd)")
                }
            }

            lines.append("Position: \(chunk.charStart)-\(chunk.charEnd)")
            lines.append("Tokens: ~\(chunk.estimatedTokens)")
            lines.append("")
            lines.append("Text:")
            lines.append(wrapText(chunk.text, width: 78))
            lines.append("")
        }

        lines.append("=" * 80)
        lines.append("END OF REPORT")
        lines.append("=" * 80)

        let content = lines.joined(separator: "\n")

        return try saveToTemporaryFile(
            content: content,
            filename: "\(filename).txt"
        )
    }

    /// Export chunks only (one chunk per separator for visual inspection)
    func exportChunksOnly(chunks: [DocumentChunkMetadata], filename: String) throws -> URL {
        var lines: [String] = []

        lines.append("=" * 80)
        lines.append("CHUNKS ONLY - \(chunks.first?.strategy.uppercased() ?? "UNKNOWN") STRATEGY")
        lines.append("Total Chunks: \(chunks.count)")
        lines.append("=" * 80)
        lines.append("")

        for chunk in chunks {
            lines.append("-" * 80)
            lines.append("CHUNK #\(chunk.chunkId)")
            if let pageStart = chunk.pageStart, let pageEnd = chunk.pageEnd {
                if pageStart == pageEnd {
                    lines.append("Page: \(pageStart)")
                } else {
                    lines.append("Pages: \(pageStart)-\(pageEnd)")
                }
            }
            lines.append("Tokens: ~\(chunk.estimatedTokens)")
            lines.append("-" * 80)
            lines.append(chunk.text)
            lines.append("")
            lines.append("")
        }

        let content = lines.joined(separator: "\n")

        return try saveToTemporaryFile(
            content: content,
            filename: "\(filename).txt"
        )
    }

    /// Export comparison of all three strategies
    func exportComparison(
        smartChunks: [DocumentChunkMetadata],
        sentenceChunks: [DocumentChunkMetadata],
        fixedChunks: [DocumentChunkMetadata],
        filename: String
    ) throws -> URL {
        var lines: [String] = []

        lines.append("=" * 80)
        lines.append("CHUNKING STRATEGY COMPARISON")
        lines.append("=" * 80)
        lines.append("")

        let strategies: [(name: String, chunks: [DocumentChunkMetadata])] = [
            ("Smart (Hierarchical)", smartChunks),
            ("Sentence", sentenceChunks),
            ("Fixed-Window", fixedChunks)
        ]

        for (name, chunks) in strategies {
            lines.append("-" * 40)
            lines.append(name)
            lines.append("-" * 40)
            lines.append("Total chunks: \(chunks.count)")

            let tokenCounts = chunks.map { $0.estimatedTokens }
            if !tokenCounts.isEmpty {
                let total = tokenCounts.reduce(0, +)
                let avg = total / tokenCounts.count
                let min = tokenCounts.min() ?? 0
                let max = tokenCounts.max() ?? 0

                lines.append("Avg tokens: \(avg)")
                lines.append("Min tokens: \(min)")
                lines.append("Max tokens: \(max)")

                // Token distribution
                let under100 = tokenCounts.filter { $0 < 100 }.count
                let range100_200 = tokenCounts.filter { $0 >= 100 && $0 < 200 }.count
                let range200_300 = tokenCounts.filter { $0 >= 200 && $0 < 300 }.count
                let over300 = tokenCounts.filter { $0 >= 300 }.count

                lines.append("")
                lines.append("Token Distribution:")
                lines.append("  <100: \(under100)")
                lines.append("  100-200: \(range100_200)")
                lines.append("  200-300: \(range200_300)")
                lines.append("  300+: \(over300)")
            }

            lines.append("")
        }

        lines.append("=" * 80)

        let content = lines.joined(separator: "\n")

        return try saveToTemporaryFile(
            content: content,
            filename: "\(filename)_comparison.txt"
        )
    }

    // MARK: - Private Helpers

    private func saveToTemporaryFile(content: String, filename: String) throws -> URL {
        let tempDir = FileManager.default.temporaryDirectory
        let fileURL = tempDir.appendingPathComponent(filename)

        try content.write(to: fileURL, atomically: true, encoding: .utf8)

        return fileURL
    }

    private func formatBytes(_ bytes: Int64) -> String {
        let kb = Double(bytes) / 1024.0
        let mb = kb / 1024.0

        if mb >= 1 {
            return String(format: "%.2f MB", mb)
        } else {
            return String(format: "%.2f KB", kb)
        }
    }

    private func wrapText(_ text: String, width: Int) -> String {
        var result: [String] = []
        var current = ""

        for word in text.split(separator: " ") {
            if current.count + word.count + 1 > width {
                if !current.isEmpty {
                    result.append(current)
                }
                current = String(word)
            } else {
                if current.isEmpty {
                    current = String(word)
                } else {
                    current += " " + word
                }
            }
        }

        if !current.isEmpty {
            result.append(current)
        }

        return result.joined(separator: "\n")
    }
}

// MARK: - String Operator

infix operator *: MultiplicationPrecedence

extension String {
    static func * (left: String, right: Int) -> String {
        String(repeating: left, count: right)
    }
}
