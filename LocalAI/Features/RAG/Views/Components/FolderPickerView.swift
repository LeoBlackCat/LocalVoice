//
//  FolderPickerView.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI


// MARK: - Folder Picker View

struct FolderPickerView: View {
    let folders: [Folder]
    @Binding var selectedFolderId: Int64?
    let onDone: () -> Void
    let onCreateFolder: () -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if folders.isEmpty {
                    // No folders - show create folder prompt
                    VStack(spacing: 20) {
                        Spacer()

                        Image(systemName: "folder.badge.plus")
                            .font(.system(size: 60))
                            .foregroundColor(.blue)

                        Text("No folders yet")
                            .font(.title3)
                            .fontWeight(.semibold)

                        Text("Create your first folder to organize documents")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)

                        Button {
                            onCreateFolder()
                        } label: {
                            HStack {
                                Image(systemName: "folder.badge.plus")
                                Text("Create Folder")
                            }
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.blue)
                            .foregroundColor(.white)
                            .cornerRadius(12)
                        }
                        .padding()

                        Spacer()
                    }
                } else {
                    // Has folders - show selection
                    ScrollView {
                        VStack(spacing: 16) {
                            Text("Select a folder for your document(s)")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                                .padding(.top)

                            // Folders list
                            ForEach(folders, id: \.id) { folder in
                                Button {
                                    selectedFolderId = folder.id
                                    DispatchQueue.main.async {
                                        onDone()
                                    }
                                } label: {
                                    HStack {
                                        Image(systemName: folder.icon ?? "folder.fill")
                                            .foregroundColor(Color(hex: folder.color ?? "#4A90E2"))

                                        Text(folder.name)
                                            .font(.body)

                                        Spacer()

                                        if selectedFolderId == folder.id {
                                            Image(systemName: "checkmark")
                                                .foregroundColor(.blue)
                                        }
                                    }
                                    .padding()
                                    .background(Color(.systemGray6))
                                    .cornerRadius(8)
                                }
                                .padding(.horizontal)
                            }
                        }
                        .padding(.bottom, 100)
                    }

                    // Create new folder button (fixed at bottom)
                    VStack {
                        Spacer()
                        Button {
                            onCreateFolder()
                        } label: {
                            HStack {
                                Image(systemName: "folder.badge.plus")
                                Text("Create New Folder")
                            }
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.blue)
                            .foregroundColor(.white)
                            .cornerRadius(12)
                        }
                        .padding()
                        .background(Color(.systemBackground))
                    }
                    .frame(height: 80)
                }
            }
            .navigationTitle("Choose Folder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        selectedFolderId = nil
                        onDone()
                    }
                }
            }
        }
    }
}
