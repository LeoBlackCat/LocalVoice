// PunctuationPreservation_EXACT.swift
// 100% faithful replication of Python phonemizer's punctuation preservation
//
// Based on: https://github.com/bootphon/phonemizer/blob/master/phonemizer/punctuation.py
// Copyright 2015-2021 Mathieu Bernard (original Python implementation)
// Swift port for iOS TTS compatibility

import Foundation

/// Position of a punctuation mark in text
enum MarkPosition: String {
    case begin = "B"        // Mark at beginning of line
    case end = "E"          // Mark at end of line
    case intermediate = "I" // Mark in the middle
    case alone = "A"        // Line is only punctuation
}

/// Index tracking for punctuation marks during preservation
struct MarkIndex {
    let index: Int          // Line number
    let mark: String        // The punctuation mark (with surrounding spaces)
    let position: MarkPosition
}

class PunctuationPreserver {

    // Default marks from Python phonemizer: ;:,.!?¡¿—…"«»""(){}[]
    // Using Unicode escapes for curly quotes to avoid Swift syntax errors
    private static let defaultMarks = ";:,.!?¡¿—…\"«»\u{201C}\u{201D}(){}[]"

    private let marks: String
    private let marksRegex: NSRegularExpression

    init(marks: String = defaultMarks) {
        self.marks = marks

        // Build regex: (\s*[{marks}]+\s*)+
        // Matches: zero or more spaces + one or more marks + zero or more spaces
        // Escape marks for use inside character class []
        // Need to escape: ] \ ^ - [
        var escapedMarks = ""
        for char in marks {
            let charStr = String(char)
            if charStr == "]" || charStr == "\\" || charStr == "^" || charStr == "-" || charStr == "[" {
                escapedMarks += "\\" + charStr
            } else {
                escapedMarks += charStr
            }
        }
        let pattern = "(\\s*[\(escapedMarks)]+\\s*)+"

        self.marksRegex = try! NSRegularExpression(pattern: pattern, options: [])
    }

    /// Remove punctuation from text (replace with spaces)
    func remove(text: String) -> String {
        let range = NSRange(text.startIndex..., in: text)
        let result = marksRegex.stringByReplacingMatches(
            in: text,
            options: [],
            range: range,
            withTemplate: " "
        )
        return result.trimmingCharacters(in: .whitespaces)
    }

    /// Preserve punctuation for later restoration
    /// Returns: (text chunks without punctuation, mark indices)
    func preserve(text: [String]) -> (textChunks: [String], marks: [MarkIndex]) {
        var preservedText: [String] = []
        var preservedMarks: [MarkIndex] = []

        for (num, line) in text.enumerated() {
            let (lineChunks, lineMarks) = preserveLine(line, lineNumber: num)
            preservedText.append(contentsOf: lineChunks)
            preservedMarks.append(contentsOf: lineMarks)
        }

        // Filter out empty chunks
        return (preservedText.filter { !$0.isEmpty }, preservedMarks)
    }

    /// Preserve punctuation in a single line
    private func preserveLine(_ line: String, lineNumber: Int) -> ([String], [MarkIndex]) {
        let nsLine = line as NSString
        let range = NSRange(location: 0, length: nsLine.length)

        // Find all punctuation matches
        let matches = marksRegex.matches(in: line, options: [], range: range)

        if matches.isEmpty {
            return ([line], [])
        }

        // Check if line is only punctuation
        if matches.count == 1 && matches[0].range.length == nsLine.length {
            return ([], [MarkIndex(index: lineNumber, mark: line, position: .alone)])
        }

        // Build mark indices
        var markIndices: [MarkIndex] = []
        for match in matches {
            let matchedString = nsLine.substring(with: match.range)

            // Determine position
            var position: MarkPosition = .intermediate
            if match == matches.first && match.range.location == 0 {
                position = .begin
            } else if match == matches.last && match.range.location + match.range.length == nsLine.length {
                position = .end
            }

            markIndices.append(MarkIndex(
                index: lineNumber,
                mark: matchedString,
                position: position
            ))
        }

        // Split line into chunks
        var preservedLine: [String] = []
        var remainingLine = line

        for markIdx in markIndices {
            let components = remainingLine.components(separatedBy: markIdx.mark)
            if let prefix = components.first {
                preservedLine.append(prefix)
            }
            // Join remaining parts back with the mark (in case mark appears multiple times)
            remainingLine = components.dropFirst().joined(separator: markIdx.mark)
        }

        // Append any trailing text
        preservedLine.append(remainingLine)

        return (preservedLine, markIndices)
    }

