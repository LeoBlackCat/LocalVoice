//
//  PersonaLibraryView.swift
//  PersonaBuilder Integration
//
//  Library view for browsing and managing personas
//

import SwiftUI
import UniformTypeIdentifiers
import NeoBrutalism

@available(iOS 26.0, *)
struct PersonaLibraryView: View {
    @Binding var activeContext: ChatContext
    @Binding var shouldInitializeChat: Bool
    var onHamburgerTap: (() -> Void)? = nil  // Optional hamburger action

    // Navigation support - use closures to handle optional navigation
    var onPersonaSelected: (() -> Void)?

    @State private var personas: [StoredPersona] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var showingError = false

    // Import progress
    @State private var isImporting = false
    @State private var importProgress: Double = 0.0
    @State private var importStatus: String = ""

    // Import type selection (new flow)
    @State private var showingImportTypeSelection = false
    @State private var showingBookImport = false
    @State private var showingFileImporter = false  // Combined file importer
    @State private var fileImporterMode: FileImporterMode = .socialMedia  // Which mode

    enum FileImporterMode {
        case socialMedia
        case localVoicePackage

        var allowedContentTypes: [UTType] {
            switch self {
            case .socialMedia:
                return [.zip, .plainText, .text]
            case .localVoicePackage:
                return [UTType.localVoicePackage]
            }
        }
    }

    // Participant selection (two-step import for social media)
    @State private var isScanning = false
    @State private var scanningStatus: String = ""
    @State private var showingParticipantSelection = false
    @State private var pendingImportURL: URL?
    @State private var pendingDetection: FormatDetector.DetectionResult?
    @State private var detectedParticipants: [Colocutor] = []

    // Rename dialog
    @State private var showingRenameDialog = false
    @State private var personaToRename: StoredPersona?
    @State private var renameText: String = ""

    // Export state
    @State private var isExporting = false
    @State private var exportProgress: Double = 0.0
    @State private var exportStatus: String = ""
    @State private var exportedPackageURL: URL?
    @State private var showingExportSheet = false

    // Type mismatch navigation
    @State private var showingTypeMismatchAlert = false
    @State private var pendingVoiceImportURL: URL?

    @EnvironmentObject var styleManager: StyleManager
    private let personaManager = PersonaManager.shared

    var body: some View {
        mainContentWithRenameDialog
            .modifier(FileImporterModifier(
                showingFileImporter: $showingFileImporter,
                fileImporterMode: fileImporterMode,
                handleImport: handleImport
            ))
            .modifier(SheetsModifier(
                showingExportSheet: $showingExportSheet,
                exportedPackageURL: exportedPackageURL,
                showingParticipantSelection: $showingParticipantSelection,
                detectedParticipants: detectedParticipants,
                styleManager: styleManager,
                onParticipantSelect: { participant in
                    showingParticipantSelection = false
                    importWithParticipant(participant)
                },
                onParticipantCancel: {
                    showingParticipantSelection = false
                    cleanupPendingImport()
                },
                showingBookImport: $showingBookImport,
                onBookImport: { config in
                    showingBookImport = false
                    handleBookImport(config)
                },
                onBookCancel: {
                    showingBookImport = false
                }
            ))
            .modifier(AlertsModifier(
                showingError: $showingError,
                errorMessage: errorMessage,
                showingTypeMismatchAlert: $showingTypeMismatchAlert,
                pendingVoiceImportURL: $pendingVoiceImportURL
            ))
            .onReceive(NotificationCenter.default.publisher(for: .triggerImportInTab)) { notification in
                if let userInfo = notification.userInfo,
                   let url = userInfo["url"] as? URL,
                   let targetTab = userInfo["targetTab"] as? AppTab,
                   targetTab == .personas {
                    Task {
                        await handleLocalVoicePackageImport(url: url)
                    }
                }
            }
            .overlay { progressOverlayContent }
            .task {
                await loadPersonas()
            }
    }

    // MARK: - Body Subviews

    @ViewBuilder
    private var mainContentWithRenameDialog: some View {
        if styleManager.isNeo {
            neoBrutalismContent
                .sheet(isPresented: $showingRenameDialog) {
                    renameSheetContent
                }
        } else {
            classicContent
                .alert("Rename Persona", isPresented: $showingRenameDialog) {
                    renameAlert
                } message: {
                    Text("Enter a new name for this persona")
                }
        }
    }

