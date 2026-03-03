//
//  ToolCallsView.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI


// MARK: - Tool Calls View

@available(iOS 26.0, *)
struct ToolCallsView: View {
    @State var ragManager: RAGManager

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // Header
                VStack(spacing: 12) {
                    Image(systemName: "wrench.and.screwdriver.fill")
                        .font(.system(size: 60))
                        .foregroundColor(.purple)

                    Text("LLM Tool Calls")
                        .font(.title2)
                        .fontWeight(.bold)

                    Text("Document retrieval requests from the LLM")
                        .secondaryCaption()
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 20)

                // Stats
                if !ragManager.toolCallHistory.isEmpty {
                    HStack(spacing: 20) {
                        StatBox(
                            value: "\(ragManager.toolCallHistory.count)",
                            label: "Total Calls"
                        )

                        let totalDocs = ragManager.toolCallHistory.reduce(0) { $0 + $1.documentCount }
                        StatBox(
                            value: "\(totalDocs)",
                            label: "Docs Retrieved"
                        )

                        let totalChunks = ragManager.toolCallHistory.reduce(0) { $0 + $1.results.count }
                        StatBox(
                            value: "\(totalChunks)",
                            label: "Chunks"
                        )
                    }
                    .padding(.horizontal)
                }

                // Clear button
                if !ragManager.toolCallHistory.isEmpty {
                    Button {
                        ragManager.clearToolCallHistory()
                    } label: {
                        HStack {
                            Image(systemName: "trash")
                            Text("Clear History")
                        }
                        .font(.subheadline)
                        .foregroundColor(.red)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color.red.opacity(0.1))
                        .cornerRadius(8)
                    }
                }

                // Tool calls list
                if ragManager.toolCallHistory.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "tray")
                            .font(.system(size: 40))
                            .foregroundColor(.secondary)

                        Text("No tool calls yet")
                            .font(.subheadline)
                            .foregroundColor(.secondary)

                        Text("Start a chat and ask about your documents to see tool calls here")
                            .secondaryCaption()
                            .multilineTextAlignment(.center)
                    }
                    .padding(40)
                } else {
                    VStack(spacing: 12) {
                        ForEach(ragManager.toolCallHistory.reversed()) { call in
                            ToolCallCard(call: call)
                        }
                    }
                    .padding(.horizontal)
                }
            }
        }
    }
}
