//
//  DocumentLibraryView.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI
import AVFAudio
import NeoBrutalism


// MARK: - Document Library View

@available(iOS 26.0, *)
struct DocumentLibraryView: View {
    @State var ragManager: RAGManager
    let llmManager: FoundationLLMManager  // For summarization
    @Binding var selectedAppTab: AppTab  // For tab switching
    @Binding var activeContext: ChatContext  // Current chat context
    @Binding var shouldInitializeChat: Bool  // Trigger chat initialization
    @Binding var showFolderPickerFromToolbar: Bool  // Controlled by parent toolbar
    var onNavigateToChat: (() -> Void)? = nil  // Direct callback for drawer navigation
    @State private var documents: [StoredDocument] = []
    @State private var stats: DatabaseStats?
    @State private var isInitialized = false
    @State private var initError: String?

    @State private var showDocumentPicker = false
    @State private var selectedPDF: URL?

    // Batch indexing state
    @State private var isBatchIndexing = false
    @State private var batchIndexingCurrent = 0
    @State private var batchIndexingTotal = 0
    @State private var batchIndexingCurrentFile = ""

    @State private var searchQuery = ""
    @State private var searchResults: [SearchResult] = []
    @State private var isSearching = false

    // Folder management
    @State private var folders: [Folder] = []
    @State private var expandedFolders: Set<Int64> = []
    @State private var expandedFolderDocLists: Set<Int64> = []  // For "Show N more" pattern
    @State private var showNewFolderDialog = false
    @State private var newFolderName = ""
    @State private var selectedFolderForUpload: Int64? = nil
    @State private var showFolderPicker = false
    @State private var documentToMove: StoredDocument? = nil

    @State private var showPDFViewer = false
    @State private var pdfViewerDocument: StoredDocument? = nil
    @State private var pdfViewerPage: Int? = nil

    // Folder deletion confirmation
    @State private var folderToDelete: Folder? = nil
    @State private var folderToDeleteDocCount: Int = 0
    @State private var showDeleteFolderConfirmation = false

    // Document deletion confirmation
    @State private var documentToDelete: StoredDocument? = nil
    @State private var showDeleteDocumentConfirmation = false

    @EnvironmentObject var styleManager: StyleManager

    // PDF Explainer (TTS narration)
    @StateObject private var explainerViewModel = PDFExplainerViewModel()
    @StateObject private var voiceManager = VoiceManager()
    private let ttsSettings = TTSSettings.shared
    @State private var audioToShare: URL?
    @State private var audioPlayer: AVAudioPlayer?
    @State private var explanations: [StoredExplanation] = []

    var body: some View {
        Group {
            if styleManager.isNeo {
                neoDocumentsContent
            } else {
                classicDocumentsContent
            }
        }
        .sheet(isPresented: $showDocumentPicker) {
            DocumentPicker(selectedURL: $selectedPDF, onSelect: handleDocumentSelected)
        }
        .sheet(isPresented: $showFolderPicker) {
            FolderPickerView(folders: folders, selectedFolderId: $selectedFolderForUpload, onDone: {
                showFolderPicker = false
                if selectedFolderForUpload != nil || folders.isEmpty {
                    showDocumentPicker = true
                }
            }, onCreateFolder: {
                showNewFolderDialog = true
            })
        }
        .sheet(item: $documentToMove) { doc in
            MoveDocumentView(document: doc, folders: folders, currentFolderId: doc.folderId, onMove: { folderId in
                Task {
                    await moveDocument(doc.id, to: folderId)
                    documentToMove = nil
                }
            }, onCancel: {
                documentToMove = nil
            })
        }
        .sheet(isPresented: $showPDFViewer) {
            if let doc = pdfViewerDocument {
                PDFViewerSheet(document: doc, initialPage: pdfViewerPage)
            }
        }
        .sheet(item: $audioToShare) { url in
            ShareSheet(activityItems: [url])
        }
        .overlay(alignment: .bottom) {
            // Show full overlay only when not minimized
            if !explainerViewModel.isMinimized && (explainerViewModel.isProcessing || explainerViewModel.generatedAudioURL != nil || explainerViewModel.error != nil) {
                PDFExplainerProgressView(
                    viewModel: explainerViewModel,
                    onMinimize: {
                        explainerViewModel.minimize()
                    },
                    onCancel: {
                        explainerViewModel.cancel()
                    },
                    onExport: { url in
                        audioToShare = url
                    }
                )
            }
        }
        .alert("New Folder", isPresented: $showNewFolderDialog) {
            TextField("Folder name", text: $newFolderName)
            Button("Cancel", role: .cancel) {
                newFolderName = ""
            }
            Button("Create") {
                Task {
                    await createNewFolder()
                }
            }
        } message: {
            Text("Enter a name for the new folder")
        }
        .alert(
            "Delete \"\(folderToDelete?.name ?? "Folder")\"?",
            isPresented: $showDeleteFolderConfirmation
        ) {
            Button("Delete", role: .destructive) {
                if let folder = folderToDelete {
                    Task {
                        await performDeleteFolder(folder.id, withDocuments: true)
                    }
                }
            }
            Button("Cancel", role: .cancel) {
                folderToDelete = nil
                folderToDeleteDocCount = 0
            }
        } message: {
            if folderToDeleteDocCount > 0 {
                Text("This will permanently delete the folder and all \(folderToDeleteDocCount) document\(folderToDeleteDocCount == 1 ? "" : "s") inside it.")
            } else {
                Text("This folder is empty and will be deleted.")
            }
        }
        .alert(
            "Delete \"\(documentToDelete?.filename ?? "Document")\"?",
            isPresented: $showDeleteDocumentConfirmation
        ) {
            Button("Delete", role: .destructive) {
                if let doc = documentToDelete {
                    Task {
                        await deleteDocument(doc.id)
                    }
                }
                documentToDelete = nil
            }
            Button("Cancel", role: .cancel) {
                documentToDelete = nil
            }
        } message: {
            Text("This will permanently delete this document.")
        }
        .task {
            await initializeDatabase()
        }
        .onAppear {
            // Load voices for TTS narration
            voiceManager.loadVoices()
        }
        .onChange(of: showFolderPickerFromToolbar) { _, newValue in
            if newValue {
                showFolderPicker = true
                showFolderPickerFromToolbar = false
            }
        }
    }

