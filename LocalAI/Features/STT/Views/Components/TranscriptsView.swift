//
//  TranscriptsView.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI


// MARK: - Transcripts View

struct TranscriptsView: View {
    let volatileText: String
    let finalText: String

    var body: some View {
        VStack(spacing: 20) {
            // Volatile transcript
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Volatile (intermediate)")
                        .secondaryCaption()

                    Spacer()

                    if !volatileText.isEmpty {
                        Image(systemName: "waveform")
                            .font(.caption)
                            .foregroundColor(.gray)
                    }
                }

                ScrollView {
                    Text(volatileText.isEmpty ? "(waiting...)" : volatileText)
                        .font(.body)
                        .foregroundColor(.gray)
                        .italic()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .background(Color(.systemGray6))
                        .cornerRadius(8)
                }
                .frame(maxHeight: 100)
            }
            .padding(.horizontal)

            // Finalized transcript
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Finalized")
                        .secondaryCaption()

                    Spacer()

                    if !finalText.isEmpty {
                        Text("\(finalText.split(separator: " ").count) words")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }

                ScrollView {
                    Text(finalText.isEmpty ? "(no final text yet)" : finalText)
                        .font(.body)
                        .foregroundColor(.primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .background(Color(.systemGray5))
                        .cornerRadius(8)
                        .textSelection(.enabled)
                }
                .frame(maxHeight: 200)
            }
            .padding(.horizontal)
        }
    }
}
