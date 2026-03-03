//
//  ModelDownloadManager.swift
//  Local LLM Model Download Manager
//
//  Handles downloading, storing, and managing GGUF models
//

import Foundation
import Observation

@available(iOS 18.0, *)
@MainActor
@Observable
class ModelDownloadManager {
    static let shared = ModelDownloadManager()

    // State
    var downloadedModels: Set<String> = []  // Model IDs
    var downloadProgress: [String: Double] = [:]
    var modelStatus: [String: ModelStatus] = [:]
    var selectedModelId: String? {
        didSet {
            UserDefaults.standard.set(selectedModelId, forKey: "selected_llama_model")
        }
    }

    // Active downloads
    private var activeDownloads: [String: URLSessionDownloadTask] = [:]
    private var progressObservations: [String: NSKeyValueObservation] = [:]

    // Storage location
    var modelsDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LLMModels", isDirectory: true)
    }

    private init() {
        createModelsDirectoryIfNeeded()
        scanDownloadedModels()
        loadSelectedModel()
    }

    private func createModelsDirectoryIfNeeded() {
        try? FileManager.default.createDirectory(
            at: modelsDirectory,
            withIntermediateDirectories: true
        )
    }

    private func scanDownloadedModels() {
        for model in DownloadableModel.catalog {
            let fileURL = modelsDirectory.appendingPathComponent(model.filename)
            if FileManager.default.fileExists(atPath: fileURL.path) {
                downloadedModels.insert(model.id)
                modelStatus[model.id] = .downloaded
            } else {
                modelStatus[model.id] = .notDownloaded
            }
        }
    }

    private func loadSelectedModel() {
        if let savedId = UserDefaults.standard.string(forKey: "selected_llama_model"),
           downloadedModels.contains(savedId) {
            selectedModelId = savedId
        } else {
            selectedModelId = nil
        }
    }

    /// Get the file path for a downloaded model
    func getModelPath(for modelId: String) -> URL? {
        guard let model = DownloadableModel.catalog.first(where: { $0.id == modelId }) else {
            return nil
        }
        let path = modelsDirectory.appendingPathComponent(model.filename)
        return FileManager.default.fileExists(atPath: path.path) ? path : nil
    }

    /// Get model info by ID
    func getModel(for modelId: String) -> DownloadableModel? {
        DownloadableModel.catalog.first { $0.id == modelId }
    }

    /// Check if any model is downloaded and selected
    var hasSelectedModel: Bool {
        guard let selectedId = selectedModelId else { return false }
        return downloadedModels.contains(selectedId)
    }

    /// Total storage used by downloaded models
    var totalStorageUsed: Int64 {
        var total: Int64 = 0
        for modelId in downloadedModels {
            if let model = DownloadableModel.catalog.first(where: { $0.id == modelId }) {
                total += model.sizeBytes
            }
        }
        return total
    }

    var totalStorageDisplay: String {
        ByteCountFormatter.string(fromByteCount: totalStorageUsed, countStyle: .file)
    }

    // MARK: - Download Operations

    func download(model: DownloadableModel) {
        guard activeDownloads[model.id] == nil else { return }

        modelStatus[model.id] = .downloading(progress: 0)
        downloadProgress[model.id] = 0

        let destination = modelsDirectory.appendingPathComponent(model.filename)

        let task = URLSession.shared.downloadTask(with: model.url) { [weak self] tempURL, response, error in
            Task { @MainActor in
                guard let self = self else { return }

                self.activeDownloads.removeValue(forKey: model.id)
                self.progressObservations.removeValue(forKey: model.id)

                if let error = error {
                    if (error as NSError).code == NSURLErrorCancelled {
                        self.modelStatus[model.id] = .notDownloaded
                    } else {
                        self.modelStatus[model.id] = .error(message: error.localizedDescription)
                    }
                    return
                }

                guard let tempURL = tempURL else {
                    self.modelStatus[model.id] = .error(message: "Download failed - no file")
                    return
                }

                do {
                    // Remove existing file if present
                    try? FileManager.default.removeItem(at: destination)
                    try FileManager.default.moveItem(at: tempURL, to: destination)

                    self.downloadedModels.insert(model.id)
                    self.modelStatus[model.id] = .downloaded
                    self.downloadProgress.removeValue(forKey: model.id)

                    // Auto-select if it's the first downloaded model
                    if self.selectedModelId == nil {
                        self.selectedModelId = model.id
                    }

                    print("[ModelDownload] Successfully downloaded: \(model.name)")
                } catch {
                    self.modelStatus[model.id] = .error(message: error.localizedDescription)
                    print("[ModelDownload] Error moving file: \(error)")
                }
            }
        }

        // Observe progress
        let observation = task.progress.observe(\.fractionCompleted) { [weak self] progress, _ in
            Task { @MainActor in
                self?.downloadProgress[model.id] = progress.fractionCompleted
                self?.modelStatus[model.id] = .downloading(progress: progress.fractionCompleted)
            }
        }

        activeDownloads[model.id] = task
        progressObservations[model.id] = observation
        task.resume()

        print("[ModelDownload] Started downloading: \(model.name)")
    }

    func cancelDownload(modelId: String) {
        activeDownloads[modelId]?.cancel()
        activeDownloads.removeValue(forKey: modelId)
        progressObservations.removeValue(forKey: modelId)
        modelStatus[modelId] = .notDownloaded
        downloadProgress.removeValue(forKey: modelId)

        print("[ModelDownload] Cancelled download: \(modelId)")
    }

    func deleteModel(modelId: String) {
        guard let model = DownloadableModel.catalog.first(where: { $0.id == modelId }) else {
            return
        }

        let fileURL = modelsDirectory.appendingPathComponent(model.filename)
        try? FileManager.default.removeItem(at: fileURL)

        downloadedModels.remove(modelId)
        modelStatus[modelId] = .notDownloaded

        if selectedModelId == modelId {
            // Select another downloaded model if available
            selectedModelId = downloadedModels.first
        }

        print("[ModelDownload] Deleted model: \(model.name)")
    }

    func selectModel(modelId: String) {
        guard downloadedModels.contains(modelId) else { return }
        selectedModelId = modelId
        print("[ModelDownload] Selected model: \(modelId)")
    }
}