    /// Whether indexing is in progress (for toolbar button state)
    var isIndexingInProgress: Bool {
        ragManager.isIndexing || isBatchIndexing
    }

    // MARK: - Neo-Brutalism Content

    private var neoDocumentsContent: some View {
        ScrollView {
            VStack(spacing: 16) {
                // Documents Banner
                TabHeroBanner(storageKey: "documents_hero_dismissed", banner: .docs)

                // Compact progress indicator (when minimized)
                if explainerViewModel.isMinimized && (explainerViewModel.isProcessing || explainerViewModel.generatedAudioURL != nil) {
                    CompactExplainerIndicator(
                        viewModel: explainerViewModel,
                        onTap: { explainerViewModel.expand() }
                    )
                }

                // Initialization state
                if !isInitialized {
                    if let error = initError {
                        errorView(error)
                    } else {
                        initializingView
                    }
                }

                // Folder Panes - each folder gets its own card
                if isInitialized {
                    // Empty state
                    if folders.isEmpty && documents.isEmpty {
                        NBCard(type: .neutral) {
                            Text("Document Library")
                                .font(.headline.weight(.bold))
                        } main: {
                            Text("No documents indexed yet. Tap + to add your first PDF.")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                                .padding(.vertical, 8)
                        }
                    }

                    // Individual folder panes
                    ForEach(folders) { folder in
                        let folderDocs = documents.filter { $0.folderId == folder.id }
                        neoFolderPane(folder: folder, documents: folderDocs)
                    }

                    // Uncategorized documents pane
                    let uncategorizedDocs = documents.filter { $0.folderId == nil }
                    if !uncategorizedDocs.isEmpty {
                        neoUncategorizedPane(documents: uncategorizedDocs)
                    }
                }

                // Generated Summaries (collapsible)
                if !explanations.isEmpty {
                    neoSummariesPane
                }

                // Batch/Single Indexing Progress
                if isBatchIndexing {
                    batchIndexingProgressView
                }
                if ragManager.isIndexing && !isBatchIndexing {
                    indexingProgressView
                }
            }
            .padding()
        }
        .background(styleManager.heroBannerBackground)
    }

