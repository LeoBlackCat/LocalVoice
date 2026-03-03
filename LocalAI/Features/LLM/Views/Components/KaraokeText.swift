//
//  KaraokeText.swift
//  LocalVoice
//
//  Created by Leo on 1/10/26.
//

import SwiftUI

@available(iOS 26.0, *)
struct KaraokeText: View {
    let fullText: String
    let activeIndex: Int
    let activeColor: Color
    let inactiveColor: Color
    let font: Font
    var currentWordColor: Color? = nil  // Accent color for current word (defaults to activeColor)

    var body: some View {
        Text(buildAttributedString())
            .font(font)
            .foregroundColor(activeIndex >= 0 ? activeColor : inactiveColor)
    }

    private func buildAttributedString() -> AttributedString {
        // 1. Parse markdown (handles **bold**, *italic*, headers, etc.)
        var attributed = (try? AttributedString(markdown: fullText, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(fullText)

        // 2. Only highlight current word with background - don't touch foregroundColor at all
        // This preserves markdown formatting completely
        if activeIndex >= 0 {
            highlightCurrentWord(in: &attributed)
        }

        return attributed
    }

    private func highlightCurrentWord(in attributed: inout AttributedString) {
        let plainText = String(attributed.characters)
        var wordIndex = 0
        var searchStart = plainText.startIndex

        while searchStart < plainText.endIndex {
            // Skip whitespace
            while searchStart < plainText.endIndex && plainText[searchStart].isWhitespace {
                searchStart = plainText.index(after: searchStart)
            }
            guard searchStart < plainText.endIndex else { break }

            // Find word end
            var wordEnd = searchStart
            while wordEnd < plainText.endIndex && !plainText[wordEnd].isWhitespace {
                wordEnd = plainText.index(after: wordEnd)
            }

            // Only process if this is the current word
            if wordIndex == activeIndex {
                let wordRange = searchStart..<wordEnd

                if let attrStart = AttributedString.Index(wordRange.lowerBound, within: attributed),
                   let attrEnd = AttributedString.Index(wordRange.upperBound, within: attributed) {
                    let attrRange = attrStart..<attrEnd

                    // Use background color to highlight current word
                    // This doesn't interfere with markdown formatting at all
                    attributed[attrRange].backgroundColor = (currentWordColor ?? .orange).opacity(0.4)
                }
                break  // Found current word, no need to continue
            }

            searchStart = wordEnd
            wordIndex += 1
        }
    }
}
