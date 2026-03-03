//
//  MoveDocumentView.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI


// MARK: - Move Document View

struct MoveDocumentView: View {
    let document: StoredDocument
    let folders: [Folder]
    let currentFolderId: Int64?
    let onMove: (Int64?) -> Void
    let onCancel: () -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Move '\(document.filename)' to:")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .listRowBackground(Color.clear)
                }

                // Folders only (no Uncategorized option)
                Section {
                    if folders.isEmpty {
                        Text("No folders available. Create a folder first.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(folders, id: \.id) { folder in
                            Button {
                                onMove(folder.id)
                            } label: {
                                HStack {
                                    Image(systemName: folder.icon ?? "folder.fill")
                                        .foregroundColor(Color(hex: folder.color ?? "#4A90E2"))

                                    Text(folder.name)
                                        .font(.body)
                                        .foregroundColor(.primary)

                                    Spacer()

                                    if currentFolderId == folder.id {
                                        Text("(current)")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                }
                            }
                            .disabled(currentFolderId == folder.id)
                            .opacity(currentFolderId == folder.id ? 0.5 : 1.0)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Move Document")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        onCancel()
                    }
                }
            }
        }
    }
}