    /// Individual folder pane (Neo style)
    private func neoFolderPane(folder: Folder, documents: [StoredDocument]) -> some View {
        let visibleDocs = Array(documents.prefix(5))
        let extraDocs = Array(documents.dropFirst(5))
        let isListExpanded = expandedFolderDocLists.contains(folder.id)

        return NBCard(type: .neutral) {
            // Header with folder name, Chat and More buttons
            HStack(spacing: 8) {
                Text("\(folder.name) (\(documents.count))")
                    .font(.headline.weight(.bold))
                    .foregroundColor(.primary)

                Spacer()

                // Chat button (active style)
                Button {
                    startChatWithFolder(folder)
                } label: {
                    HStack(spacing: 2) {
                        Image(systemName: "message.fill")
                        Text("CHAT")
                            .fontWeight(.black)
                    }
                    .font(.caption2)
                }
                .buttonStyle(.neoBrutalism())
                .disabled(documents.isEmpty)
                .opacity(documents.isEmpty ? 0.5 : 1.0)

                // More menu
                Menu {
                    Button(role: .destructive) {
                        folderToDelete = folder
                        folderToDeleteDocCount = documents.count
                        showDeleteFolderConfirmation = true
                    } label: {
                        Label("Delete Folder", systemImage: "trash")
                    }
                } label: {
                    Text("MORE")
                        .fontWeight(.black)
                        .font(.caption2)
                }
                .buttonStyle(.neoBrutalism(type: .neutral))
            }
        } main: {
            // Document list - always visible
            if documents.isEmpty {
                Text("No documents in this folder")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .padding(.vertical, 8)
            } else {
                VStack(spacing: 0) {
                    // First 5 documents
                    ForEach(Array(visibleDocs.enumerated()), id: \.element.id) { index, doc in
                        neoDocumentRow(doc: doc)
                        if index < visibleDocs.count - 1 || !extraDocs.isEmpty {
                            Divider()
                                .padding(.vertical, 8)
                        }
                    }

                    // "Show N more" for remaining documents
                    if !extraDocs.isEmpty {
                        DisclosureGroup(isExpanded: Binding(
                            get: { isListExpanded },
                            set: { newValue in
                                withAnimation {
                                    if newValue {
                                        expandedFolderDocLists.insert(folder.id)
                                    } else {
                                        expandedFolderDocLists.remove(folder.id)
                                    }
                                }
                            }
                        )) {
                            ForEach(Array(extraDocs.enumerated()), id: \.element.id) { index, doc in
                                neoDocumentRow(doc: doc)
                                if index < extraDocs.count - 1 {
                                    Divider()
                                        .padding(.vertical, 8)
                                }
                            }
                        } label: {
                            Text(isListExpanded ? "Hide \(extraDocs.count) files" : "Show \(extraDocs.count) more")
                                .font(.footnote.weight(.semibold))
                                .foregroundColor(.secondary)
                        }
                        .accentColor(.black)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func neoDocumentRow(doc: StoredDocument) -> some View {
        DocumentRow(
            document: doc,
            onDelete: {
                documentToDelete = doc
                showDeleteDocumentConfirmation = true
            },
            onMove: {
                documentToMove = doc
            },
            onStartChat: { startChatWithDocument(doc) },
            onViewPDF: {
                pdfViewerDocument = doc
                pdfViewerPage = nil
                showPDFViewer = true
            },
            onExplain: { Task { await explainDocument(doc) } },
            ragManager: ragManager,
            llmManager: llmManager,
            onSummaryUpdated: { Task { await refreshDocuments() } }
        )
    }

    /// Uncategorized documents pane (Neo style)
    private func neoUncategorizedPane(documents: [StoredDocument]) -> some View {
        let visibleDocs = Array(documents.prefix(5))
        let extraDocs = Array(documents.dropFirst(5))
        let isListExpanded = expandedFolderDocLists.contains(-1)

        return NBCard(type: .neutral) {
            // Header
            HStack(spacing: 8) {
                Text("Uncategorized (\(documents.count))")
                    .font(.headline.weight(.bold))
                    .foregroundColor(.primary)

                Spacer()
            }
        } main: {
            VStack(spacing: 0) {
                // First 5 documents
                ForEach(Array(visibleDocs.enumerated()), id: \.element.id) { index, doc in
                    neoDocumentRow(doc: doc)
                    if index < visibleDocs.count - 1 || !extraDocs.isEmpty {
                        Divider()
                            .padding(.vertical, 8)
                    }
                }

                // "Show N more" for remaining documents
                if !extraDocs.isEmpty {
                    DisclosureGroup(isExpanded: Binding(
                        get: { isListExpanded },
                        set: { newValue in
                            withAnimation {
                                if newValue {
                                    expandedFolderDocLists.insert(-1)
                                } else {
                                    expandedFolderDocLists.remove(-1)
                                }
                            }
                        }
                    )) {
                        ForEach(Array(extraDocs.enumerated()), id: \.element.id) { index, doc in
                            neoDocumentRow(doc: doc)
                            if index < extraDocs.count - 1 {
                                Divider()
                                    .padding(.vertical, 8)
                            }
                        }
                    } label: {
                        Text(isListExpanded ? "Hide \(extraDocs.count) files" : "Show \(extraDocs.count) more")
                            .font(.footnote.weight(.semibold))
                            .foregroundColor(.secondary)
                    }
                    .accentColor(.black)
                }
            }
        }
    }

    /// Generated Summaries pane (Neo style, collapsible)
    private var neoSummariesPane: some View {
        NBCard(type: .neutral) {
            // Header with expand/collapse
            HStack(spacing: 8) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        if expandedFolders.contains(-2) {
                            expandedFolders.remove(-2)
                        } else {
                            expandedFolders.insert(-2)
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: expandedFolders.contains(-2) ? "chevron.down" : "chevron.right")
                            .font(.caption.bold())
                        Text("Generated Summaries (\(explanations.count))")
                            .font(.headline.weight(.bold))
                    }
                    .foregroundColor(.primary)
                }
                .buttonStyle(.plain)

                Spacer()
            }
        } main: {
            if expandedFolders.contains(-2) {
                VStack(spacing: 0) {
                    ForEach(Array(explanations.enumerated()), id: \.element.id) { index, explanation in
                        ExplanationRow(
                            explanation: explanation,
                            onPlay: { playExplanation(explanation) },
                            onExport: { exportExplanation(explanation) },
                            onDelete: { Task { await deleteExplanation(explanation.id) } }
                        )
                        if index < explanations.count - 1 {
                            Divider()
                                .padding(.vertical, 8)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Classic Content

    private var classicDocumentsContent: some View {
        List {
            // Documents Banner
            Section {
                TabHeroBanner(storageKey: "documents_hero_dismissed", banner: .docs)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            // Compact progress indicator
            if explainerViewModel.isMinimized && (explainerViewModel.isProcessing || explainerViewModel.generatedAudioURL != nil) {
                Section {
                    CompactExplainerIndicator(
                        viewModel: explainerViewModel,
                        onTap: { explainerViewModel.expand() }
                    )
                }
            }

            // Initialization state
            if !isInitialized {
                Section {
                    if let error = initError {
                        errorView(error)
                    } else {
                        initializingView
                    }
                }
            }

            // Empty state
            if isInitialized && folders.isEmpty && documents.isEmpty {
                Section {
                    Text("No documents indexed yet. Tap + to add your first PDF.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                } header: {
                    Text("Document Library")
                }
            }

            // Individual folder sections
            if isInitialized {
                ForEach(folders, id: \.id) { folder in
                    classicFolderSection(folder: folder, documents: documents.filter { $0.folderId == folder.id })
                }

                // Uncategorized section
                let uncategorizedDocs = documents.filter { $0.folderId == nil }
                if !uncategorizedDocs.isEmpty {
                    classicUncategorizedSection(documents: uncategorizedDocs)
                }
            }

            // Generated Summaries (collapsible)
            if !explanations.isEmpty {
                Section {
                    // First row: expand/collapse with count
                    HStack(spacing: 8) {
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                if expandedFolders.contains(-2) {
                                    expandedFolders.remove(-2)
                                } else {
                                    expandedFolders.insert(-2)
                                }
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: expandedFolders.contains(-2) ? "chevron.down" : "chevron.right")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Text("(\(explanations.count) items)")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(.primary)
                            }
                        }
                        .buttonStyle(.plain)

                        Spacer()
                    }

                    // Summaries (when expanded)
                    if expandedFolders.contains(-2) {
                        ForEach(explanations, id: \.id) { explanation in
                            ExplanationRow(
                                explanation: explanation,
                                onPlay: { playExplanation(explanation) },
                                onExport: { exportExplanation(explanation) },
                                onDelete: { Task { await deleteExplanation(explanation.id) } }
                            )
                        }
                    }
                } header: {
                    Text("Generated Summaries")
                }
            }

            // Batch/Single Indexing Progress
            if isBatchIndexing {
                Section {
                    batchIndexingProgressView
                }
            }
            if ragManager.isIndexing && !isBatchIndexing {
                Section {
                    indexingProgressView
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    /// Individual folder section (Classic style)
    @ViewBuilder
    private func classicFolderSection(folder: Folder, documents: [StoredDocument]) -> some View {
        let visibleDocs = Array(documents.prefix(5))
        let extraDocs = Array(documents.dropFirst(5))
        let isListExpanded = expandedFolderDocLists.contains(folder.id)

        Section {
            // Header row with title and buttons
            HStack(spacing: 8) {
                Text("\(folder.name) (\(documents.count))")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.primary)

                Spacer()

                // Chat button (active style)
                Button {
                    startChatWithFolder(folder)
                } label: {
                    HStack(spacing: 2) {
                        Image(systemName: "message.fill")
                        Text("Chat")
                            .fontWeight(.semibold)
                    }
                    .font(.caption)
                }
                .buttonStyle(.borderedProminent)
                .disabled(documents.isEmpty)

                // More menu
                Menu {
                    Button(role: .destructive) {
                        folderToDelete = folder
                        folderToDeleteDocCount = documents.count
                        showDeleteFolderConfirmation = true
                    } label: {
                        Label("Delete Folder", systemImage: "trash")
                    }
                } label: {
                    Text("More")
                        .fontWeight(.semibold)
                        .font(.caption)
                }
                .buttonStyle(.bordered)
            }

            // First 5 documents
            ForEach(visibleDocs, id: \.id) { doc in
                classicDocumentRow(doc: doc)
            }

            // "Show N more" for remaining documents
            if !extraDocs.isEmpty {
                DisclosureGroup(isExpanded: Binding(
                    get: { isListExpanded },
                    set: { newValue in
                        withAnimation {
                            if newValue {
                                expandedFolderDocLists.insert(folder.id)
                            } else {
                                expandedFolderDocLists.remove(folder.id)
                            }
                        }
                    }
                )) {
                    ForEach(extraDocs, id: \.id) { doc in
                        classicDocumentRow(doc: doc)
                    }
                } label: {
                    Text(isListExpanded ? "Hide \(extraDocs.count) files" : "Show \(extraDocs.count) more")
                        .font(.footnote.weight(.semibold))
                        .foregroundColor(.secondary)
                }
                .accentColor(.blue)
            }
        } header: {
            Text(folder.name)
        }
    }

    @ViewBuilder
    private func classicDocumentRow(doc: StoredDocument) -> some View {
        DocumentRow(
            document: doc,
            onDelete: {
                documentToDelete = doc
                showDeleteDocumentConfirmation = true
            },
            onMove: {
                documentToMove = doc
            },
            onStartChat: { startChatWithDocument(doc) },
            onViewPDF: {
                pdfViewerDocument = doc
                pdfViewerPage = nil
                showPDFViewer = true
            },
            onExplain: { Task { await explainDocument(doc) } },
            ragManager: ragManager,
            llmManager: llmManager,
            onSummaryUpdated: { Task { await refreshDocuments() } }
        )
    }

    /// Uncategorized documents section (Classic style)
    @ViewBuilder
    private func classicUncategorizedSection(documents: [StoredDocument]) -> some View {
        let visibleDocs = Array(documents.prefix(5))
        let extraDocs = Array(documents.dropFirst(5))
        let isListExpanded = expandedFolderDocLists.contains(-1)

        Section {
            // Header row with title
            HStack(spacing: 8) {
                Text("Uncategorized (\(documents.count))")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.primary)

                Spacer()
            }

            // First 5 documents
            ForEach(visibleDocs, id: \.id) { doc in
                classicDocumentRow(doc: doc)
            }

            // "Show N more" for remaining documents
            if !extraDocs.isEmpty {
                DisclosureGroup(isExpanded: Binding(
                    get: { isListExpanded },
                    set: { newValue in
                        withAnimation {
                            if newValue {
                                expandedFolderDocLists.insert(-1)
                            } else {
                                expandedFolderDocLists.remove(-1)
                            }
                        }
                    }
                )) {
                    ForEach(extraDocs, id: \.id) { doc in
                        classicDocumentRow(doc: doc)
                    }
                } label: {
                    Text(isListExpanded ? "Hide \(extraDocs.count) files" : "Show \(extraDocs.count) more")
                        .font(.footnote.weight(.semibold))
                        .foregroundColor(.secondary)
                }
                .accentColor(.blue)
            }
        } header: {
            Text("Uncategorized")
        }
    }

    var initializingView: some View {
        VStack(spacing: 16) {
            ProgressView()
                .scaleEffect(1.5)
            Text("Initializing database...")
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(40)
    }

    func errorView(_ message: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 40))
                .foregroundColor(.red)

            Text("Initialization Failed")
                .font(.headline)

            Text(message)
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)

            Button("Retry") {
                Task {
                    await initializeDatabase()
                }
            }
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity)
        .padding(40)
    }

    var statsView: some View {
        VStack(spacing: 12) {
            Text("📊 Database Stats")
                .font(.headline)

            if let stats = stats {
                HStack(spacing: 20) {
                    StatBox(value: "\(stats.documentCount)", label: "Documents")
                    StatBox(value: "\(stats.chunkCount)", label: "Chunks")
                    StatBox(value: "\(formatNumber(stats.totalTokens))", label: "Tokens")
                }

                // Warning if database is corrupted (documents but no chunks)
                if stats.documentCount > 0 && stats.chunkCount == 0 {
                    VStack(spacing: 8) {
                        HStack {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(.orange)
                            Text("Database Corruption Detected")
                                .font(.subheadline)
                                .fontWeight(.semibold)
                                .foregroundColor(.orange)
                        }

                        Text("Documents exist but have no chunks. This usually means indexing failed.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)

                        Button {
                            Task {
                                await clearCorruptedData()
                            }
                        } label: {
                            Label("Clear Corrupted Data", systemImage: "trash")
                                .font(.caption)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Color.orange)
                                .foregroundColor(.white)
                                .cornerRadius(8)
                        }
                    }
                    //.padding(.top, 8)
                }
            } else {
                ProgressView()
            }
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
        .padding(.horizontal)
    }

    var searchView: some View {
        VStack(spacing: 12) {
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)

                TextField("Search across all documents...", text: $searchQuery)
                    .textFieldStyle(.plain)
                    .onSubmit {
                        Task {
                            await performSearch()
                        }
                    }

                if !searchQuery.isEmpty {
                    Button {
                        searchQuery = ""
                        searchResults = []
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                    }
                }
            }
            .padding()
            .background(Color(.systemGray6))
            .cornerRadius(8)

            if isSearching {
                ProgressView("Searching...")
                    .font(.caption)
            } else if !searchResults.isEmpty {
                searchResultsView
            }
        }
        .padding()
        .background(Color(.systemGray5))
        .cornerRadius(12)
        .padding(.horizontal)
    }

    var searchResultsView: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Results (\(searchResults.count))")
                .font(.subheadline)
                .fontWeight(.semibold)

            ForEach(Array(searchResults.enumerated()), id: \.offset) { entry in
                SearchResultRow(
                    index: entry.offset,
                    result: entry.element,
                    onViewPDF: { doc, page in
                        pdfViewerDocument = doc
                        pdfViewerPage = page
                        showPDFViewer = true
                    }
                )
            }
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(8)
    }

    private struct SearchResultRow: View {
        let index: Int
        let result: SearchResult
        let onViewPDF: (StoredDocument, Int?) -> Void

        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("\(index + 1).")
                        .fontWeight(.bold)
                        .foregroundColor(.blue)

                    Text(result.document.filename)
                        .font(.subheadline)
                        .fontWeight(.medium)

                    Spacer()

                    // View PDF button
                    if let page = result.chunk.pageStart {
                        Button {
                            onViewPDF(result.document, Int(page))
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "doc.text.magnifyingglass")
                                Text("Page \(page)")
                            }
                            .font(.caption)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.blue.opacity(0.1))
                            .foregroundColor(.blue)
                            .cornerRadius(8)
                        }
                    }

                    Text(String(format: "%.0f%%", result.similarity * 100))
                        .font(.caption)
                        .foregroundColor(.green)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.green.opacity(0.1))
                        .cornerRadius(8)
                }

