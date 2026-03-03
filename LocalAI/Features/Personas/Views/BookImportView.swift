//
//  BookImportView.swift
//  PersonaBuilder Integration
//
//  Full-screen sheet for configuring book persona import
//  Supports multi-file selection and persona description fields
//

import SwiftUI
import UniformTypeIdentifiers
import NeoBrutalism

@available(iOS 18.0, *)
struct BookImportView: View {
    @EnvironmentObject var styleManager: StyleManager
    @Environment(\.dismiss) private var dismiss

    // Supported file types for book import
    private static let bookFileTypes: [UTType] = {
        var types: [UTType] = [.plainText, .text]
        // Add markdown type if available
        if let mdType = UTType(filenameExtension: "md") {
            types.append(mdType)
        }
        if let markdownType = UTType("net.daringfireball.markdown") {
            types.append(markdownType)
        }
        // Add a catch-all for text-based files
        if let textType = UTType("public.utf8-plain-text") {
            types.append(textType)
        }
        return types
    }()

    // File selection
    @State private var selectedFiles: [URL] = []
    @State private var showingPicker = false
    @State private var pickerMode: PickerMode = .files

    private enum PickerMode {
        case files
        case folder
    }

    // Persona details
    @State private var personaName: String = ""
    @State private var bio: String = ""
    @State private var speakingStyle: String = ""
    @State private var customPrompt: String = ""

    let onImport: (BookImportConfig) -> Void
    let onCancel: () -> Void

