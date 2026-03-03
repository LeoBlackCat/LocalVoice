//
//  PhonemeKaraokeSection.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI


struct PhonemeKaraokeSection: View {
    let currentPhoneme: PhonemeInfo?
    let currentWord: WordInfo?
    let inputText: String

    var body: some View {
        VStack(spacing: 16) {
            // Current Phoneme Display (large)
            VStack(spacing: 8) {
                Text("Current Phoneme")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Text(currentPhoneme?.phoneme ?? "-")
                    .font(.system(size: 72, weight: .bold, design: .monospaced))
                    .foregroundColor(.blue)
                    .frame(height: 100)
            }
            .frame(maxWidth: .infinity)
            .padding()
            .background(Color(.systemGray6))
            .cornerRadius(10)

            // Karaoke (word highlighting)
            VStack(alignment: .leading, spacing: 8) {
                Text("Karaoke")
                    .font(.caption)
                    .foregroundColor(.secondary)

                FlowLayout(spacing: 8) {
                    ForEach(Array(words.enumerated()), id: \.offset) { index, word in
                        Text(word)
                            .font(.title3)
                            .fontWeight(isCurrentWord(index) ? .bold : .regular)
                            .foregroundColor(isCurrentWord(index) ? .white : .primary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                isCurrentWord(index) ? Color.blue : Color.clear
                            )
                            .cornerRadius(8)
                    }
                }
            }
            .padding()
            .background(Color(.systemGray6))
            .cornerRadius(10)
        }
        .padding(.horizontal)
    }

    private var words: [String] {
        inputText.split(separator: " ").map { String($0) }
    }

    private func isCurrentWord(_ wordIndex: Int) -> Bool {
        guard let currentWord = currentWord else { return false }
        return currentWord.wordIndex == wordIndex
    }
}
