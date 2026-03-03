// PDFExplainerViewModel.swift
// Manages PDF explanation generation and TTS narration

import Foundation
import PDFKit
import AVFoundation
import Combine

@available(iOS 26.0, *)
@MainActor
class PDFExplainerViewModel: ObservableObject {
    // MARK: - Published State

    @Published var isProcessing: Bool = false
    @Published var progress: Double = 0.0  // 0.0 to 1.0
    @Published var currentStage: String = ""
    @Published var error: String?
    @Published var isMinimized: Bool = false  // Hide full overlay, show compact indicator

    // Audio output
    @Published var generatedAudioURL: URL?
    @Published var audioDuration: TimeInterval = 0
    @Published var explanationText: String = ""  // Full generated explanation

    // MARK: - Dependencies

    private let sharedTTS = SharedTTSEngine.shared
    private let phonemizer = Phonemizer.shared

    // MARK: - Initialization

    init() {
        // Use shared TTS engine
    }

    // MARK: - Main Processing Function

    /// Generate explanation narration for a PDF document
    func explainDocument(
        _ document: StoredDocument,
        voiceManager: VoiceManager,
        ttsSettings: TTSSettings,
        ragManager: RAGManager,
        llamaContext: LlamaContext? = nil
    ) async {
        isProcessing = true
        progress = 0.0
        currentStage = "Loading PDF..."
        error = nil
        generatedAudioURL = nil

        do {
            // Step 1: Load PDF
            guard let pdfPath = PDFFileManager.shared.resolvePDFPath(document.filePath),
                  let pdf = PDFDocument(url: URL(fileURLWithPath: pdfPath)) else {
                throw ExplainerError.pdfNotFound
            }

            print("📄 [PDFExplainer] Loaded PDF: \(document.filename)")
            progress = 0.1

            // Step 2: Generate explanation using PDFProcessingKit
            currentStage = "Analyzing PDF structure..."
            let explainer = try PDFExplainer(llamaContext: llamaContext)

            let explanation = try await explainer.explain(
                pdf: pdf,
                pdfURL: URL(fileURLWithPath: pdfPath),
                forcePageMode: false
            ) { stage in
                Task { @MainActor in
                    await self.updateProgressForPDFStage(stage)
                }
            }

            guard !explanation.isEmpty else {
                throw ExplainerError.noContentGenerated
            }

            print("📝 [PDFExplainer] Generated explanation: \(explanation.count) chars")
            self.explanationText = explanation  // Store for later display
            progress = 0.4

            // Step 3: Chunk text for TTS (split by sentences/paragraphs)
            currentStage = "Preparing text for narration..."
            let textChunks = chunkTextForTTS(explanation)
            print("🔤 [PDFExplainer] Split into \(textChunks.count) chunks")
            progress = 0.45

            // Step 4: Generate audio for each chunk
            guard let voice = voiceManager.selectedVoice else {
                throw ExplainerError.noVoiceSelected
            }

            var allAudioSamples: [Float] = []

            for (index, chunk) in textChunks.enumerated() {
                // Show preview of text being narrated (first 40 chars)
                let preview = chunk.prefix(40).trimmingCharacters(in: .whitespacesAndNewlines)
                let previewText = preview.isEmpty ? "" : ": \"\(preview)...\""
                currentStage = "Narrating (\(index + 1)/\(textChunks.count))\(previewText)"
                let chunkProgress = 0.45 + (Double(index) / Double(textChunks.count)) * 0.45
                progress = chunkProgress


                // Add silence between chunks (0.5 seconds)
                let silenceSamples = Int(24000 * 0.5)
                allAudioSamples.append(contentsOf: [Float](repeating: 0, count: silenceSamples))
            }

            progress = 0.95

            // Step 5: Save audio to file
            currentStage = "Saving audio..."
            let audioURL = try await saveAudioToFile(samples: allAudioSamples, document: document)

            audioDuration = Double(allAudioSamples.count) / 24000.0
            generatedAudioURL = audioURL
            progress = 1.0
            currentStage = "Complete! \(String(format: "%.1f", audioDuration))s audio generated"

            print("✅ [PDFExplainer] Complete! Audio saved to: \(audioURL.path)")

            // Step 6: Save explanation to database
            do {
                let _ = try await ragManager.saveExplanation(
                    documentId: document.id,
                    documentName: document.filename,
                    explanationText: explanation,
                    audioFilePath: audioURL.path,
                    audioDuration: audioDuration,
                    voiceId: voice.id
                )
                print("✅ [PDFExplainer] Explanation saved to database")
            } catch {
                print("⚠️ [PDFExplainer] Failed to save explanation to database: \(error)")
                // Non-critical - don't fail the entire process
            }

            // Keep state for 3 seconds if not minimized, then reset processing flag
            if !isMinimized {
                try await Task.sleep(nanoseconds: 3_000_000_000)
            }
            isProcessing = false

        } catch {
            print("❌ [PDFExplainer] Failed: \(error)")

            // Provide user-friendly error messages
            let errorMessage = getUserFriendlyError(error)
            self.error = errorMessage
            self.currentStage = errorMessage
            isProcessing = false

            // Keep error visible until user dismisses manually
        }
    }

