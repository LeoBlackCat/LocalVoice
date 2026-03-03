//
//  DebugOptionsView.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI


// MARK: - Debug Options View

@available(iOS 26.0, *)
struct DebugOptionsView: View {
    private var metricsStore: LLMMetricsStore { LLMMetricsStore.shared }
    private var ttsMetricsStore: TTSMetricsStore { TTSMetricsStore.shared }

    var body: some View {
        List {
            // LLM Performance Metrics Section
            Section {
                if metricsStore.hasMetrics {
                    LabeledContent("Model", value: metricsStore.lastModelName)

                    LabeledContent("GPU", value: metricsStore.gpuName)

                    LabeledContent("Metal", value: metricsStore.isMetalEnabled ? "Enabled" : "Disabled")

                    Divider()

                    LabeledContent("Prompt Tokens", value: "\(metricsStore.lastPromptTokens)")

                    LabeledContent("TTFT (Time to First Token)") {
                        Text(String(format: "%.2fs", metricsStore.lastPromptProcessingTime))
                            .foregroundColor(.secondary)
                    }

                    LabeledContent("Prompt Speed") {
                        Text(String(format: "%.1f t/s", metricsStore.promptTokensPerSecond))
                            .foregroundColor(.blue)
                    }

                    Divider()

                    LabeledContent("Generated Tokens", value: "\(metricsStore.lastGeneratedTokens)")

                    LabeledContent("Generation Time") {
                        Text(String(format: "%.2fs", metricsStore.lastGenerationTime))
                            .foregroundColor(.secondary)
                    }

                    LabeledContent("Generation Speed") {
                        Text(String(format: "%.1f t/s", metricsStore.generationTokensPerSecond))
                            .foregroundColor(.green)
                    }

                    Divider()

                    LabeledContent("Total Time") {
                        Text(String(format: "%.2fs", metricsStore.lastTotalTime))
                            .fontWeight(.semibold)
                    }

                    if let timestamp = metricsStore.lastTimestamp {
                        LabeledContent("Last Run") {
                            Text(timestamp, style: .relative)
                                .foregroundColor(.secondary)
                        }
                    }
                } else {
                    Text("No LLM metrics yet. Run a chat with Local Models to see performance data.")
                        .foregroundColor(.secondary)
                        .font(.caption)
                }
            } header: {
                HStack {
                    Text("LLM Performance")
                    Spacer()
                    if metricsStore.hasMetrics {
                        Button("Clear") {
                            metricsStore.clear()
                        }
                        .font(.caption)
                    }
                }
            } footer: {
                Text("Metrics from the last Local Models (llama.cpp) generation")
            }

            // TTS Performance Metrics Section
            Section {
                if ttsMetricsStore.hasMetrics {
                    ForEach(ttsMetricsStore.voiceStats) { stat in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(stat.displayName)
                                    .fontWeight(.medium)
                                Spacer()
                                Text(String(format: "%.1f codes/s", stat.avgCodesPerSecond))
                                    .foregroundColor(.green)
                                    .fontWeight(.semibold)
                            }
                            HStack {
                                Text("Avg: \(String(format: "%.0f", stat.avgCodesGenerated)) codes in \(String(format: "%.1f", stat.avgGenerationTime))s")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Spacer()
                                Text("\(stat.totalGenerations) runs")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                } else {
                    Text("No TTS metrics yet. Use voice generation to see performance data.")
                        .foregroundColor(.secondary)
                        .font(.caption)
                }
            } header: {
                HStack {
                    Text("TTS Performance")
                    Spacer()
                    if ttsMetricsStore.hasMetrics {
                        Button("Clear") {
                            ttsMetricsStore.clear()
                        }
                        .font(.caption)
                    }
                }
            } footer: {
                Text("Per-voice generation speed (sorted by fastest)")
            }

            Section {
                NavigationLink("TTS Test") {
                    ContentView()
                }

                NavigationLink("STT Test") {
                    if #available(iOS 26.0, *) {
                        STTTestView()
                    } else {
                        Text("Speech recognition requires iOS 26+")
                    }
                }

                NavigationLink("Loading Animations") {
                    LoadingAnimationPreviews()
                }

                NavigationLink("Phonemizer Test") {
                    PhonemizerTestView()
                }

                NavigationLink("Beep Test") {
                    BeepTestView()
                }

                NavigationLink("Tool Calls") {
                    ToolCallsView(ragManager: RAGManager.shared)
                }
            } header: {
                Text("Test Tools")
            } footer: {
                Text("Test individual components and features")
            }

            Section {
                Toggle("Enable Verbose Logging", isOn: .constant(false))
                    .disabled(true)

                Toggle("Show Performance Metrics", isOn: .constant(true))
                    .disabled(true)
            } header: {
                Text("Logging")
            } footer: {
                Text("Debug options coming soon")
            }
        }
        .navigationTitle("Debug Options")
        .navigationBarTitleDisplayMode(.inline)
    }
}