    // Validation
    private var isValid: Bool {
        !selectedFiles.isEmpty && !personaName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Group {
                if styleManager.isNeo {
                    neoBrutalismContent
                } else {
                    classicContent
                }
            }
            .navigationTitle("Import Book")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        onCancel()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Import") {
                        performImport()
                    }
                    .disabled(!isValid)
                    .fontWeight(.semibold)
                }
            }
            .fileImporter(
                isPresented: $showingPicker,
                allowedContentTypes: pickerMode == .files ? Self.bookFileTypes : [.folder],
                allowsMultipleSelection: pickerMode == .files
            ) { result in
                if pickerMode == .files {
                    handleFileSelection(result)
                } else {
                    handleFolderSelection(result)
                }
            }
        }
        .nbTheme(styleManager.currentNeoColor.theme)
    }

    // MARK: - NeoBrutalism Style

    private var neoBrutalismContent: some View {
        ScrollView {
            VStack(spacing: 20) {
                // Files Section
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("FILES")
                            .font(.caption.weight(.black))
                            .foregroundColor(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.black)

                        Spacer()

                        // Add buttons
                        HStack(spacing: 8) {
                            Button {
                                pickerMode = .files
                                showingPicker = true
                            } label: {
                                Label("Add Files", systemImage: "doc.badge.plus")
                                    .font(.caption.weight(.bold))
                            }
                            .buttonStyle(.neoBrutalism(type: .neutral))

                            Button {
                                pickerMode = .folder
                                showingPicker = true
                            } label: {
                                Label("Add Folder", systemImage: "folder.badge.plus")
                                    .font(.caption.weight(.bold))
                            }
                            .buttonStyle(.neoBrutalism(type: .neutral))
                        }
                    }

                    if selectedFiles.isEmpty {
                        Text("No files selected")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 24)
                            .background(styleManager.inputBackground)
                            .border(Color.primary, width: 2)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(selectedFiles, id: \.self) { url in
                                HStack {
                                    Image(systemName: fileIcon(for: url))
                                        .foregroundColor(.primary)
                                    Text(url.lastPathComponent)
                                        .font(.subheadline)
                                        .lineLimit(1)
                                    Spacer()
                                    Button {
                                        removeFile(url)
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundColor(.red)
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)

                                if url != selectedFiles.last {
                                    Rectangle()
                                        .fill(Color.primary)
                                        .frame(height: 1)
                                }
                            }
                        }
                        .background(styleManager.inputBackground)
                        .border(Color.primary, width: 2)
                    }
                }

                // Persona Details Section
                VStack(alignment: .leading, spacing: 12) {
                    Text("PERSONA DETAILS")
                        .font(.caption.weight(.black))
                        .foregroundColor(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.black)

                    // Name field (required)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Name *")
                            .font(.caption.weight(.bold))
                        TextField("Persona name", text: $personaName)
                            .textInputAutocapitalization(.words)
                            .padding(12)
                            .background(styleManager.inputBackground)
                            .border(Color.primary, width: 2)
                    }

                    // Bio field
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Bio (who they are)")
                            .font(.caption.weight(.bold))
                        TextEditor(text: $bio)
                            .frame(minHeight: 60)
                            .padding(8)
                            .scrollContentBackground(.hidden)
                            .background(styleManager.inputBackground)
                            .border(Color.primary, width: 2)
                    }

                    // Speaking Style field
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Speaking Style (how they talk)")
                            .font(.caption.weight(.bold))
                        TextEditor(text: $speakingStyle)
                            .frame(minHeight: 60)
                            .padding(8)
                            .scrollContentBackground(.hidden)
                            .background(styleManager.inputBackground)
                            .border(Color.primary, width: 2)
                    }

                    // Custom Prompt field
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Custom System Prompt (optional)")
                            .font(.caption.weight(.bold))
                        TextEditor(text: $customPrompt)
                            .frame(minHeight: 80)
                            .padding(8)
                            .scrollContentBackground(.hidden)
                            .background(styleManager.inputBackground)
                            .border(Color.primary, width: 2)
                    }
                }
            }
            .padding()
        }
        .background(styleManager.neoBackground)
    }

    // MARK: - Classic Style

    private var classicContent: some View {
        Form {
            // Files Section
            Section {
                if selectedFiles.isEmpty {
                    Text("No files selected")
                        .foregroundColor(.secondary)
                } else {
                    ForEach(selectedFiles, id: \.self) { url in
                        HStack {
                            Image(systemName: fileIcon(for: url))
                                .foregroundColor(.blue)
                            Text(url.lastPathComponent)
                                .lineLimit(1)
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                removeFile(url)
                            } label: {
                                Label("Remove", systemImage: "trash")
                            }
                        }
                    }
                }

                HStack {
                    Button {
                        pickerMode = .files
                        showingPicker = true
                    } label: {
                        Label("Add Files", systemImage: "doc.badge.plus")
                    }

                    Spacer()

                    Button {
                        pickerMode = .folder
                        showingPicker = true
                    } label: {
                        Label("Add Folder", systemImage: "folder.badge.plus")
                    }
                }
            } header: {
                Text("Files")
            } footer: {
                Text("Select .md or .txt files to import as a persona")
            }

            // Persona Details Section
            Section {
                TextField("Persona name", text: $personaName)
                    .textInputAutocapitalization(.words)
            } header: {
                Text("Name")
            } footer: {
                Text("Required")
            }

            Section {
                TextEditor(text: $bio)
                    .frame(minHeight: 60)
            } header: {
                Text("Bio")
            } footer: {
                Text("Who they are, their background (optional)")
            }

            Section {
                TextEditor(text: $speakingStyle)
                    .frame(minHeight: 60)
            } header: {
                Text("Speaking Style")
            } footer: {
                Text("How they talk, their mannerisms (optional)")
            }

            Section {
                TextEditor(text: $customPrompt)
                    .frame(minHeight: 80)
            } header: {
                Text("Custom System Prompt")
            } footer: {
                Text("Override the default system prompt (optional)")
            }
        }
    }

    // MARK: - Helpers

    private func fileIcon(for url: URL) -> String {
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "md", "markdown":
            return "doc.text"
        case "txt":
            return "doc.plaintext"
        default:
            return "doc"
        }
    }

    private func removeFile(_ url: URL) {
        selectedFiles.removeAll { $0 == url }
    }

    private func handleFileSelection(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            for url in urls {
                // Start security-scoped access
                guard url.startAccessingSecurityScopedResource() else { continue }

                // Add if not duplicate
                if !selectedFiles.contains(url) {
                    selectedFiles.append(url)

                    // Set default name from first file
                    if personaName.isEmpty {
                        personaName = url.deletingPathExtension().lastPathComponent
                            .replacingOccurrences(of: "_", with: " ")
                            .replacingOccurrences(of: "-", with: " ")
                    }
                }
            }
        case .failure(let error):
            print("File selection error: \(error)")
        }
    }

    private func handleFolderSelection(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let folderURL = urls.first else { return }

            // Start security-scoped access
            guard folderURL.startAccessingSecurityScopedResource() else { return }

            // Find all .md and .txt files in folder
            let fm = FileManager.default
            guard let contents = try? fm.contentsOfDirectory(at: folderURL, includingPropertiesForKeys: nil) else {
                folderURL.stopAccessingSecurityScopedResource()
                return
            }

            let bookFiles = contents.filter { url in
                let ext = url.pathExtension.lowercased()
                return ext == "md" || ext == "markdown" || ext == "txt"
            }

            for url in bookFiles {
                if !selectedFiles.contains(url) {
                    selectedFiles.append(url)
                }
            }

            // Set default name from folder
            if personaName.isEmpty && !bookFiles.isEmpty {
                personaName = folderURL.lastPathComponent
                    .replacingOccurrences(of: "_", with: " ")
                    .replacingOccurrences(of: "-", with: " ")
            }

        case .failure(let error):
            print("Folder selection error: \(error)")
        }
    }

    private func performImport() {
        let description = BookImportConfig.makeDescription(
            bio: bio,
            speakingStyle: speakingStyle,
            customPrompt: customPrompt
        )

        let config = BookImportConfig(
            files: selectedFiles,
            personaName: personaName.trimmingCharacters(in: .whitespacesAndNewlines),
            description: description
        )

        onImport(config)
    }
}
