// ContentView.swift
// iOS UI for Custom speech generation with full pipeline

import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel = TTSViewModel()
    @StateObject private var settings = TTSSettings.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // Status indicator
                    StatusSection(status: viewModel.status)

                    // Text input (large, prominent)
                    TextInputSectionSimplified(viewModel: viewModel)

                    // Voice picker
                    VoicePickerSection(
                        voiceManager: viewModel.voiceManager,
                        viewModel: viewModel,
                        settings: settings
                    )

                    // Generate & Play button (big, centered)
                    GenerateButtonSection(
                        isGenerating: viewModel.isGenerating,
                        isPlaying: viewModel.isPlaying,
                        isStreaming: viewModel.isStreaming,
                        useStreaming: viewModel.useStreamingMode,
                        generateAction: {
                            if viewModel.useStreamingMode {
                                viewModel.generateStreaming()
                            } else {
                                viewModel.generateAndPlay()
                            }
                        },
                        stopAction: { viewModel.stopPlayback() }
                    )

                    // Metrics (compact)
                    MetricsSectionCompact(
                        generationTime: viewModel.generationTime,
                        audioLength: viewModel.audioLength,
                        streamingAudio: viewModel.streamingAudioDuration,
                        streamingWaiting: viewModel.streamingWaitingDuration,
                        streamingTotal: viewModel.streamingTotalDuration,
                        isCustomEngine: viewModel.selectedEngine == .custom,
                        latestRatio: viewModel.latestRealtimeRatio,
                        averageRatio: viewModel.averageRealtimeRatio
                    )

                    // Generated Speech Codes (for web export)
                    if !viewModel.generatedCodes.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Generated Speech Codes")
                                .font(.headline)

                            Text("Copy these codes to use in the web demo")
                                .font(.caption)
                                .foregroundColor(.secondary)

                            TextEditor(text: .constant(viewModel.generatedCodes))
                                .font(.system(.caption, design: .monospaced))
                                .frame(height: 120)
                                .padding(8)
                                .background(Color(.systemGray6))
                                .cornerRadius(8)
                                .textSelection(.enabled)

                            Button(action: {
                                UIPasteboard.general.string = viewModel.generatedCodes
                            }) {
                                Label("Copy to Clipboard", systemImage: "doc.on.doc")
                                    .font(.subheadline)
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .padding()
                        .background(Color(.systemBackground))
                        .cornerRadius(12)
                        .shadow(color: .black.opacity(0.1), radius: 5, x: 0, y: 2)
                    }
                }
                .padding()
            }
            .navigationTitle("Text-to-Speech")
            .navigationBarTitleDisplayMode(.inline)
        }
        .onAppear {
            Task {
                await viewModel.initialize()
            }
        }
    }
}





// MARK: - Preview

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
