//
//  BookParser.swift
//  PersonaBuilder Integration
//
//  Parser for book files (Markdown and plain text) with advanced chunking
//  Ported from: /Users/leo/dev/personal/extractor/persona_builder/Sources/PersonaBuilder/BookParser.swift
//

import Foundation

// MARK: - Internal Types

private enum TextBlock {
    case heading(level: Int, text: String)
    case paragraph(String)
    case code(String)
    case horizontalRule

    var text: String {
        switch self {
        case .heading(_, let text): return text
        case .paragraph(let text): return text
        case .code(let text): return text
        case .horizontalRule: return "---"
        }
    }
}

private struct ParsedSection {
    let headingPath: [(level: Int, text: String)]
    var blocks: [TextBlock]
}

// MARK: - Book Parser

@available(iOS 18.0, *)
class BookParser {

    // Configuration - token-aware chunking with overlap
    let targetTokens: Int
    let allowedDelta: Int
    let overlapTokens: Int
    let headLevels: Set<Int>  // Split sections on these heading levels

    init(targetTokens: Int = 240, allowedDelta: Int = 50, overlapTokens: Int = 60) {
        self.targetTokens = targetTokens
        self.allowedDelta = allowedDelta
        self.overlapTokens = overlapTokens
        self.headLevels = [1, 2]  // Split on H1/H2 only
    }

    // MARK: - Public API

    /// Parse a book file (Markdown or plain text) and return a ParseResult
    func parse(at path: URL) throws -> ParseResult {
        let chunks = try parseFile(at: path)
        let title = path.deletingPathExtension().lastPathComponent
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
        return ParseResult(chunks: chunks, title: title, sourceType: .book)
    }

    /// Parse a single file into chunks
    func parseFile(at url: URL) throws -> [BookChunk] {
        let content = try String(contentsOf: url, encoding: .utf8)
        let filename = url.lastPathComponent
        let ext = url.pathExtension.lowercased()

        if ext == "md" || ext == "markdown" {
            // Check if it's a quotes file
            if filename.lowercased().contains("quote") {
                return parseQuotes(content, sourceFile: filename)
            }
            return parseMarkdown(content, sourceFile: filename)
        } else {
            return parsePlainText(content, sourceFile: filename)
        }
    }

    /// Parse multiple files (for iOS multi-select)
    func parseFiles(urls: [URL]) throws -> [BookChunk] {
        var allChunks: [BookChunk] = []

        for url in urls {
            let ext = url.pathExtension.lowercased()
            if ext == "md" || ext == "markdown" || ext == "txt" {
                let chunks = try parseFile(at: url)
                allChunks.append(contentsOf: chunks)
            }
        }

        // Re-index all chunks sequentially
        return reindexChunks(allChunks)
    }

    /// Parse all files from a directory
    func parseDirectory(at url: URL) throws -> [BookChunk] {
        let fm = FileManager.default
        let contents = try fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)

        var allChunks: [BookChunk] = []

        for fileURL in contents {
            let ext = fileURL.pathExtension.lowercased()
            if ext == "md" || ext == "markdown" || ext == "txt" {
                let chunks = try parseFile(at: fileURL)
                allChunks.append(contentsOf: chunks)
            }
        }

