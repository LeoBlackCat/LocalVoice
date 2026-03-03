//
//  ExplanationRow.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI
import NeoBrutalism


// MARK: - Explanation Row

struct ExplanationRow: View {
    let explanation: StoredExplanation
    let onPlay: () -> Void
    let onExport: () -> Void
    let onDelete: () -> Void

    @EnvironmentObject var styleManager: StyleManager
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Header with document name and date
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(explanation.documentName)
                        .font(styleManager.subheadlineBoldFont)
                        .fontWeight(styleManager.mediumWeight)
                        .lineLimit(1)

                    Text(explanation.createdDate, format: .dateTime.month().day().hour().minute())
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                // Action buttons
                HStack(spacing: 8) {
                    // Play button
                    Button(action: onPlay) {
                        HStack(spacing: 2) {
                            Image(systemName: "play.fill")
                            Text(styleManager.styledText("Play"))
                                .fontWeight(styleManager.boldWeight)
                        }
                        .font(styleManager.buttonCaptionFont)
                    }
                    .styledButton(neoType: .neutral, classicStyle: .bordered)

                    // More menu
                    Menu {
                        Button {
                            onExport()
                        } label: {
                            Label("Export Audio", systemImage: "square.and.arrow.up")
                        }

                        Button(role: .destructive) {
                            onDelete()
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    } label: {
                        Text(styleManager.styledText("More"))
                            .fontWeight(styleManager.boldWeight)
                            .font(styleManager.buttonCaptionFont)
                    }
                    .styledButton(neoType: .neutral, classicStyle: .bordered)
                }
            }

            // Audio duration
            HStack(spacing: 8) {
                Image(systemName: "waveform")
                    .foregroundColor(styleManager.isNeo ? .primary : .secondary)
                    .font(.caption)

                Text(String(format: "%.1f sec • %@", explanation.audioDuration, explanation.voiceId))
                    .font(styleManager.isNeo ? .caption.weight(.bold) : .caption)
                    .foregroundColor(.secondary)
            }

            // Expandable explanation text
            Button(action: { isExpanded.toggle() }) {
                HStack {
                    Text(explanation.explanationText)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(isExpanded ? nil : 2)
                        .multilineTextAlignment(.leading)

                    Spacer()

                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .foregroundColor(styleManager.isNeo ? .primary : .secondary)
                        .font(styleManager.isNeo ? .caption.bold() : .caption)
                }
            }
            .buttonStyle(PlainButtonStyle())
        }
    }
}
