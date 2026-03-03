//
//  TextInputSection.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI


// MARK: - Text Input Section

struct TextInputSection: View {
    @ObservedObject var viewModel: TTSViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Input Text")
                .font(.headline)

            TextEditor(text: $viewModel.inputText)
                .frame(minHeight: 100)
                .padding(8)
                .background(Color(.systemGray6))
                .cornerRadius(8)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                )
                .onChange(of: viewModel.inputText) { newValue in
                    print("📱 [TextInputSection] Text changed to: \"\(newValue)\"")
                    viewModel.updatePhonemes()
                }

            // Always show phonemes section to debug
            VStack(alignment: .leading, spacing: 4) {
                Text("Phonemes:")
                    .font(.caption)
                    .foregroundColor(.secondary)

                if viewModel.currentPhonemes.isEmpty {
                    Text("(waiting for phonemizer...)")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .italic()
                } else {
                    Text(viewModel.currentPhonemes)
                        .font(.caption2)
                        .foregroundColor(.primary)
                        .textSelection(.enabled)
                }
            }
        }
        .padding()
        .background(Color(.systemBackground))
        .cornerRadius(10)
        .onAppear {
            print("📱 [TextInputSection] onAppear called")
            print("📱 [TextInputSection] Initial inputText: \"\(viewModel.inputText)\"")
            viewModel.updatePhonemes()
        }
    }
}