        // Re-index all chunks sequentially
        return reindexChunks(allChunks)
    }

    /// Re-index chunks with sequential indices
    private func reindexChunks(_ chunks: [BookChunk]) -> [BookChunk] {
        return chunks.enumerated().map { index, chunk in
            BookChunk(
                text: chunk.text,
                sectionHierarchy: chunk.sectionHierarchy,
                chunkIndex: index,
                estimatedTokens: chunk.estimatedTokens,
                sourceFile: chunk.sourceFile,
                chunkType: chunk.chunkType
            )
        }
    }

    // MARK: - Markdown Parsing

    func parseMarkdown(_ content: String, sourceFile: String) -> [BookChunk] {
        let blocks = splitMarkdownBlocks(content)
        let sections = sectionizeByHeadings(blocks)

        var chunks: [BookChunk] = []
        var globalIndex = 0

        for section in sections {
            let headingPath = section.headingPath.map { $0.text }
            let atoms = iterAtoms(section.blocks)
            let packed = packWithOverlap(atoms)

            for text in packed {
                let tokens = estimateTokens(text)
                chunks.append(BookChunk(
                    text: text,
                    sectionHierarchy: headingPath,
                    chunkIndex: globalIndex,
                    estimatedTokens: tokens,
                    sourceFile: sourceFile,
                    chunkType: .bookChunk
                ))
                globalIndex += 1
            }
        }

        return chunks
    }

    // MARK: - Quote Parsing

    /// Parse quotes in format: > quote text\n\n—citation
    func parseQuotes(_ content: String, sourceFile: String) -> [BookChunk] {
        // Pattern: > quote text\n\n—citation (em-dash)
        let pattern = #"^>\s*(.+?)$\n+^[—–-](.+?)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines]) else {
            return []
        }

        let range = NSRange(content.startIndex..., in: content)
        let matches = regex.matches(in: content, options: [], range: range)

        var chunks: [BookChunk] = []

        for (index, match) in matches.enumerated() {
            guard let quoteRange = Range(match.range(at: 1), in: content),
                  let citationRange = Range(match.range(at: 2), in: content) else {
                continue
            }

            let quoteText = String(content[quoteRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            let citation = String(content[citationRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            let fullText = "> \(quoteText)\n\n—\(citation)"

            chunks.append(BookChunk(
                text: fullText,
                sectionHierarchy: [citation],
                chunkIndex: index,
                estimatedTokens: estimateTokens(fullText),
                sourceFile: sourceFile,
                chunkType: .quote
            ))
        }

        return chunks
    }

    // MARK: - Plain Text Parsing

    func parsePlainText(_ content: String, sourceFile: String) -> [BookChunk] {
        // Split by double newlines (paragraphs)
        let paragraphs = content.components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let atoms = paragraphs.flatMap { para -> [String] in
            let tokens = estimateTokens(para)
            if tokens > targetTokens + allowedDelta {
                return splitIntoSentences(para)
            }
            return [para]
        }

        let packed = packWithOverlap(atoms)

        return packed.enumerated().map { index, text in
            BookChunk(
                text: text,
                sectionHierarchy: [],
                chunkIndex: index,
                estimatedTokens: estimateTokens(text),
                sourceFile: sourceFile,
                chunkType: .bookChunk
            )
        }
    }

    // MARK: - Markdown Block Parser

    private func splitMarkdownBlocks(_ markdown: String) -> [TextBlock] {
        var blocks: [TextBlock] = []
        var buffer: [String] = []
        var inCodeBlock = false
        var codeFence: String?

        let headingPattern = #"^(#{1,6})\s+(.*)$"#
        let headingRegex = try! NSRegularExpression(pattern: headingPattern)

        let fencePattern = #"^(\s*)(`{3,}|~{3,})(\w+)?\s*$"#
        let fenceRegex = try! NSRegularExpression(pattern: fencePattern)

        let hrPattern = #"^\s*([-*_]\s*){3,}$"#
        let hrRegex = try! NSRegularExpression(pattern: hrPattern)

        for line in markdown.components(separatedBy: .newlines) {
            let lineRange = NSRange(line.startIndex..., in: line)

            // Check for code fence start/end
            if let fenceMatch = fenceRegex.firstMatch(in: line, options: [], range: lineRange) {
                if !inCodeBlock {
                    // Flush buffer
                    if !buffer.isEmpty {
                        let text = buffer.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                        if !text.isEmpty {
                            blocks.append(.paragraph(text))
                        }
                        buffer = []
                    }

                    inCodeBlock = true
                    if let fenceRange = Range(fenceMatch.range(at: 2), in: line) {
                        codeFence = String(line[fenceRange])
                    }
                    buffer.append(line)
                    continue
                } else if let fence = codeFence, line.trimmingCharacters(in: .whitespaces).hasPrefix(fence) {
                    buffer.append(line)
                    let codeText = buffer.joined(separator: "\n")
                    blocks.append(.code(codeText))
                    buffer = []
                    inCodeBlock = false
                    codeFence = nil
                    continue
                }
            }

            if inCodeBlock {
                buffer.append(line)
                continue
            }

            // Check for heading
            if let headingMatch = headingRegex.firstMatch(in: line, options: [], range: lineRange) {
                // Flush buffer
                if !buffer.isEmpty {
                    let text = buffer.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                    if !text.isEmpty {
                        blocks.append(.paragraph(text))
                    }
                    buffer = []
                }

                if let hashRange = Range(headingMatch.range(at: 1), in: line),
                   let textRange = Range(headingMatch.range(at: 2), in: line) {
                    let level = line[hashRange].count
                    let text = String(line[textRange]).trimmingCharacters(in: .whitespaces)
                    blocks.append(.heading(level: level, text: text))
                }
                continue
            }

            // Check for horizontal rule
            if hrRegex.firstMatch(in: line, options: [], range: lineRange) != nil {
                // Flush buffer
                if !buffer.isEmpty {
                    let text = buffer.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                    if !text.isEmpty {
                        blocks.append(.paragraph(text))
                    }
                    buffer = []
                }
                blocks.append(.horizontalRule)
                continue
            }

            // Default: add to paragraph buffer
            buffer.append(line)
        }

        // Flush remaining buffer
        if !buffer.isEmpty {
            let text = buffer.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty {
                if inCodeBlock {
                    blocks.append(.code(text))
                } else {
                    blocks.append(.paragraph(text))
                }
            }
        }

        return blocks
    }

    // MARK: - Sectionize by H1/H2

    private func sectionizeByHeadings(_ blocks: [TextBlock]) -> [ParsedSection] {
        var sections: [ParsedSection] = []
        var current = ParsedSection(headingPath: [], blocks: [])

        for block in blocks {
            switch block {
            case .heading(let level, let text):
                if headLevels.contains(level) {
                    // Start new section
                    if !current.blocks.isEmpty || !current.headingPath.isEmpty {
                        sections.append(current)
                    }
                    current = ParsedSection(headingPath: [(level, text)], blocks: [])
                } else {
                    // Keep lower headings as content (convert to paragraph)
                    let prefix = String(repeating: "#", count: level)
                    current.blocks.append(.paragraph("\(prefix) \(text)"))
                }
            default:
                current.blocks.append(block)
            }
        }

        // Flush remaining
        if !current.blocks.isEmpty || !current.headingPath.isEmpty {
            sections.append(current)
        }

        return sections
    }

    // MARK: - Atom Iterator

    private func iterAtoms(_ blocks: [TextBlock]) -> [String] {
        var atoms: [String] = []

        for block in blocks {
            switch block {
            case .code(let text):
                // Keep code blocks intact
                atoms.append(text)

            case .paragraph(let text):
                // Split by double newlines first
                let parts = text.components(separatedBy: "\n\n")
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }

                for para in parts {
                    // Check if it's a list (don't split lists)
                    let isList = para.hasPrefix("-") || para.hasPrefix("*") || para.hasPrefix("+") ||
                                 para.contains("\n-") || para.contains("\n*") || para.contains("\n+")

                    if isList {
                        atoms.append(para)
                    } else if estimateTokens(para) > targetTokens + allowedDelta {
                        // Split long paragraphs into sentences
                        atoms.append(contentsOf: splitIntoSentences(para))
                    } else {
                        atoms.append(para)
                    }
                }

            case .heading(_, let text):
                atoms.append(text)

            case .horizontalRule:
                // Skip HRs in atoms
                break
            }
        }

        return atoms
    }

    // MARK: - Sentence Splitter

    private func splitIntoSentences(_ paragraph: String) -> [String] {
        // Pattern: split after . ! ? followed by space and capital letter
        let pattern = #"(?<=[.!?])\s+(?=[A-Z])"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return [paragraph]
        }

        let parts = paragraph.components(separatedBy: regex)

        // Merge tiny sentences (< 12 tokens)
        var merged: [String] = []
        var buffer: [String] = []

        for sentence in parts {
            let trimmed = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { continue }

            if estimateTokens(trimmed) < 12 {
                buffer.append(trimmed)
            } else {
                if !buffer.isEmpty {
                    merged.append(buffer.joined(separator: " "))
                    buffer = []
                }
                merged.append(trimmed)
            }
        }

        if !buffer.isEmpty {
            merged.append(buffer.joined(separator: " "))
        }

        return merged.filter { !$0.isEmpty }
    }

    // MARK: - Pack with Overlap

    private func packWithOverlap(_ atoms: [String]) -> [String] {
        guard !atoms.isEmpty else { return [] }

        var chunks: [String] = []
        var buffer: [String] = []
        var bufferTokens = 0

        let lo = targetTokens - allowedDelta  // 190
        let hi = targetTokens + allowedDelta  // 290

        for atom in atoms {
            let atomTokens = estimateTokens(atom)

            // Very large single atom (huge table/code) - split by lines
            if atomTokens > Int(Double(hi) * 1.5) {
                // Flush current buffer first
                if !buffer.isEmpty {
                    chunks.append(buffer.joined(separator: "\n\n"))
                }

                // Split large atom by lines
                let lines = atom.components(separatedBy: .newlines)
                var lineBuf: [String] = []
                var lineBufTokens = 0

                for line in lines {
                    let lineTokens = estimateTokens(line)

                    if lineBufTokens + lineTokens > hi && !lineBuf.isEmpty {
                        chunks.append(lineBuf.joined(separator: "\n"))

                        // Create overlap from end of chunk
                        var overlap: [String] = []
                        var overlapToks = 0
                        for ln in lineBuf.reversed() {
                            let lnTokens = estimateTokens(ln)
                            if overlapToks + lnTokens >= overlapTokens { break }
                            overlap.insert(ln, at: 0)
                            overlapToks += lnTokens
                        }
                        lineBuf = overlap
                        lineBufTokens = overlapToks
                    }

                    lineBuf.append(line)
                    lineBufTokens += lineTokens
                }

                if !lineBuf.isEmpty {
                    chunks.append(lineBuf.joined(separator: "\n"))
                }

                buffer = []
                bufferTokens = 0
                continue
            }

            // Normal packing
            if bufferTokens + atomTokens <= hi {
                buffer.append(atom)
                bufferTokens += atomTokens

                // Flush if we hit target range
                if bufferTokens >= lo {
                    chunks.append(buffer.joined(separator: "\n\n"))

                    // Create overlap from last chunk
                    if !chunks.isEmpty {
                        let (overlapText, overlapToks) = extractOverlap(from: chunks.last!, targetTokens: overlapTokens)
                        if !overlapText.isEmpty {
                            buffer = [overlapText]
                            bufferTokens = overlapToks
                        } else {
                            buffer = []
                            bufferTokens = 0
                        }
                    } else {
                        buffer = []
                        bufferTokens = 0
                    }
                }
            } else {
                // Flush current buffer
                if !buffer.isEmpty {
                    chunks.append(buffer.joined(separator: "\n\n"))

                    // Create overlap
                    let (overlapText, overlapToks) = extractOverlap(from: chunks.last!, targetTokens: overlapTokens)
                    buffer = overlapText.isEmpty ? [] : [overlapText]
                    bufferTokens = overlapToks
                } else {
                    buffer = []
                    bufferTokens = 0
                }

                // Add current atom
                if bufferTokens + atomTokens > hi && buffer.isEmpty {
                    // Atom alone is a chunk
                    chunks.append(atom)
                } else {
                    buffer.append(atom)
                    bufferTokens += atomTokens
                }
            }
        }

        // Flush remaining
        if !buffer.isEmpty {
            chunks.append(buffer.joined(separator: "\n\n"))
        }

        return chunks.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    private func extractOverlap(from text: String, targetTokens: Int) -> (String, Int) {
        let parts = text.components(separatedBy: "\n\n")
        var overlap: [String] = []
        var tokens = 0

        for part in parts.reversed() {
            let partTokens = estimateTokens(part)
            overlap.insert(part, at: 0)
            tokens = estimateTokens(overlap.joined(separator: "\n\n"))

            if tokens >= targetTokens && !part.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                break
            }
        }

        let result = overlap.joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return (result, estimateTokens(result))
    }

    // MARK: - Token Estimation

    /// Estimate tokens using regex (matches Trump Python implementation)
    func estimateTokens(_ text: String) -> Int {
        // Count words + punctuation as separate tokens
        let pattern = #"\w+|[^\w\s]"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            // Fallback: word count * 1.3
            let words = text.split(separator: " ").count
            return max(1, Int(Double(words) * 1.3))
        }

        let range = NSRange(text.startIndex..., in: text)
        let matches = regex.numberOfMatches(in: text, options: [], range: range)
        return max(1, matches)
    }

    // MARK: - Result Types

    struct ParseResult {
        let chunks: [BookChunk]
        let title: String
        let sourceType: SourceType
    }
}

// MARK: - String Extension for Regex Split

private extension String {
    func components(separatedBy regex: NSRegularExpression) -> [String] {
        let range = NSRange(self.startIndex..., in: self)
        var results: [String] = []
        var lastEnd = self.startIndex

        regex.enumerateMatches(in: self, options: [], range: range) { match, _, _ in
            guard let match = match, let matchRange = Range(match.range, in: self) else { return }

            let substring = String(self[lastEnd..<matchRange.lowerBound])
            results.append(substring)
            lastEnd = matchRange.upperBound
        }

        // Add remaining text
        results.append(String(self[lastEnd...]))

        return results
    }
}