                Text(result.chunk.text)
                    .font(.caption)
                    .foregroundColor(.primary)
                    .lineLimit(4)
                    .padding(8)
                    .background(Color(.systemGray6))
                    .cornerRadius(4)
            }
            .padding()
            .background(Color.white.opacity(0.05))
            .cornerRadius(8)
        }
    }

    var indexingProgressView: some View {
        IndexingProgressCard(
            title: "Indexing Document...",
            progress: ragManager.indexingProgress,
            status: ragManager.indexingStatus,
            accentColor: styleManager.currentNeoColor.theme.main,
            isNeoBrutalism: styleManager.isNeo,
            neoBackground: styleManager.neoBackground
        )
        .padding(.horizontal)
    }

    var batchIndexingProgressView: some View {
        BatchIndexingProgressCard(
            current: batchIndexingCurrent,
            total: batchIndexingTotal,
            currentFile: batchIndexingCurrentFile,
            ragManager: ragManager,
            accentColor: styleManager.currentNeoColor.theme.main,
            isNeoBrutalism: styleManager.isNeo,
            neoBackground: styleManager.neoBackground
        )
        .padding(.horizontal)
    }

    var documentsListView: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("📚 Indexed Documents")
                .font(.headline)

            if documents.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 40))
                        .foregroundColor(.secondary)

                    Text("No documents indexed yet")
                        .font(.subheadline)
                        .foregroundColor(.secondary)

                    Text("Tap + to add your first PDF")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(20)
            } else {
                ForEach(documents, id: \.id) { doc in
                    DocumentRow(
                        document: doc,
                        onDelete: {
                            documentToDelete = doc
                            showDeleteDocumentConfirmation = true
                        },
                        onStartChat: {
                            startChatWithDocument(doc)
                        },
                        onViewPDF: {
                            pdfViewerDocument = doc
                            pdfViewerPage = nil
                            showPDFViewer = true
                        },
                        onExplain: {
                            Task {
                                await explainDocument(doc)
                            }
                        },
                        ragManager: ragManager,
                        llmManager: llmManager,
                        onSummaryUpdated: {
                            Task {
                                await refreshDocuments()
                            }
                        }
                    )
                }
            }
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
        .padding(.horizontal)
    }

    // MARK: - Actions

    func initializeDatabase() async {
        initError = nil

        do {
            try await ragManager.initialize()

            // Load stats, folders, documents, and explanations
            let loadedStats = try await ragManager.getStats()
            let loadedFolders = try await ragManager.getAllFolders()
            let loadedDocs = try await ragManager.getAllDocuments()
            let loadedExplanations = try await ragManager.getAllExplanations()

            await MainActor.run {
                stats = loadedStats
                folders = loadedFolders
                documents = loadedDocs
                explanations = loadedExplanations
                isInitialized = true
            }

            print("✅ [DocumentLibrary] Database initialized")
            print("   Folders: \(loadedFolders.count)")
            print("   Documents: \(loadedDocs.count)")
            print("   Explanations: \(loadedExplanations.count)")
            print("   Chunks: \(loadedStats.chunkCount)")

        } catch {
            await MainActor.run {
                initError = error.localizedDescription
            }
            print("❌ [DocumentLibrary] Initialization failed: \(error)")
        }
    }

    func handleDocumentSelected(urls: [URL]) {
        selectedPDF = urls.first

        Task {
            print("📂 [DocumentLibrary] handleDocumentSelected called with \(urls.count) files")
            print("   Selected folder ID: \(selectedFolderForUpload?.description ?? "nil (uncategorized)")")

            await MainActor.run {
                isBatchIndexing = true
                batchIndexingTotal = urls.count
                batchIndexingCurrent = 0
            }

            for (index, url) in urls.enumerated() {
                do {
                    await MainActor.run {
                        batchIndexingCurrent = index + 1
                        batchIndexingCurrentFile = url.lastPathComponent
                    }

                    print("📥 [DocumentLibrary] Indexing \(index + 1)/\(urls.count): \(url.lastPathComponent)")

                    // Use ragManager's indexing with progress (includes summarization)
                    let docId = try await ragManager.indexDocument(url: url, llmManager: llmManager, folderId: selectedFolderForUpload)

                    print("✅ [DocumentLibrary] Document indexed: \(docId)")

                } catch {
                    print("❌ [DocumentLibrary] Failed to index \(url.lastPathComponent): \(error)")
                    await MainActor.run {
                        initError = "Failed to index \(url.lastPathComponent): \(error.localizedDescription)"
                    }
                }
            }

            // Reload documents, folders and stats after all indexing
            do {
                let loadedStats = try await ragManager.getStats()
                let loadedFolders = try await ragManager.getAllFolders()
                let loadedDocs = try await ragManager.getAllDocuments()

                await MainActor.run {
                    stats = loadedStats
                    folders = loadedFolders
                    documents = loadedDocs
                    isBatchIndexing = false
                    selectedFolderForUpload = nil  // Reset folder selection
                }

                print("✅ [DocumentLibrary] Batch indexing complete: \(urls.count) documents")
            } catch {
                await MainActor.run {
                    initError = "Failed to reload documents: \(error.localizedDescription)"
                    isBatchIndexing = false
                    selectedFolderForUpload = nil
                }
            }
        }
    }

    func performSearch() async {
        guard !searchQuery.isEmpty else {
            await MainActor.run {
                searchResults = []
            }
            return
        }

        await MainActor.run {
            isSearching = true
        }

        do {
            let results = try await ragManager.search(query: searchQuery, topK: 5)

            await MainActor.run {
                searchResults = results
                isSearching = false
            }

            print("🔍 [DocumentLibrary] Search completed: \(results.count) results")

        } catch {
            print("❌ [DocumentLibrary] Search failed: \(error)")
            await MainActor.run {
                isSearching = false
                initError = "Search failed: \(error.localizedDescription)"
            }
        }
    }

    func refreshDocuments() async {
        do {
            print("🔄 [DocumentLibrary] Refreshing documents...")
            let loadedStats = try await ragManager.getStats()
            let loadedDocs = try await ragManager.getAllDocuments()
            let loadedExplanations = try await ragManager.getAllExplanations()

            await MainActor.run {
                stats = loadedStats
                documents = loadedDocs
                explanations = loadedExplanations
            }

            print("✅ [DocumentLibrary] Documents refreshed (\(loadedDocs.count) total, \(loadedExplanations.count) explanations)")
        } catch {
            print("❌ [DocumentLibrary] Refresh failed: \(error)")
        }
    }

    func deleteDocument(_ id: Int64) async {
        do {
            print("🗑️ [DocumentLibrary] Deleting document ID: \(id)")
            print("   Current documents count: \(documents.count)")

            try await ragManager.deleteDocument(id: id)

            // Reload
            print("   Reloading documents and stats...")
            let loadedStats = try await ragManager.getStats()
            let loadedDocs = try await ragManager.getAllDocuments()

            print("   Loaded \(loadedDocs.count) documents after delete")
            print("   Document IDs: \(loadedDocs.map { $0.id })")

            await MainActor.run {
                stats = loadedStats
                documents = loadedDocs
                print("   UI updated with \(documents.count) documents")
            }

            print("✅ [DocumentLibrary] Document deleted, stats reloaded")

        } catch {
            print("❌ [DocumentLibrary] Delete failed: \(error)")
            await MainActor.run {
                initError = "Delete failed: \(error.localizedDescription)"
            }
        }
    }

    func clearCorruptedData() async {
        do {
            print("🧹 [DocumentLibrary] Clearing corrupted data...")

            try await ragManager.clearOrphanedDocuments()

            // Reload stats and documents
            let loadedStats = try await ragManager.getStats()
            let loadedDocs = try await ragManager.getAllDocuments()

            await MainActor.run {
                stats = loadedStats
                documents = loadedDocs
            }

            print("✅ [DocumentLibrary] Corrupted data cleared, database cleaned")

        } catch {
            print("❌ [DocumentLibrary] Clear failed: \(error)")
            await MainActor.run {
                initError = "Clear failed: \(error.localizedDescription)"
            }
        }
    }

    func createNewFolder() async {
        guard !newFolderName.isEmpty else { return }

        do {
            print("📁 [DocumentLibrary] Creating folder: \(newFolderName)")
            _ = try await ragManager.createFolder(name: newFolderName, color: "#4A90E2", icon: "folder.fill")

            // Reload folders
            let loadedFolders = try await ragManager.getAllFolders()
            await MainActor.run {
                folders = loadedFolders
                newFolderName = ""
            }

            print("✅ [DocumentLibrary] Folder created")
        } catch {
            print("❌ [DocumentLibrary] Failed to create folder: \(error)")
            await MainActor.run {
                initError = "Failed to create folder: \(error.localizedDescription)"
                newFolderName = ""
            }
        }
    }

    func deleteFolder(_ folderId: Int64) async {
        // Find the folder and count documents from local state
        guard let folder = folders.first(where: { $0.id == folderId }) else {
            print("❌ [DocumentLibrary] Folder not found: \(folderId)")
            return
        }

        // Use local documents array - already loaded and accurate
        let docCount = documents.filter { $0.folderId == folderId }.count
        print("📁 [DocumentLibrary] Folder '\(folder.name)' has \(docCount) documents")

        await MainActor.run {
            folderToDelete = folder
            folderToDeleteDocCount = docCount
            showDeleteFolderConfirmation = true
        }
    }

    func performDeleteFolder(_ folderId: Int64, withDocuments: Bool) async {
        do {
            print("🗑️ [DocumentLibrary] Deleting folder ID: \(folderId), withDocuments: \(withDocuments)")

            if withDocuments {
                try await ragManager.deleteFolderWithDocuments(id: folderId)
            } else {
                try await ragManager.deleteFolder(id: folderId)
            }

            // Reload folders and documents
            let loadedFolders = try await ragManager.getAllFolders()
            let loadedDocs = try await ragManager.getAllDocuments()
            let loadedStats = try await ragManager.getStats()

            await MainActor.run {
                folders = loadedFolders
                documents = loadedDocs
                stats = loadedStats
                folderToDelete = nil
                folderToDeleteDocCount = 0
            }

            print("✅ [DocumentLibrary] Folder deleted")
        } catch {
            print("❌ [DocumentLibrary] Delete folder failed: \(error)")
            await MainActor.run {
                initError = "Delete folder failed: \(error.localizedDescription)"
                folderToDelete = nil
                folderToDeleteDocCount = 0
            }
        }
    }

    func moveDocument(_ documentId: Int64, to folderId: Int64?) async {
        do {
            print("📂 [DocumentLibrary] Moving document \(documentId) to folder \(folderId?.description ?? "uncategorized")")
            try await ragManager.moveDocumentToFolder(documentId: documentId, folderId: folderId, llmManager: llmManager)

            // Reload folders and documents
            let loadedFolders = try await ragManager.getAllFolders()
            let loadedDocs = try await ragManager.getAllDocuments()

            await MainActor.run {
                folders = loadedFolders
                documents = loadedDocs
            }

            print("✅ [DocumentLibrary] Document moved")
        } catch {
            print("❌ [DocumentLibrary] Move document failed: \(error)")
            await MainActor.run {
                initError = "Move document failed: \(error.localizedDescription)"
            }
        }
    }

    func formatNumber(_ num: Int) -> String {
        if num >= 1000 {
            return String(format: "%.1fk", Double(num) / 1000.0)
        }
        return "\(num)"
    }

    // MARK: - Chat Context Functions

    func startChatWithDocument(_ document: StoredDocument) {
        print("💬 [DocumentLibrary] Starting chat with document: \(document.filename)")

        // Set chat context to this document
        activeContext = .document(
            id: document.id,
            title: document.title,
            summary: document.summary
        )

        // Trigger chat initialization
        shouldInitializeChat = true

        // Switch to chat - use callback if available (for drawer mode), otherwise use binding
        if let onNavigateToChat {
            onNavigateToChat()
        } else {
            selectedAppTab = .chat
        }

        print("   Context set to document: \(document.title ?? document.filename)")
    }

    func startChatWithFolder(_ folder: Folder) {
        print("💬 [DocumentLibrary] Starting chat with folder: \(folder.name)")

        // Set chat context to this folder
        activeContext = .folder(
            id: folder.id,
            name: folder.name,
            summary: folder.summary
        )

        // Trigger chat initialization
        shouldInitializeChat = true

        // Switch to chat - use callback if available (for drawer mode), otherwise use binding
        if let onNavigateToChat {
            onNavigateToChat()
        } else {
            selectedAppTab = .chat
        }

        print("   Context set to folder: \(folder.name)")
    }

    func explainDocument(_ document: StoredDocument) async {
        print("🎙️ [DocumentLibrary] Starting PDF explanation for: \(document.filename)")

        // Get LlamaContext from shared LlamaLLMManager for fallback when Foundation Models unavailable
        // The model is lazy-loaded, so we need to ensure it's loaded first
        var llamaContext: LlamaContext? = nil
        if let manager = LlamaLLMManager.shared {
            // Try to load model if not already loaded
            if await MainActor.run(body: { manager.context }) == nil {
                print("🔄 [DocumentLibrary] Loading LLM model for PDF Explainer...")
                do {
                    try await manager.loadModel()
                } catch {
                    print("⚠️ [DocumentLibrary] Failed to load LLM model: \(error)")
                }
            }
            llamaContext = await MainActor.run { manager.context }
        }
        print("🔍 [DocumentLibrary] LlamaLLMManager.shared: \(LlamaLLMManager.shared != nil ? "exists" : "nil")")
        print("🔍 [DocumentLibrary] llamaContext: \(llamaContext != nil ? "exists" : "nil")")

        await explainerViewModel.explainDocument(
            document,
            voiceManager: voiceManager,
            ttsSettings: ttsSettings,
            ragManager: ragManager,
            llamaContext: llamaContext
        )

        // Refresh explanations list after generation
        await refreshDocuments()
    }

    func playGeneratedAudio() {
        guard let audioURL = explainerViewModel.generatedAudioURL else {
            print("❌ [DocumentLibrary] No audio to play")
            return
        }

        do {
            // Stop any currently playing audio
            audioPlayer?.stop()

            // Create and play new audio
            audioPlayer = try AVAudioPlayer(contentsOf: audioURL)
            audioPlayer?.play()
            print("🔊 [DocumentLibrary] Playing generated audio: \(audioURL.lastPathComponent)")
        } catch {
            print("❌ [DocumentLibrary] Failed to play audio: \(error)")
        }
    }

    func playExplanation(_ explanation: StoredExplanation) {
        let audioURL = URL(fileURLWithPath: explanation.audioFilePath)

        do {
            // Stop any currently playing audio
            audioPlayer?.stop()

            // Create and play audio
            audioPlayer = try AVAudioPlayer(contentsOf: audioURL)
            audioPlayer?.play()
            print("🔊 [DocumentLibrary] Playing explanation: \(explanation.documentName)")
        } catch {
            print("❌ [DocumentLibrary] Failed to play explanation audio: \(error)")
        }
    }

    func exportExplanation(_ explanation: StoredExplanation) {
        let audioURL = URL(fileURLWithPath: explanation.audioFilePath)
        audioToShare = audioURL
    }

    func deleteExplanation(_ id: Int64) async {
        do {
            print("🗑️ [DocumentLibrary] Deleting explanation ID: \(id)")

            // Delete audio file first
            if let explanation = explanations.first(where: { $0.id == id }) {
                let audioURL = URL(fileURLWithPath: explanation.audioFilePath)
                try? FileManager.default.removeItem(at: audioURL)
                print("   Deleted audio file: \(audioURL.lastPathComponent)")
            }

            // Delete from database
            try await ragManager.deleteExplanation(id: id)

            // Refresh list
            await refreshDocuments()

            print("✅ [DocumentLibrary] Explanation deleted")
        } catch {
            print("❌ [DocumentLibrary] Failed to delete explanation: \(error)")
        }
    }
}

