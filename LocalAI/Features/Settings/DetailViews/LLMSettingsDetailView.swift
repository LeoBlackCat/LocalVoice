//
//  LLMSettingsDetailView.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI


// MARK: - LLM Settings Detail View

@available(iOS 26.0, *)
struct LLMSettingsDetailView: View {
    @Bindable var llmManager: FoundationLLMManager
    @Environment(\.dismiss) var dismiss

    var body: some View {
        List {
            // Personality
            Section {
                Picker("Personality", selection: $llmManager.currentPersonality) {
                    ForEach(FoundationLLMManager.Personality.allCases.filter { $0 != .custom }, id: \.self) { personality in
                        VStack(alignment: .leading) {
                            Text(personality.displayName)
                            Text(personality.description)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .tag(personality)
                    }
                }
                .pickerStyle(.inline)
            } header: {
                Text("Personality")
            } footer: {
                Text(llmManager.currentPersonality.description)
            }

            // Temperature
            Section {
                VStack(spacing: 8) {
                    HStack {
                        Text("Temperature")
                        Spacer()
                        Text(String(format: "%.1f", llmManager.temperature))
                            .foregroundColor(.secondary)
                            .monospacedDigit()
                    }

                    Slider(value: $llmManager.temperature, in: 0...2, step: 0.1)
                }
            } footer: {
                Text("0.0 = Deterministic, 2.0 = Creative. Default: 0.7")
            }

            // Context Management
            Section("Context Management") {
                HStack {
                    Text("Estimated Tokens")
                    Spacer()
                    Text("\(llmManager.estimatedTokens.formatted()) / 4,096")
                        .foregroundColor(.secondary)
                        .monospacedDigit()
                }

                HStack {
                    Text("Context Usage")
                    Spacer()
                    HStack(spacing: 4) {
                        Text("\(Int(llmManager.contextUsagePercent * 100))%")
                            .foregroundColor(contextColor)
                            .monospacedDigit()

                        Circle()
                            .fill(contextColor)
                            .frame(width: 8, height: 8)
                    }
                }

                if let compactionTime = llmManager.lastCompactionTime {
                    HStack {
                        Text("Last Compacted")
                        Spacer()
                        Text(compactionTime, style: .relative)
                            .foregroundColor(.secondary)
                    }
                }

                Button("Compact Context Now") {
                    Task {
                        try? await llmManager.compactContext()
                    }
                }
                .disabled(llmManager.conversationHistory.count < 5 || llmManager.isCompacting)
            }

            // RAG Settings
            Section {
                HStack {
                    Text("Document Chunks")
                    Spacer()
                    Stepper("\(llmManager.ragTopK)", value: $llmManager.ragTopK, in: 3...10)
                        .monospacedDigit()
                }

                Text("Number of document chunks to retrieve when searching. More chunks = more context but uses more tokens.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } header: {
                Text("RAG (Document Search)")
            } footer: {
                Text("RAG allows the assistant to search your indexed PDF documents. Adjust how many chunks to retrieve per search.")
            }

            // Memory Extraction
            Section {
                if llmManager.extractedMemory.isEmpty {
                    Text("No memory extracted yet")
                        .foregroundColor(.secondary)
                        .font(.caption)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        if let extractionTime = llmManager.lastMemoryExtractionTime {
                            Text("Extracted \(extractionTime, style: .relative)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }

                        Text(llmManager.extractedMemory)
                            .font(.caption)
                            .foregroundColor(.primary)
                            .textSelection(.enabled)
                    }
                }

                Button("Extract Memory Now") {
                    Task {
                        try? await llmManager.extractMemory()
                    }
                }
                .disabled(llmManager.conversationHistory.count < 3)

                if !llmManager.extractedMemory.isEmpty {
                    Button("Clear Memory") {
                        llmManager.clearMemory()
                    }
                    .foregroundColor(.red)
                }
            } header: {
                Text("Conversation Memory")
            } footer: {
                Text("AI extracts key facts and preferences from your conversation. This is experimental - check if it captures useful information.")
                    .font(.caption)
            }
        }
        .navigationTitle("LLM Settings")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var contextColor: Color {
        if llmManager.contextUsagePercent >= 0.9 {
            return .red
        } else if llmManager.contextUsagePercent >= 0.8 {
            return .orange
        } else if llmManager.contextUsagePercent >= 0.6 {
            return .blue
        } else {
            return .green
        }
    }
}
