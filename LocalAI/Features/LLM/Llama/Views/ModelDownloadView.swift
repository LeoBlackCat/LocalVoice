//
//  ModelDownloadView.swift
//  Local LLM Model Download UI
//
//  View for downloading and managing local GGUF models
//

import SwiftUI
import NeoBrutalism

@available(iOS 18.0, *)
struct ModelDownloadView: View {
    @Bindable var downloadManager = ModelDownloadManager.shared
    @EnvironmentObject var styleManager: StyleManager
    @Environment(\.hamburgerAction) var hamburgerAction

    var body: some View {
        if styleManager.isNeo {
            neoBrutalismContent
        } else {
            classicContent
        }
    }

    // MARK: - Classic Content

    private var classicContent: some View {
        NavigationStack {
            classicListContent
                .navigationTitle("Local Models")
                .navigationBarTitleDisplayMode(.large)
                .toolbar {
                }
        }
    }

    private var classicListContent: some View {
        List {
            // Local Models Banner (dismissible) - shown as first section
            Section {
                TabHeroBanner(storageKey: "models_hero_dismissed", banner: .localModels)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            // Info section (storage stats)
            if downloadManager.totalStorageUsed > 0 {
                Section {
                    HStack {
                        Image(systemName: "internaldrive")
                            .foregroundColor(.blue)
                        Text("Storage used")
                        Spacer()
                        Text(downloadManager.totalStorageDisplay)
                            .foregroundColor(.secondary)
                    }
                }
            }

            // Available models
            Section("Available Models") {
                ForEach(DownloadableModel.catalog) { model in
                    ModelRow(model: model, downloadManager: downloadManager)
                }
            }

            // Active model selection
            if !downloadManager.downloadedModels.isEmpty {
                Section {
                    Picker("Select Model", selection: $downloadManager.selectedModelId) {
                        Text("None").tag(nil as String?)
                        ForEach(DownloadableModel.catalog.filter {
                            downloadManager.downloadedModels.contains($0.id)
                        }) { model in
                            Text(model.name).tag(model.id as String?)
                        }
                    }
                    .pickerStyle(.menu)
                } header: {
                    Text("Active Model")
                } footer: {
                    Text("The selected model will be used for local AI chat.")
                }
            }
        }
    }

    // MARK: - Neobrutalism Content

    private var neoBrutalismContent: some View {
        NavigationStack {
            neoScrollContent
                .navigationTitle("Local Models")
                .navigationBarTitleDisplayMode(.large)
                .toolbar {
                    if let hamburgerAction {
                        ToolbarItem(placement: .navigationBarLeading) {
                            NeoHamburgerButton(action: hamburgerAction)
                                .buttonStyle(.glass)
                        }
                    }
                }
        }
    }

    private var neoScrollContent: some View {
        ScrollView {
            VStack(spacing: 16) {
                // Local Models Banner (dismissible)
                TabHeroBanner(storageKey: "models_hero_dismissed", banner: .localModels)

                // Info Section (storage stats)
                neoInfoSection

                // Available Models Section
                neoModelsSection
                
                // Active Model Section (at top for visibility)
                if !downloadManager.downloadedModels.isEmpty {
                    neoActiveModelSection
                }
            }
            .padding()
        }
        .background(styleManager.neoBackground)
    }

    private var neoInfoSection: some View {
        NBCard(type: .neutral) {
            Text("About")
                .font(.headline.weight(.bold))
        } main: {
            VStack(alignment: .leading, spacing: 12) {
                Text("Download models to use local AI chat. Models are stored in your Documents folder and persist across app updates.")
                    .secondaryCaption()

                if downloadManager.totalStorageUsed > 0 {
                    HStack {
                        Image(systemName: "internaldrive")
                            .foregroundColor(.blue)
                        Text("Storage used")
                        Spacer()
                        Text(downloadManager.totalStorageDisplay)
                            .fontWeight(.semibold)
                    }
                }
            }
        }
    }

    private var neoActiveModelSection: some View {
        NBCard(type: .neutral) {
            Text("Active Model")
                .font(.headline.weight(.bold))
        } main: {
            let downloadedModels = DownloadableModel.catalog.filter {
                downloadManager.downloadedModels.contains($0.id)
            }
            // Create options list: "None" + downloaded model names
            let options = ["None"] + downloadedModels.map { $0.name }
            // Create ID list for binding
            let optionIds = [nil as String?] + downloadedModels.map { $0.id as String? }

            // Find current selection name
            let currentName: String = {
                if let selectedId = downloadManager.selectedModelId,
                   let model = downloadedModels.first(where: { $0.id == selectedId }) {
                    return model.name
                }
                return "None"
            }()

            NBSelect(
                selection: Binding(
                    get: { currentName },
                    set: { newName in
                        if let index = options.firstIndex(of: newName) {
                            downloadManager.selectedModelId = optionIds[index]
                        }
                    }
                ),
                options: options
            )
        } footer: {
            Text("The selected model will be used for local AI chat.")
                .secondaryCaption()
        }
    }

    private var neoModelsSection: some View {
        NBCard(type: .neutral) {
            Text("Available Models")
                .font(.headline.weight(.bold))
        } main: {
            VStack(spacing: 0) {
                ForEach(Array(DownloadableModel.catalog.enumerated()), id: \.element.id) { index, model in
                    NeoModelRow(model: model, downloadManager: downloadManager)

                    // Divider between items
                    if index < DownloadableModel.catalog.count - 1 {
                        Divider()
                            .padding(.vertical, 8)
                    }
                }
            }
        } footer: {
            Text("Models are downloaded from HuggingFace. Larger models provide better quality but require more storage and memory.")
                .secondaryCaption()
        }
    }
}

// MARK: - Neo Model Row

@available(iOS 18.0, *)
struct NeoModelRow: View {
    let model: DownloadableModel
    @Bindable var downloadManager: ModelDownloadManager
    @EnvironmentObject var styleManager: StyleManager

