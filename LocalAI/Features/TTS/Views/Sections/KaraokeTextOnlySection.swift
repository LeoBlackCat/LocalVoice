//
//  KaraokeTextOnlySection.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI


struct KaraokeTextOnlySection: View {
    let currentWord: WordInfo?
    let inputText: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Now Speaking")
                .font(.headline)
                .foregroundColor(.blue)

            // Display text with current word highlighted
            if let currentWord = currentWord {
                Text(buildAttributedText())
                    .font(.title3)
                    .lineSpacing(8)
            } else {
                Text(inputText)
                    .font(.title3)
                    .foregroundColor(.secondary)
                    .lineSpacing(8)
            }
        }
        .padding()
        .background(Color.blue.opacity(0.05))
        .cornerRadius(12)
    }

    private func buildAttributedText() -> AttributedString {
        guard let currentWord = currentWord else {
            return AttributedString(inputText)
        }

        var attributedText = AttributedString(inputText)

        // Highlight current word
        let wordText = currentWord.word
        if let range = attributedText.range(of: wordText) {
            attributedText[range].foregroundColor = .blue
            attributedText[range].font = .title2.bold()
        }

        return attributedText
    }
}
