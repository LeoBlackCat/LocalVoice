//
//  CompactExplainerIndicator.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI


// MARK: - Compact Progress Indicator (shown near tabs when minimized)

@available(iOS 26.0, *)
struct CompactExplainerIndicator: View {
    @ObservedObject var viewModel: PDFExplainerViewModel
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                // Progress ring (only show during processing)
                if viewModel.isProcessing {
                    ZStack {
                        Circle()
                            .stroke(Color.gray.opacity(0.3), lineWidth: 3)
                            .frame(width: 24, height: 24)

                        Circle()
                            .trim(from: 0, to: viewModel.progress)
                            .stroke(Color.blue, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .frame(width: 24, height: 24)
                            .rotationEffect(.degrees(-90))
                            .animation(.easeInOut, value: viewModel.progress)
                    }
                }

                // Status text
                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.isProcessing ? "Creating Audio Summary" : "Audio Summary Complete")
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundColor(.primary)

                    if viewModel.isProcessing {
                        Text(viewModel.currentStage)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    } else if let _ = viewModel.generatedAudioURL {
                        Text("Tap to view results")
                            .font(.caption2)
                            .foregroundColor(.green)
                    }
                }

                Spacer()

                if viewModel.isProcessing {
                    Text(String(format: "%.0f%%", viewModel.progress * 100))
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundColor(.blue)
                        .monospacedDigit()
                } else if let _ = viewModel.generatedAudioURL {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                        .font(.title3)
                }

                Image(systemName: "chevron.up.circle.fill")
                    .foregroundColor(.blue)
                    .font(.title3)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(uiColor: .secondarySystemBackground))
                    .shadow(color: .black.opacity(0.1), radius: 8, y: 2)
            )
        }
        .buttonStyle(PlainButtonStyle())
    }
}
