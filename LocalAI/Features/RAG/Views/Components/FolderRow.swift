//
//  FolderRow.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI
import NeoBrutalism


// MARK: - Folder Row

@available(iOS 26.0, *)
struct FolderRow: View {
    let folder: Folder
    let isExpanded: Bool
    let documents: [StoredDocument]
    let onToggle: () -> Void
    let onStartChat: () -> Void
    let onDeleteFolder: () -> Void
    let onDeleteDocument: (Int64) -> Void
    let onMoveDocument: (StoredDocument) -> Void
    let onStartChatWithDocument: (StoredDocument) -> Void
    let onViewPDFWithDocument: (StoredDocument) -> Void
    let onExplainDocument: (StoredDocument) -> Void  // NEW: Explain PDF with TTS
    let ragManager: RAGManager
    let llmManager: FoundationLLMManager
    let onSummaryUpdated: () -> Void

    @EnvironmentObject var styleManager: StyleManager

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Folder header
            HStack(spacing: 8) {
                // Tappable area for expanding/collapsing
                Button {
                    onToggle()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .foregroundColor(styleManager.isNeo ? .primary : .secondary)
                            .font(styleManager.isNeo ? .caption.bold() : .caption)

                        Image(systemName: folder.icon ?? "folder.fill")
                            .foregroundColor(Color(hex: folder.color ?? "#4A90E2"))
                            .font(.title3)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(folder.name)
                                .font(styleManager.subheadlineBoldFont)
                                .fontWeight(styleManager.boldWeight)
                                .foregroundColor(.primary)

                            Text("\(documents.count) documents")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .buttonStyle(.plain)

                Spacer()

                // Start Chat with Folder button
                Button {
                    onStartChat()
                } label: {
                    Image(systemName: "message.fill")
                        .foregroundColor(styleManager.isNeo ? .primary : .green)
                        .font(.title3)
                }
                .buttonStyle(.borderless)

                // Delete Folder button
                Button(role: .destructive) {
                    onDeleteFolder()
                } label: {
                    Image(systemName: "trash")
                        .foregroundColor(.red)
                        .font(.title3)
                }
                .buttonStyle(.borderless)
            }
            .padding()
            .background(styleManager.inputBackground)
            .styledContainer(cornerRadius: 8)

            // Documents in folder (when expanded)
            if isExpanded && !documents.isEmpty {
                VStack(spacing: 8) {
                    ForEach(documents, id: \.id) { doc in
                        DocumentRow(
                            document: doc,
                            onDelete: {
                                onDeleteDocument(doc.id)
                            },
                            onMove: {
                                onMoveDocument(doc)
                            },
                            onStartChat: {
                                onStartChatWithDocument(doc)
                            },
                            onViewPDF: {
                                onViewPDFWithDocument(doc)
                            },
                            onExplain: {
                                onExplainDocument(doc)
                            },
                            ragManager: ragManager,
                            llmManager: llmManager,
                            onSummaryUpdated: onSummaryUpdated
                        )
                    }
                }
                .padding(.top, 8)
                .padding(.leading, 16)
            }
        }
    }
}