    private var status: ModelStatus {
        downloadManager.modelStatus[model.id] ?? .notDownloaded
    }

    private var isSelected: Bool {
        downloadManager.selectedModelId == model.id
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Header row
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(model.name)
                            .font(.body.weight(.bold))
                        if isSelected {
                            Text("ACTIVE")
                                .font(.caption2.weight(.black))
                                .foregroundColor(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.green)
                                .clipShape(Capsule())
                        }
                    }
                    Text("\(model.parameters) • \(model.quantization) • \(model.sizeDisplay)")
                        .secondaryCaption()
                }

                Spacer()

                neoStatusButton
            }

            // Description
            Text(model.description)
                .secondaryCaption()

            // Progress bar
            if case .downloading(let progress) = status {
                VStack(alignment: .leading, spacing: 4) {
                    ProgressView(value: progress)
                        .progressViewStyle(.linear)
                        .tint(styleManager.currentNeoColor.theme.main)
                    HStack {
                        Text("\(Int(progress * 100))%")
                            .font(.caption2.weight(.bold))
                        Spacer()
                        Button("Cancel") {
                            downloadManager.cancelDownload(modelId: model.id)
                        }
                        .font(.caption2.weight(.bold))
                        .foregroundColor(.red)
                    }
                }
            }

            // Error message
            if case .error(let message) = status {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.red)
                    Text(message)
                        .font(.caption)
                        .foregroundColor(.red)
                }
            }
        }
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var neoStatusButton: some View {
        switch status {
        case .notDownloaded:
            Button {
                downloadManager.download(model: model)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.down.circle.fill")
                    Text("Download")
                }
                .font(.caption.weight(.bold))
            }
            .buttonStyle(.neoBrutalism())

        case .downloading:
            // Progress shown below, no button needed here
            EmptyView()

        case .downloaded, .loading, .loaded:
            HStack(spacing: 8) {
                if !isSelected {
                    Button {
                        downloadManager.selectModel(modelId: model.id)
                    } label: {
                        Text("Select")
                            .font(.caption.weight(.bold))
                    }
                    .buttonStyle(.neoBrutalism())
                }

                Button {
                    downloadManager.deleteModel(modelId: model.id)
                } label: {
                    Image(systemName: "trash")
                        .font(.caption.weight(.bold))
                }
                .buttonStyle(.neoBrutalism(type: .neutral, variant: .reverse))
            }

        case .error:
            Button {
                downloadManager.download(model: model)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.clockwise")
                    Text("Retry")
                }
                .font(.caption.weight(.bold))
            }
            .buttonStyle(.neoBrutalism(variant: .reverse))
        }
    }
}

// MARK: - Classic Model Row (unchanged)

@available(iOS 18.0, *)
struct ModelRow: View {
    let model: DownloadableModel
    @Bindable var downloadManager: ModelDownloadManager

    private var status: ModelStatus {
        downloadManager.modelStatus[model.id] ?? .notDownloaded
    }

    private var isSelected: Bool {
        downloadManager.selectedModelId == model.id
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Header row
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(model.name)
                            .font(.headline)
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                                .font(.caption)
                        }
                    }
                    Text("\(model.parameters) params | \(model.quantization) | \(model.sizeDisplay)")
                        .secondaryCaption()
                }

                Spacer()

                statusButton
            }

            // Description
            Text(model.description)
                .secondaryCaption()

            // Progress bar
            if case .downloading(let progress) = status {
                VStack(alignment: .leading, spacing: 4) {
                    ProgressView(value: progress)
                        .progressViewStyle(.linear)
                    Text("\(Int(progress * 100))%")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }

            // Error message
            if case .error(let message) = status {
                Text(message)
                    .font(.caption)
                    .foregroundColor(.red)
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var statusButton: some View {
        switch status {
        case .notDownloaded:
            Button {
                downloadManager.download(model: model)
            } label: {
                Label("Download", systemImage: "arrow.down.circle")
            }
            .buttonStyle(.bordered)
            .tint(.blue)

        case .downloading:
            Button {
                downloadManager.cancelDownload(modelId: model.id)
            } label: {
                Label("Cancel", systemImage: "xmark.circle")
            }
            .buttonStyle(.bordered)
            .tint(.red)

        case .downloaded, .loading, .loaded:
            HStack(spacing: 8) {
                if !isSelected {
                    Button {
                        downloadManager.selectModel(modelId: model.id)
                    } label: {
                        Text("Select")
                    }
                    .buttonStyle(.bordered)
                    .tint(.green)
                }

                Button {
                    downloadManager.deleteModel(modelId: model.id)
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.bordered)
                .tint(.red)
            }

        case .error:
            Button {
                downloadManager.download(model: model)
            } label: {
                Label("Retry", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
            .tint(.orange)
        }
    }
}

#Preview {
    if #available(iOS 18.0, *) {
        NavigationStack {
            ModelDownloadView()
        }
    }
}