// MARK: - Progress Card Components

@available(iOS 26.0, *)
private struct IndexingProgressCard: View {
    let title: String
    let progress: Double
    let status: String
    let accentColor: Color
    let isNeoBrutalism: Bool
    let neoBackground: Color

    var body: some View {
        VStack(spacing: 12) {
            Text(title)
                .font(isNeoBrutalism ? .headline.weight(.black) : .headline)

            ProgressView(value: progress, total: 1.0)
                .progressViewStyle(LinearProgressViewStyle(tint: isNeoBrutalism ? accentColor : .blue))
                .scaleEffect(isNeoBrutalism ? 1.5 : 1.0)
                .padding(.vertical, isNeoBrutalism ? 8 : 0)

            Text(status)
                .font(isNeoBrutalism ? .caption.bold() : .caption)
                .foregroundColor(.secondary)

            Text(String(format: "%.0f%%", progress * 100))
                .font(isNeoBrutalism ? .title2.weight(.black) : .caption)
                .monospacedDigit()
        }
        .padding()
        .background(isNeoBrutalism ? neoBackground : Color(.systemGray6))
        .cornerRadius(isNeoBrutalism ? 0 : 12)
        .overlay(
            isNeoBrutalism ? Rectangle().stroke(Color.black, lineWidth: 2) : nil
        )
    }
}