    /// Restore punctuation to phonemized text
    /// - Parameters:
    ///   - text: Phonemized text chunks
    ///   - marks: Mark indices from preserve()
    ///   - separator: Word separator (usually space " ")
    ///   - strip: Whether to strip trailing separators
    func restore(text: [String], marks: [MarkIndex], separator: String = " ", strip: Bool = false) -> [String] {
        var resultText = text
        var resultMarks = marks
        var punctuatedText: [String] = []
        var pos = 0

        while !resultText.isEmpty || !resultMarks.isEmpty {

            if resultMarks.isEmpty {
                // No more marks, just append remaining text
                for var line in resultText {
                    if !strip && !separator.isEmpty && !line.hasSuffix(separator) {
                        line = line + separator
                    }
                    punctuatedText.append(line)
                }
                resultText = []

            } else if resultText.isEmpty {
                // No more text, append remaining marks
                let markString = resultMarks.map { $0.mark }.joined()
                    .replacingOccurrences(of: " ", with: separator)
                punctuatedText.append(markString)
                resultMarks = []

            } else {
                let currentMark = resultMarks[0]

                if currentMark.index == pos {
                    // Place mark here
                    let mark = resultMarks.removeFirst()
                    var markString = mark.mark.replacingOccurrences(of: " ", with: separator)

                    // Remove word separator from current word if present
                    if !separator.isEmpty && resultText[0].hasSuffix(separator) {
                        resultText[0] = String(resultText[0].dropLast(separator.count))
                    }

                    switch mark.position {
                    case .begin:
                        // Prepend mark to first text chunk
                        resultText[0] = markString + resultText[0]

                    case .end:
                        // Append mark to current text chunk and add to result
                        let endSep = (strip || markString.hasSuffix(separator)) ? "" : separator
                        punctuatedText.append(resultText[0] + markString + endSep)
                        resultText.removeFirst()
                        pos += 1

                    case .alone:
                        // Add mark as standalone entry
                        let aloneSep = (strip || markString.hasSuffix(separator)) ? "" : separator
                        punctuatedText.append(markString + aloneSep)
                        pos += 1

                    case .intermediate:
                        // Insert mark between text chunks
                        if resultText.count == 1 {
                            // Corner case: final part not phonemized
                            resultText[0] = resultText[0] + markString
                        } else {
                            let firstWord = resultText.removeFirst()
                            resultText[0] = firstWord + markString + resultText[0]
                        }
                    }

                } else {
                    // Mark belongs to a later line, add current text
                    punctuatedText.append(resultText.removeFirst())
                    pos += 1
                }
            }
        }

        return punctuatedText
    }
}

// MARK: - Usage Example for iOS Integration

/*
func phonemize(text: String) -> String {
    let preserver = PunctuationPreserver()

    // 1. Preserve punctuation
    let (textWithoutPunct, marks) = preserver.preserve(text: [text])

    // 2. Phonemize each chunk without punctuation
    var phonemizedChunks: [String] = []
    for chunk in textWithoutPunct {
        let phonemes = espeakTextToPhonemes(chunk)  // Your espeak call
        phonemizedChunks.append(phonemes)
    }

    // 3. Restore punctuation
    let restored = preserver.restore(
        text: phonemizedChunks,
        marks: marks,
        separator: " ",  // Space between phoneme words
        strip: false
    )

    // 4. Join and normalize
    return restored.joined(separator: " ")
        .components(separatedBy: .whitespaces)
        .filter { !$0.isEmpty }
        .joined(separator: " ")
}
*/