    // MARK: - Error Handling

    private func getUserFriendlyError(_ error: Error) -> String {
        let errorString = String(describing: error)

        // Check for specific error types
        if errorString.contains("unsupportedLanguageOrLocale") || errorString.contains("Unsupported language") {
            return "❌ Unsupported language: This PDF's language is not supported by the AI model"
        }

        if errorString.contains("assetsUnavailable") || errorString.contains("Model is unavailable") || errorString.contains("noModelAvailable") {
            return "❌ AI model unavailable. Please load a local LLM model in Chat settings."
        }

        if errorString.contains("pdfNotFound") {
            return "❌ PDF file not found"
        }

        if errorString.contains("noContentGenerated") {
            return "❌ Failed to generate explanation content"
        }

        if errorString.contains("noVoiceSelected") {
            return "❌ No voice selected. Please select a voice in Settings."
        }

        if errorString.contains("ttsNotInitialized") {
            return "❌ TTS engine not ready. Please try again in a moment."
        }

        if errorString.contains("ttsGenerationFailed") {
            return "❌ Failed to generate speech audio"
        }

        // Generic error with description
        return "❌ Error: \(error.localizedDescription)"
    }

    // MARK: - Helper Functions

    private func updateProgressForPDFStage(_ stage: PDFProcessingStage) async {
        switch stage {
        case .findingTOC(let current, let total):
            currentStage = "Analyzing document structure (\(current)/\(total))..."
            progress = 0.1 + (Double(current) / Double(total)) * 0.1

        case .extractingChapters:
            currentStage = "Extracting document sections..."
            progress = 0.2

        case .mappingPages:
            currentStage = "Mapping content hierarchy..."
            progress = 0.25

        case .explainingChapters(let current, let total):
            currentStage = "Processing section \(current) of \(total)..."
            progress = 0.25 + (Double(current) / Double(total)) * 0.1

        case .explainingPages(let current, let total):
            currentStage = "Processing page \(current) of \(total)..."
            progress = 0.25 + (Double(current) / Double(total)) * 0.1

        case .complete:
            currentStage = "Analysis complete"
            progress = 0.35
        }
    }

    private func chunkTextForTTS(_ text: String, maxChunkLength: Int = 500) -> [String] {
        // Split by paragraph first
        let paragraphs = text.components(separatedBy: "\n\n")
        var chunks: [String] = []
        var currentChunk = ""

        for paragraph in paragraphs {
            let trimmed = paragraph.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }

            if currentChunk.count + trimmed.count + 2 <= maxChunkLength {
                // Add to current chunk
                if !currentChunk.isEmpty {
                    currentChunk += "\n\n"
                }
                currentChunk += trimmed
            } else {
                // Save current chunk and start new one
                if !currentChunk.isEmpty {
                    chunks.append(currentChunk)
                }

                // If paragraph is too long, split by sentences
                if trimmed.count > maxChunkLength {
                    let sentences = trimmed.components(separatedBy: ". ")
                    var sentenceChunk = ""

                    for sentence in sentences {
                        if sentenceChunk.count + sentence.count + 2 <= maxChunkLength {
                            if !sentenceChunk.isEmpty {
                                sentenceChunk += ". "
                            }
                            sentenceChunk += sentence
                        } else {
                            if !sentenceChunk.isEmpty {
                                chunks.append(sentenceChunk)
                            }
                            sentenceChunk = sentence
                        }
                    }

                    currentChunk = sentenceChunk
                } else {
                    currentChunk = trimmed
                }
            }
        }

