//
//  DocumentRow.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI
import NeoBrutalism


@available(iOS 26.0, *)
struct DocumentRow: View {
    let document: StoredDocument
    let onDelete: () -> Void
    var onMove: (() -> Void)? = nil
    var onStartChat: (() -> Void)? = nil
    var onViewPDF: (() -> Void)? = nil
    var onExplain: (() -> Void)? = nil  // NEW: Explain PDF with TTS
    let ragManager: RAGManager
    let llmManager: FoundationLLMManager
    let onSummaryUpdated: () -> Void  // Callback to refresh document list

    @EnvironmentObject var styleManager: StyleManager
    @State private var isExpanded = false
    @State private var isResummarizing = false
    @State private var resummarizeError: String?

    init(
        document: StoredDocument,
        onDelete: @escaping () -> Void,
        onMove: (() -> Void)? = nil,
        onStartChat: (() -> Void)? = nil,
        onViewPDF: (() -> Void)? = nil,
        onExplain: (() -> Void)? = nil,
        ragManager: RAGManager,
        llmManager: FoundationLLMManager,
        onSummaryUpdated: @escaping () -> Void
    ) {
        self.document = document
        self.onDelete = onDelete
        self.onMove = onMove
        self.onStartChat = onStartChat
        self.onViewPDF = onViewPDF
        self.onExplain = onExplain
        self.ragManager = ragManager
        self.llmManager = llmManager
        self.onSummaryUpdated = onSummaryUpdated
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            // Main row
            HStack(spacing: 8) {
                Image(systemName: "doc.fill")
                    .foregroundColor(styleManager.iconTint)
                    .font(.title3)

                // Tappable title area (toggles summary if available)
                Button {
                    if document.summary != nil {
                        withAnimation {
                            isExpanded.toggle()
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        VStack(alignment: .leading, spacing: 4) {
                            // Title (generated) or filename if no title
                            if let title = document.title {
                                Text(title)
                                    .font(styleManager.subheadlineBoldFont)
                                    .fontWeight(styleManager.boldWeight)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)

                                Text(document.filename)
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            } else {
                                Text(document.filename)
                                    .font(styleManager.subheadlineBoldFont)
                                    .fontWeight(styleManager.mediumWeight)
                                    .lineLimit(1)
                            }
                        }
                        .foregroundColor(.primary)

                        // Chevron icon if summary exists
                        if document.summary != nil {
                            Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .buttonStyle(.plain)

                Spacer()

                // Options menu
                Menu {
                    if let viewPDF = onViewPDF {
                        Button {
                            viewPDF()
                        } label: {
                            Label("View PDF", systemImage: "doc.text.magnifyingglass")
                        }
                    }

                    if let startChat = onStartChat {
                        Button {
                            startChat()
                        } label: {
                            Label("Start Chat", systemImage: "message.fill")
                        }
                    }

                    if let explain = onExplain {
                        Button {
                            explain()
                        } label: {
                            Label("Create Audio Summary", systemImage: "waveform")
                        }
                    }

                    if let move = onMove {
                        Button {
                            move()
                        } label: {
                            Label("Move to Folder", systemImage: "folder")
                        }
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

            // Expandable summary section
            if isExpanded, let summary = document.summary {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image(systemName: "doc.text")
                            .foregroundColor(styleManager.isNeo ? .primary : .green)
                            .font(.caption)
                        Text(styleManager.styledText("Summary"))
                            .font(styleManager.captionBoldFont)
                            .foregroundColor(.secondary)
                        Spacer()
                        if let date = document.summaryDate {
                            Text(date, style: .date)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }

                    Text(summary)
                        .font(.subheadline)
                        .foregroundColor(.primary)
                        .padding(12)
                        .background(styleManager.isNeo ? styleManager.inputBackground : Color(.systemGray6))
                        .styledContainer(borderWidth: 1, cornerRadius: 8)

                    // Resummarize buttons
                    HStack(spacing: 12) {
                        Button {
                            Task {
                                await regenerateSummary(fullMode: false)
                            }
                        } label: {
                            HStack(spacing: 4) {
                                if isResummarizing {
                                    ProgressView()
                                        .scaleEffect(0.7)
                                } else {
                                    Image(systemName: "arrow.clockwise")
                                }
                                Text(styleManager.styledText("Brief"))
                            }
                            .font(styleManager.isNeo ? .caption.weight(.bold) : .caption)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .foregroundColor(styleManager.isNeo ? .primary : .blue)
                            .background(styleManager.isNeo ? styleManager.inputBackground : Color.blue.opacity(0.1))
                            .styledContainer(cornerRadius: 8)
                        }
                        .disabled(isResummarizing)

                        Button {
                            Task {
                                await regenerateSummary(fullMode: true)
                            }
                        } label: {
                            HStack(spacing: 4) {
                                if isResummarizing {
                                    ProgressView()
                                        .scaleEffect(0.7)
                                } else {
                                    Image(systemName: "arrow.clockwise.circle.fill")
                                }
                                Text(styleManager.styledText(styleManager.isNeo ? "Full" : "Full (takes time)"))
                            }
                            .font(styleManager.isNeo ? .caption.weight(.bold) : .caption)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .foregroundColor(styleManager.isNeo ? .primary : .purple)
                            .background(styleManager.isNeo ? styleManager.inputBackground : Color.purple.opacity(0.1))
                            .styledContainer(cornerRadius: 8)
                        }
                        .disabled(isResummarizing)

                        Spacer()
                    }
                    .padding(.top, 4)

                    // Error message if resummarization fails
                    if let error = resummarizeError {
                        Text("Error: \(error)")
                            .font(.caption)
                            .foregroundColor(.red)
                            .padding(8)
                            .background(Color.red.opacity(0.1))
                            .styledContainer(borderColor: .red, borderWidth: 1, cornerRadius: 4)
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.95, anchor: .top)))
            }
        }
    }

    private func regenerateSummary(fullMode: Bool) async {
        isResummarizing = true
        resummarizeError = nil

        do {
            print("🔄 [DocumentRow] Regenerating summary (mode: \(fullMode ? "FULL" : "BRIEF"))...")
            try await ragManager.regenerateSummary(
                documentId: document.id,
                fullMode: fullMode,
                llmManager: llmManager
            )

            // Refresh the document list
            await MainActor.run {
                onSummaryUpdated()
                isResummarizing = false
            }

            print("✅ [DocumentRow] Summary regenerated successfully")
        } catch {
            await MainActor.run {
                resummarizeError = error.localizedDescription
                isResummarizing = false
            }
            print("❌ [DocumentRow] Summary regeneration failed: \(error)")
        }
    }
}