@available(iOS 26.0, *)
private struct BatchIndexingProgressCard: View {
    let current: Int
    let total: Int
    let currentFile: String
    let ragManager: RAGManager
    let accentColor: Color
    let isNeoBrutalism: Bool
    let neoBackground: Color

    var body: some View {
        VStack(spacing: 12) {
            Text("Batch Indexing (\(current)/\(total))")
                .font(isNeoBrutalism ? .headline.weight(.black) : .headline)

            ProgressView(value: Double(current), total: Double(total))
                .progressViewStyle(LinearProgressViewStyle(tint: isNeoBrutalism ? .black : .blue))
                .scaleEffect(isNeoBrutalism ? 1.2 : 1.0)

            if !currentFile.isEmpty {
                HStack {
                    Image(systemName: "doc.fill")
                        .foregroundColor(isNeoBrutalism ? accentColor : .blue)
                    Text(currentFile)
                        .font(isNeoBrutalism ? .subheadline.bold() : .subheadline)
                        .lineLimit(1)
                    Spacer()
                }
            }

            if ragManager.isIndexing {
                VStack(spacing: 4) {
                    ProgressView(value: ragManager.indexingProgress, total: 1.0)
                        .progressViewStyle(LinearProgressViewStyle(tint: isNeoBrutalism ? accentColor : .blue))
                        .scaleEffect(isNeoBrutalism ? 1.2 : 0.8)

                    Text(ragManager.indexingStatus)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }

            Text("Document \(current) of \(total)")
                .font(isNeoBrutalism ? .caption.bold() : .caption)
                .foregroundColor(.secondary)

            if isNeoBrutalism {
                Text(String(format: "%.0f%%", (Double(current)/Double(total)) * 100))
                    .font(.title2.weight(.black))
            }
        }
        .padding()
        .background(isNeoBrutalism ? neoBackground : Color(.systemGray6))
        .cornerRadius(isNeoBrutalism ? 0 : 12)
        .overlay(
            isNeoBrutalism ? Rectangle().stroke(Color.black, lineWidth: 2) : nil
        )
    }
}