        // Add remaining chunk
        if !currentChunk.isEmpty {
            chunks.append(currentChunk)
        }

        return chunks
    }

    private func saveAudioToFile(samples: [Float], document: StoredDocument) async throws -> URL {
        let documentsDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let audioDir = documentsDir.appendingPathComponent("ExplainedPDFs", isDirectory: true)

        // Create directory if needed
        try FileManager.default.createDirectory(at: audioDir, withIntermediateDirectories: true)

        // Generate filename from document name
        let baseName = URL(fileURLWithPath: document.filename).deletingPathExtension().lastPathComponent
        let timestamp = DateFormatter.localizedString(from: Date(), dateStyle: .short, timeStyle: .none)
            .replacingOccurrences(of: "/", with: "-")
        let filename = "\(baseName)_explained_\(timestamp).wav"
        let audioURL = audioDir.appendingPathComponent(filename)

        // Convert Float to Int16
        let int16Samples = samples.map { sample in
            Int16(max(-32768, min(32767, sample * 32767.0)))
        }

        // Create WAV file
        let dataSize = int16Samples.count * 2
        let header = createWavHeader(sampleRate: 24000, channels: 1, dataSize: dataSize)

        var data = Data()
        data.append(header)
        int16Samples.withUnsafeBytes { data.append(Data($0)) }

        try data.write(to: audioURL)

        return audioURL
    }

    private func createWavHeader(sampleRate: Int, channels: Int, dataSize: Int) -> Data {
        var header = Data()

        func appendUInt32LE(_ value: UInt32) {
            var le = value.littleEndian
            withUnsafeBytes(of: &le) { header.append(contentsOf: $0) }
        }

        func appendUInt16LE(_ value: UInt16) {
            var le = value.littleEndian
            withUnsafeBytes(of: &le) { header.append(contentsOf: $0) }
        }

        // RIFF header
        header.append("RIFF".data(using: .ascii)!)
        appendUInt32LE(UInt32(dataSize + 36))
        header.append("WAVE".data(using: .ascii)!)

        // fmt chunk
        header.append("fmt ".data(using: .ascii)!)
        appendUInt32LE(16) // Chunk size
        appendUInt16LE(1)  // PCM
        appendUInt16LE(UInt16(channels))
        appendUInt32LE(UInt32(sampleRate))
        appendUInt32LE(UInt32(sampleRate * channels * 2)) // Byte rate
        appendUInt16LE(UInt16(channels * 2)) // Block align
        appendUInt16LE(16) // Bits per sample

        // data chunk
        header.append("data".data(using: .ascii)!)
        appendUInt32LE(UInt32(dataSize))

        return header
    }

    /// Minimize the progress overlay (keep processing in background)
    func minimize() {
        isMinimized = true
    }

    /// Expand the progress overlay
    func expand() {
        isMinimized = false
    }

    /// Cancel current processing or dismiss error/success message
    func cancel() {
        isProcessing = false
        currentStage = ""
        error = nil
        generatedAudioURL = nil
        audioDuration = 0
        progress = 0
        explanationText = ""
        isMinimized = false
    }
}

// MARK: - Error Types

enum ExplainerError: LocalizedError {
    case pdfNotFound
    case noContentGenerated
    case noVoiceSelected
    case ttsNotInitialized
    case ttsGenerationFailed

    var errorDescription: String? {
        switch self {
        case .pdfNotFound:
            return "PDF file not found"
        case .noContentGenerated:
            return "No explanation content was generated"
        case .noVoiceSelected:
            return "Please select a voice in Settings"
        case .ttsNotInitialized:
            return "TTS system not initialized"
        case .ttsGenerationFailed:
            return "Failed to generate speech"
        }
    }
}