    @ViewBuilder
    private var progressOverlayContent: some View {
        if showingImportTypeSelection {
            ImportTypeSelectionView(
                onSelectSocialMedia: {
                    showingImportTypeSelection = false
                    fileImporterMode = .socialMedia
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        showingFileImporter = true
                    }
                },
                onSelectBook: {
                    showingImportTypeSelection = false
                    showingBookImport = true
                },
                onSelectLocalVoicePackage: {
                    showingImportTypeSelection = false
                    fileImporterMode = .localVoicePackage
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        showingFileImporter = true
                    }
                },
                onCancel: {
                    showingImportTypeSelection = false
                }
            )
            .environmentObject(styleManager)
        } else if isScanning {
            scanningOverlay
        } else if isImporting {
            importProgressOverlay
        } else if isExporting {
            exportProgressOverlay
        }
    }

    // MARK: - Rename Dialog

    @ViewBuilder
    private var renameAlert: some View {
        TextField("Persona name", text: $renameText)
        Button("Cancel", role: .cancel) {
            showingRenameDialog = false
            personaToRename = nil
        }
        Button("Rename") {
            performRename()
        }
        .disabled(renameText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    private var renameSheetContent: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("Enter a new name for this persona")
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                TextField("Persona name", text: $renameText)
                    .padding(12)
                    .background(styleManager.inputBackground)
                    .border(Color.black, width: 2)
                    .textInputAutocapitalization(.words)

                Spacer()
            }
            .padding()
            .background(styleManager.currentNeoColor.theme.background)
            .navigationTitle("Rename Persona")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        showingRenameDialog = false
                        personaToRename = nil
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Rename") {
                        performRename()
                    }
                    .fontWeight(.bold)
                    .disabled(renameText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .presentationDetents([.height(200)])
    }

    private func performRename() {
        guard let persona = personaToRename else { return }
        let newName = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !newName.isEmpty else { return }

        Task {
            do {
                try await personaManager.renamePersona(id: persona.id, newName: newName)
                await loadPersonas()
            } catch {
                print("❌ [PersonaLibraryView] Rename failed: \(error)")
                errorMessage = "Failed to rename persona"
                showingError = true
            }
        }

        showingRenameDialog = false
        personaToRename = nil
    }

    // MARK: - Style-Specific Content

    private var classicContent: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView("Loading personas...")
                } else if personas.isEmpty {
                    emptyStateView
                } else {
                    personaListWithBanner
                }
            }
            .navigationTitle("Personas")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                // No hamburger here - DrawerNavigationView provides it in classic mode
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showingImportTypeSelection = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .buttonStyle(.glass)
                    .disabled(isImporting)
                }
            }
        }
    }

    private var neoBrutalismContent: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView("Loading personas...")
                } else if personas.isEmpty {
                    emptyStateView
                } else {
                    personaListWithBanner
                }
            }
            .navigationTitle("Personas")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                if let onHamburgerTap {
                    ToolbarItem(placement: .navigationBarLeading) {
                        NeoHamburgerButton(action: onHamburgerTap)
                            .buttonStyle(.glass)
                    }
                }

                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showingImportTypeSelection = true
                    } label: {
                        Image(systemName: "plus")
                            .neoToolbarStyle()
                    }
                    .buttonStyle(.glass)
                    .disabled(isImporting)
                }
            }
        }
    }

    // MARK: - Subviews

    private var emptyStateView: some View {
        VStack(spacing: 24) {
            Spacer()

            // Persona banner image
            Image(FeatureBanner.persona.imageName)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(maxWidth: 200, maxHeight: 200)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .shadow(color: .black.opacity(0.1), radius: 8, x: 0, y: 4)

            // Persona banner text
            Text(FeatureBanner.persona.text)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            // Import action button
            Button {
                showingImportTypeSelection = true
            } label: {
                Text(styleManager.styledText("Import Persona"))
                    .fontWeight(.semibold)
            }
            .styledButton()

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var personaListWithBanner: some View {
        ScrollView {
            VStack(spacing: 16) {
                // Persona Banner
                TabHeroBanner(storageKey: "personas_hero_dismissed", banner: .persona)

                // Persona List
                VStack(spacing: 12) {
                    ForEach(personas) { persona in
                        PersonaRowCard(
                            persona: persona,
                            onSelect: { selectPersona(persona) },
                            onRename: {
                                personaToRename = persona
                                renameText = persona.displayName
                                showingRenameDialog = true
                            },
                            onExport: { exportPersona(persona) },
                            onDelete: {
                                if let index = personas.firstIndex(where: { $0.id == persona.id }) {
                                    deletePersonas(at: IndexSet(integer: index))
                                }
                            }
                        )
                    }
                }

                // Scanning overlay
                if isScanning {
                    scanningOverlay
                }

                // Import progress overlay
                if isImporting {
                    importProgressOverlay
                }

                // Export progress overlay
                if isExporting {
                    exportProgressOverlay
                }
            }
            .padding()
        }
        .background(styleManager.heroBannerBackground)
    }

    // Persona Row Card (styled for both themes)
    private struct PersonaRowCard: View {
        let persona: StoredPersona
        let onSelect: () -> Void
        let onRename: () -> Void
        let onExport: () -> Void
        let onDelete: () -> Void

        @EnvironmentObject var styleManager: StyleManager

        var body: some View {
            HStack(spacing: 12) {
                // Avatar
                Image(systemName: "person.circle.fill")
                    .font(.system(size: 40))
                    .foregroundColor(styleManager.iconTint)

                VStack(alignment: .leading, spacing: 4) {
                    Text(persona.displayName)
                        .font(styleManager.bodyBoldFont)
                        .fontWeight(styleManager.boldWeight)
                        .foregroundColor(.primary)

                    Text("\(persona.messageCount) messages")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                // Chat button (active style)
                Button {
                    onSelect()
                } label: {
                    HStack(spacing: 2) {
                        Image(systemName: "message.fill")
                        Text(styleManager.styledText("Chat"))
                            .fontWeight(styleManager.boldWeight)
                    }
                    .font(styleManager.buttonCaptionFont)
                }
                .styledButton()

                // More menu
                Menu {
                    Button {
                        onRename()
                    } label: {
                        Label("Rename", systemImage: "pencil")
                    }

                    Button {
                        onExport()
                    } label: {
                        Label("Export", systemImage: "square.and.arrow.up")
                    }

                    Divider()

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
            .padding()
            .background(styleManager.inputBackground)
            .styledContainer()
            .contextMenu {
                Button {
                    onRename()
                } label: {
                    Label("Rename", systemImage: "pencil")
                }

                Button {
                    onExport()
                } label: {
                    Label("Export", systemImage: "square.and.arrow.up")
                }

                Divider()

                Button(role: .destructive) {
                    onDelete()
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
        }
    }

    private var personaListView: some View {
        List {
            ForEach(personas) { persona in
                PersonaRow(persona: persona) {
                    selectPersona(persona)
                }
                .contextMenu {
                    Button {
                        personaToRename = persona
                        renameText = persona.displayName
                        showingRenameDialog = true
                    } label: {
                        Label("Rename", systemImage: "pencil")
                    }

                    Button {
                        exportPersona(persona)
                    } label: {
                        Label("Export", systemImage: "square.and.arrow.up")
                    }

                    Divider()

                    Button(role: .destructive) {
                        if let index = personas.firstIndex(where: { $0.id == persona.id }) {
                            deletePersonas(at: IndexSet(integer: index))
                        }
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
            }
            .onDelete { indexSet in
                deletePersonas(at: indexSet)
            }

            // Import link footer
            Section {
                Button {
                    showingImportTypeSelection = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "square.and.arrow.down")
                            .font(.caption)
                        Text(styleManager.styledText("Import persona"))
                        Text(styleManager.styledText("from file or .localvoice"))
                            .foregroundColor(.secondary)
                    }
                    .font(.caption)
                    .foregroundColor(.accentColor)
                }
                .buttonStyle(.plain)
                .listRowBackground(Color.clear)
            }
        }
        .refreshable {
            await loadPersonas()
        }
    }

    private var scanningOverlay: some View {
        ZStack {
            Color.black.opacity(0.4)
                .ignoresSafeArea()

            VStack(spacing: 20) {
                ProgressView()
                    .scaleEffect(1.5)

                Text(scanningStatus)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(30)
            .background(.regularMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
    }

    private var importProgressOverlay: some View {
        ZStack {
            Color.black.opacity(0.4)
                .ignoresSafeArea()

            VStack(spacing: 20) {
                ProgressView(value: importProgress, total: 1.0)
                    .progressViewStyle(.linear)
                    .frame(width: 200)

                Text(importStatus)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Text("\(Int(importProgress * 100))%")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .padding(30)
            .background(.regularMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
    }

    private var exportProgressOverlay: some View {
        ZStack {
            Color.black.opacity(0.4)
                .ignoresSafeArea()

            VStack(spacing: 20) {
                ProgressView(value: exportProgress, total: 1.0)
                    .progressViewStyle(.linear)
                    .frame(width: 200)

                Text(exportStatus)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Text("\(Int(exportProgress * 100))%")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .padding(30)
            .background(.regularMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
    }

    // MARK: - Actions

    private func selectPersona(_ persona: StoredPersona) {
        // Set persona context - the chat view will detect this and use PersonaLLMManager
        activeContext = .persona(
            id: persona.id,
            name: persona.displayName,
            bio: persona.bio
        )
        shouldInitializeChat = true

        // Navigate to chat view using closure callback
        onPersonaSelected?()
    }

    private func deletePersonas(at indexSet: IndexSet) {
        Task {
            for index in indexSet {
                let persona = personas[index]
                do {
                    try await personaManager.deletePersona(id: persona.id)
                } catch {
                    print("❌ [PersonaLibraryView] Delete failed: \(error)")
                    errorMessage = "Failed to delete persona"
                    showingError = true
                }
            }
            await loadPersonas()
        }
    }

    private func loadPersonas() async {
        isLoading = true
        do {
            try await personaManager.loadPersonas()
            personas = personaManager.personas
        } catch {
            print("❌ [PersonaLibraryView] Load failed: \(error)")
            errorMessage = "Failed to load personas"
            showingError = true
        }
        isLoading = false
    }

    // MARK: - Export

    private func exportPersona(_ persona: StoredPersona) {
        isExporting = true
        exportProgress = 0.0
        exportStatus = "Preparing export..."

        Task {
            do {
                let packageURL = try await personaManager.exportPersona(id: persona.id) { progress, status in
                    Task { @MainActor in
                        exportProgress = progress
                        exportStatus = status
                    }
                }

                await MainActor.run {
                    isExporting = false
                    exportedPackageURL = packageURL
                    showingExportSheet = true
                }
            } catch {
                print("❌ [PersonaLibraryView] Export failed: \(error)")
                await MainActor.run {
                    isExporting = false
                    errorMessage = "Export failed"
                    showingError = true
                }
            }
        }
    }

    // MARK: - Import

    private func handleImport(result: Result<[URL], Error>) {
        Task {
            do {
                let urls = try result.get()
                guard let url = urls.first else { return }

                // Check if this is a .localvoice package
                if url.pathExtension.lowercased() == "localvoice" {
                    await handleLocalVoicePackageImport(url: url)
                    return
                }

                // Start accessing security-scoped resource
                let gotAccess = url.startAccessingSecurityScopedResource()

                // Store URL for later (don't stop access until import is complete)
                pendingImportURL = url

                // Show scanning overlay
                isScanning = true
                scanningStatus = "Extracting and scanning..."

                // CRITICAL: Yield to let SwiftUI render the overlay before heavy work
                await Task.yield()
                try? await Task.sleep(nanoseconds: 50_000_000) // 50ms to ensure UI updates

                // Monitor scanning status from PersonaManager
                let statusTask = Task {
                    while isScanning {
                        await MainActor.run {
                            if !personaManager.importStatus.isEmpty {
                                scanningStatus = personaManager.importStatus
                            }
                        }
                        try? await Task.sleep(nanoseconds: 100_000_000) // 0.1s
                    }
                }

                // Step 1: Detect format and list participants (includes ZIP extraction)
                let (detection, participants) = try await personaManager.detectAndListParticipants(from: url)

                // Stop scanning overlay
                isScanning = false
                statusTask.cancel()

                if participants.isEmpty {
                    // Book or single-person export → import directly
                    if gotAccess {
                        defer { url.stopAccessingSecurityScopedResource() }
                    }
                    await performImport(from: url, detection: detection, participant: nil)
                } else if participants.count == 1 {
                    // Only one participant → import directly
                    if gotAccess {
                        defer { url.stopAccessingSecurityScopedResource() }
                    }
                    await performImport(from: url, detection: detection, participant: participants.first)
                } else {
                    // Multiple participants → show selection sheet
                    pendingDetection = detection  // Store for later use
                    detectedParticipants = participants
                    showingParticipantSelection = true
                    // Note: Security-scoped access remains active until selection is made
                }

            } catch {
                print("❌ [PersonaLibraryView] Import error: \(error)")
                isScanning = false
                cleanupPendingImport()
                errorMessage = "Import failed"
                showingError = true
            }
        }
    }

    private func importWithParticipant(_ participant: Colocutor) {
        Task {
            guard let url = pendingImportURL,
                  let detection = pendingDetection else { return }
            defer { cleanupPendingImport() }
            await performImport(from: url, detection: detection, participant: participant)
        }
    }

    private func performImport(from url: URL, detection: FormatDetector.DetectionResult, participant: Colocutor?) async {
        do {
            // Start importing
            isImporting = true
            importStatus = "Starting import..."
            importProgress = 0.0

            // CRITICAL: Yield to let SwiftUI render the overlay before heavy work
            await Task.yield()
            try? await Task.sleep(nanoseconds: 50_000_000) // 50ms to ensure UI updates

            // Monitor progress
            let progressTask = Task {
                while isImporting {
                    await MainActor.run {
                        importProgress = personaManager.importProgress
                        importStatus = personaManager.importStatus
                    }
                    try? await Task.sleep(nanoseconds: 100_000_000) // 0.1s
                }
            }

            // Import persona with selected participant (use cached detection to avoid re-extracting ZIP)
            let personaId = try await personaManager.importPersona(from: url, detection: detection, participant: participant, llmManager: nil)

            print("✅ [PersonaLibraryView] Successfully imported persona ID: \(personaId)")

            // Stop monitoring
            isImporting = false
            progressTask.cancel()

            // Reload list
            await loadPersonas()

            // Auto-select the newly imported persona
            if let newPersona = personas.first(where: { $0.id == personaId }) {
                selectPersona(newPersona)
            }

        } catch {
            print("❌ [PersonaLibraryView] Import error: \(error)")
            isImporting = false
            errorMessage = "Import failed"
            showingError = true
        }
    }

    private func handleBookImport(_ config: BookImportConfig) {
        Task {
            do {
                // Start importing
                isImporting = true
                importStatus = "Starting book import..."
                importProgress = 0.0

                // CRITICAL: Yield to let SwiftUI render the overlay before heavy work
                await Task.yield()
                try? await Task.sleep(nanoseconds: 50_000_000) // 50ms to ensure UI updates

                // Monitor progress
                let progressTask = Task {
                    while isImporting {
                        await MainActor.run {
                            importProgress = personaManager.importProgress
                            importStatus = personaManager.importStatus
                        }
                        try? await Task.sleep(nanoseconds: 100_000_000) // 0.1s
                    }
                }

                // Import book persona
                let personaId = try await personaManager.importBookPersona(
                    files: config.files,
                    name: config.personaName,
                    description: config.description
                )

                print("✅ [PersonaLibraryView] Successfully imported book persona ID: \(personaId)")

                // Stop monitoring
                isImporting = false
                progressTask.cancel()

                // Reload list
                await loadPersonas()

                // Auto-select the newly imported persona
                if let newPersona = personas.first(where: { $0.id == personaId }) {
                    selectPersona(newPersona)
                }

            } catch {
                print("❌ [PersonaLibraryView] Book import error: \(error)")
                isImporting = false
                errorMessage = "Book import failed"
                showingError = true
            }
        }
    }

    private func cleanupPendingImport() {
        if let url = pendingImportURL {
            url.stopAccessingSecurityScopedResource()
        }
        pendingImportURL = nil
        pendingDetection = nil
        detectedParticipants = []
    }

    /// Handle import of a .localvoice persona package
    private func handleLocalVoicePackageImport(url: URL) async {
        isImporting = true
        importProgress = 0.0
        importStatus = "Opening package..."

        do {
            let personaId = try await personaManager.importPersonaFromPackage(url: url) { progress, status in
                Task { @MainActor in
                    importProgress = progress
                    importStatus = status
                }
            }

            await MainActor.run {
                isImporting = false
            }

            // Reload and auto-select
            await loadPersonas()
            if let newPersona = personas.first(where: { $0.id == personaId }) {
                selectPersona(newPersona)
            }

        } catch let packageError as LocalVoicePackageError {
            print("❌ [PersonaLibraryView] Package import error: \(packageError)")
            await MainActor.run {
                isImporting = false
                // Check for type mismatch - offer to navigate to voices
                if case .typeMismatch(_, let found) = packageError, found == .voice {
                    pendingVoiceImportURL = url
                    showingTypeMismatchAlert = true
                } else {
                    errorMessage = "Package import failed"
                    showingError = true
                }
            }
        } catch {
            print("❌ [PersonaLibraryView] Package import error: \(error)")
            await MainActor.run {
                isImporting = false
                errorMessage = "Package import failed"
                showingError = true
            }
        }
    }
}

// MARK: - View Modifiers (to reduce body complexity)

@available(iOS 26.0, *)
private struct FileImporterModifier: ViewModifier {
    @Binding var showingFileImporter: Bool
    let fileImporterMode: PersonaLibraryView.FileImporterMode
    let handleImport: (Result<[URL], Error>) -> Void

    func body(content: Content) -> some View {
        content
            .fileImporter(
                isPresented: $showingFileImporter,
                allowedContentTypes: fileImporterMode.allowedContentTypes,
                allowsMultipleSelection: false
            ) { result in
                handleImport(result)
            }
    }
}

@available(iOS 26.0, *)
private struct SheetsModifier: ViewModifier {
    @Binding var showingExportSheet: Bool
    let exportedPackageURL: URL?
    @Binding var showingParticipantSelection: Bool
    let detectedParticipants: [Colocutor]
    let styleManager: StyleManager
    let onParticipantSelect: (Colocutor) -> Void
    let onParticipantCancel: () -> Void
    @Binding var showingBookImport: Bool
    let onBookImport: (BookImportConfig) -> Void
    let onBookCancel: () -> Void

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $showingExportSheet) {
                if let url = exportedPackageURL {
                    ShareSheet(activityItems: [url])
                }
            }
            .sheet(isPresented: $showingParticipantSelection) {
                ParticipantSelectionView(
                    participants: detectedParticipants,
                    onSelect: onParticipantSelect,
                    onCancel: onParticipantCancel
                )
                .environmentObject(styleManager)
            }
            .sheet(isPresented: $showingBookImport) {
                BookImportView(
                    onImport: onBookImport,
                    onCancel: onBookCancel
                )
                .environmentObject(styleManager)
            }
    }
}

@available(iOS 26.0, *)
private struct AlertsModifier: ViewModifier {
    @Binding var showingError: Bool
    let errorMessage: String?
    @Binding var showingTypeMismatchAlert: Bool
    @Binding var pendingVoiceImportURL: URL?

    func body(content: Content) -> some View {
        content
            .alert("Error", isPresented: $showingError, presenting: errorMessage) { _ in
                Button("OK", role: .cancel) {}
            } message: { message in
                Text(message)
            }
            .alert("Voice Package", isPresented: $showingTypeMismatchAlert) {
                Button("Open Voices") {
                    if let url = pendingVoiceImportURL {
                        NotificationCenter.default.post(
                            name: .navigateToTabWithImport,
                            object: nil,
                            userInfo: ["tab": AppTab.voices, "url": url]
                        )
                    }
                    pendingVoiceImportURL = nil
                }
                Button("Cancel", role: .cancel) {
                    pendingVoiceImportURL = nil
                }
            } message: {
                Text("This is a voice package. Would you like to open Voices and import it there?")
            }
    }
}

// MARK: - Preview

@available(iOS 26.0, *)
#Preview("Empty State") {
    PersonaLibraryView(
        activeContext: .constant(.global),
        shouldInitializeChat: .constant(false)
    )
}

@available(iOS 26.0, *)
#Preview("With Personas") {
    // Note: This preview won't actually show personas without database setup
    PersonaLibraryView(
        activeContext: .constant(.global),
        shouldInitializeChat: .constant(false)
    )
}
