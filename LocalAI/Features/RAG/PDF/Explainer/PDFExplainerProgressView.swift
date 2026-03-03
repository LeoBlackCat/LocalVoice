// PDFExplainerProgressView.swift
// Progress overlay for PDF explanation generation

import SwiftUI

@available(iOS 26.0, *)
struct PDFExplainerProgressView: View {
    @ObservedObject var viewModel: PDFExplainerViewModel
    let onMinimize: () -> Void
    let onCancel: () -> Void
    let onExport: (URL) -> Void

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            VStack(spacing: 16) {
                // Header
                HStack {
                    Image(systemName: "speaker.wave.3.fill")
                        .foregroundColor(.blue)
                        .font(.title3)

                    Text("Creating Audio Summary")
                        .font(.headline)
                        .fontWeight(.semibold)

                    Spacer()

                    if viewModel.isProcessing {
                        Button(action: onMinimize) {
                            Image(systemName: "chevron.down.circle.fill")
                                .foregroundColor(.secondary)
                                .font(.title3)
                        }
                    } else if let audioURL = viewModel.generatedAudioURL {
                        HStack(spacing: 8) {
                            Button(action: { onExport(audioURL) }) {
                                HStack(spacing: 6) {
                                    Image(systemName: "square.and.arrow.up")
                                    Text("Export")
                                }
                                .font(.caption)
                                .fontWeight(.semibold)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Color.blue)
                                .foregroundColor(.white)
                                .cornerRadius(8)
                            }

                            Button(action: onCancel) {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.secondary)
                                    .font(.title3)
                            }
                        }
                    } else if viewModel.error != nil {
                        // Dismiss button for errors
                        Button(action: onCancel) {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.secondary)
                                .font(.title3)
                        }
                    }
                }

                // Progress bar
                if viewModel.isProcessing {
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            // Background
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color.gray.opacity(0.2))

                            // Progress
                            RoundedRectangle(cornerRadius: 8)
                                .fill(
                                    LinearGradient(
                                        colors: [.blue, .cyan],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: geometry.size.width * viewModel.progress)
                                .animation(.easeInOut(duration: 0.3), value: viewModel.progress)
                        }
                    }
                    .frame(height: 8)
                }

                // Status text
                HStack {
                    if viewModel.isProcessing {
                        ProgressView()
                            .scaleEffect(0.8)
                    } else if viewModel.error != nil {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.red)
                    } else if viewModel.generatedAudioURL != nil {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                    }

                    Text(viewModel.currentStage)
                        .font(.subheadline)
                        .foregroundColor(viewModel.error != nil ? .red : .primary)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)

                    Spacer()

                    if viewModel.isProcessing {
                        Text(String(format: "%.0f%%", viewModel.progress * 100))
                            .font(.caption)
                            .fontWeight(.medium)
                            .foregroundColor(.blue)
                            .monospacedDigit()
                    }
                }

                // Warning
                if viewModel.isProcessing {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.circle.fill")
                            .foregroundColor(.orange)
                            .font(.caption)

                        Text("Please keep the app open while processing")
                            .font(.caption2)
                            .foregroundColor(.secondary)

                        Spacer()
                    }
                }

                // Audio duration (when complete)
                if let _ = viewModel.generatedAudioURL, viewModel.audioDuration > 0 {
                    HStack {
                        Image(systemName: "waveform")
                            .foregroundColor(.green)
                            .font(.caption)

                        Text(String(format: "%.1f seconds of audio generated", viewModel.audioDuration))
                            .font(.caption)
                            .foregroundColor(.secondary)

                        Spacer()
                    }
                }
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(uiColor: .systemBackground))
                    .shadow(color: .black.opacity(0.2), radius: 20, y: -5)
            )
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .transition(.move(edge: .bottom))
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: viewModel.isProcessing)
    }
}


