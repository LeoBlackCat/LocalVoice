//
//  VoicesTabView.swift
//  tts
//
//  Main view for custom voice creation and management
//

import SwiftUI
import AVFoundation
import NeoBrutalism
import UniformTypeIdentifiers

struct VoiceNameGenerator {
    static let adjectives: [String] = [
        "amber", "aqua", "arctic", "atomic", "azure",
        "brisk", "bronze", "celestial", "charcoal", "crimson",
        "crystal", "cyber", "deep", "desert", "electric",
        "emerald", "frosted", "galactic", "gentle", "glacial",
        "golden", "hazy", "hyper", "indigo", "ivory",
        "jet", "luminous", "magnetic", "midnight", "neon",
        "noble", "opal", "plasma", "polar", "prismatic",
        "quiet", "radial", "rapid", "rustic", "sable",
        "silver", "solar", "sonic", "stellar", "sunset",
        "swift", "velvet", "vivid", "wild", "zenith"
    ]

    static let names: [String] = [
        "atlas", "aurora", "axiom", "bolt", "canyon",
        "cascade", "cipher", "comet", "coda", "delta",
        "ember", "echo", "falcon", "flare", "flux",
        "gale", "harbor", "helix", "horizon", "iris",
        "juniper", "kepler", "lagoon", "lynx", "mercury",
        "nova", "nyx", "onyx", "orion", "osiris",
        "phoenix", "pulse", "quartz", "quill", "raven",
        "rigel", "river", "saber", "sage", "seraph",
        "solstice", "talon", "terra", "ursa", "vega",
        "vertex", "violet", "wave", "whisper", "zephyr"
    ]

    static func randomName() -> String {
        let adjective = adjectives.randomElement() ?? "custom"
        let name = names.randomElement() ?? "voice"
        return "\(adjective)_\(name)"
    }
}

@available(iOS 18.0, *)
struct VoicesTabView: View {
    @StateObject private var creationManager = VoiceCreationManager.shared
    @StateObject private var voiceManager = VoiceManager()
    @ObservedObject var ttsEngine: SharedTTSEngine

    @State private var showingFilePicker = false

    var embedInNavigationStack: Bool = true
    var onHamburgerTap: (() -> Void)? = nil

    @EnvironmentObject var styleManager: StyleManager

    var body: some View {
        if embedInNavigationStack {
            NavigationStack {
                content
            }
        } else {
            content
        }
    }
    
    private var content: some View {
        VoicesViewContent(
            creationManager: creationManager,
            voiceManager: voiceManager,
            ttsEngine: ttsEngine,
            showingFilePicker: $showingFilePicker,
            onHamburgerTap: onHamburgerTap
        )
    }
}

// Coordinator for AVAudioPlayerDelegate
class UploadedFilePlayerCoordinator: NSObject, AVAudioPlayerDelegate {
    var onFinish: (() -> Void)?

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        onFinish?()
    }
}

@available(iOS 18.0, *)
struct VoicesViewContent: View {
    @ObservedObject var creationManager: VoiceCreationManager
    @ObservedObject var voiceManager: VoiceManager
    @ObservedObject var ttsEngine: SharedTTSEngine
    @ObservedObject private var ttsSettings = TTSSettings.shared

    @Binding var showingFilePicker: Bool
    var onHamburgerTap: (() -> Void)? = nil

    @EnvironmentObject var styleManager: StyleManager
    @State private var isEditingVoiceName = false
    @State private var showCustomVoiceList = false
    @State private var showBuiltInVoiceList = false
    @State private var showVoiceNameEditor = false
    @AppStorage("voices_hero_dismissed") private var heroHeaderDismissed = false
    @State private var recordingTimer: Timer?
    @State private var expandedEncodingJobIds = Set<UUID>()
    @State private var isPlayingUploadedFile: Bool = false
    @State private var uploadedFilePlayer: AVAudioPlayer?
    @State private var uploadedFileDuration: TimeInterval?
    @State private var uploadedFileSize: String?
    @State private var uploadedFileError: String?
    @State private var playerCoordinator = UploadedFilePlayerCoordinator()
    @State private var classicModeToastMessage: String?
    @State private var showClassicToast = false
    @State private var showSaveVariantDialog = false
    @State private var variantToSave: VoiceVariant?
    @State private var variantToSaveJobId: UUID?  // Track which job the variant belongs to
    @State private var saveVoiceName: String = ""
    @State private var savedVariantIds: Set<String> = []  // Track which variants have been saved (jobId_variantId)
    @State private var generatingVariantId: String?  // Loading state for variant playback
    @State private var generatingVoiceId: String?  // Loading state for voice preview
    @State private var showRenameDialog = false
    @State private var voiceToRename: Voice?
    @State private var renameVoiceName: String = ""
    @State private var showDeleteConfirmation = false
    @State private var voiceToDelete: Voice?
    @State private var previousEncodingHistory: [StoredEncoding] = []
    @State private var appleVoices: [AVSpeechSynthesisVoice] = []
    @State private var showAppleVoiceList = false
    @State private var playingAppleVoiceId: String?
    @State private var appleSynthesizer = AVSpeechSynthesizer()

    // Voice preview toast state (overlay-based, not alert)
    @State private var voicePreviewToastMessage: String?
    @State private var voicePreviewToastTitle: String?
    @State private var voicePreviewToastDismissTask: Task<Void, Never>?

    // Export/Import state
    @State private var showingVoiceImporter = false
    @State private var exportedVoiceURL: URL?
    @State private var showingExportSheet = false
    @State private var isExporting = false
    @State private var exportError: String?

    // Type mismatch navigation
    @State private var showingTypeMismatchAlert = false
    @State private var pendingPersonaImportURL: URL?

    private let maxRecordingDuration: TimeInterval = 60
    private let MAX_UPLOAD_BYTES: Int64 = 100 * 1024 * 1024  // ~100 MB

    // Helper for formatDuration since it was private in VoicesTabView
    private func formatDuration(_ duration: TimeInterval) -> String {
        let minutes = Int(duration) / 60
        let seconds = Int(duration) % 60
        let fraction = Int((duration.truncatingRemainder(dividingBy: 1)) * 10)
        return String(format: "%d:%02d.%d", minutes, seconds, fraction)
    }

    // Format file size
    private func formatFileSize(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }

    // Get audio file info and validate size
    private func getAudioFileInfo(url: URL) {
        uploadedFileError = nil

        // Get file size
        if let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
           let fileSize = attributes[.size] as? Int64 {

            // Validate file size
            if fileSize > MAX_UPLOAD_BYTES {
                uploadedFileError = "File is too large (\(formatFileSize(fileSize))). Maximum size is \(formatFileSize(MAX_UPLOAD_BYTES))."
                creationManager.selectedAudioFile = nil
                uploadedFileSize = nil
                uploadedFileDuration = nil
                print("❌ File too large: \(formatFileSize(fileSize)) (max: \(formatFileSize(MAX_UPLOAD_BYTES)))")
                return
            }

            uploadedFileSize = formatFileSize(fileSize)
        }

        // Get audio duration
        do {
            let audioPlayer = try AVAudioPlayer(contentsOf: url)
            uploadedFileDuration = audioPlayer.duration
        } catch {
            print("❌ Failed to get audio duration: \(error)")
            uploadedFileDuration = nil
        }
    }

    // Play uploaded audio file
    private func playUploadedFile() {
        guard let url = creationManager.selectedAudioFile else { return }

        do {
            stopUploadedFilePlayback()
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)
            uploadedFilePlayer = try AVAudioPlayer(contentsOf: url)
            uploadedFilePlayer?.delegate = playerCoordinator
            playerCoordinator.onFinish = {
                Task { @MainActor in
                    isPlayingUploadedFile = false
                }
            }
            uploadedFilePlayer?.play()
            isPlayingUploadedFile = true
            print("▶️ Playing uploaded file: \(url.lastPathComponent)")
        } catch {
            print("❌ Failed to play uploaded file: \(error)")
            isPlayingUploadedFile = false
        }
    }

    // Stop uploaded file playback
    private func stopUploadedFilePlayback() {
        uploadedFilePlayer?.stop()
        uploadedFilePlayer = nil
        isPlayingUploadedFile = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // Play variant using TTS engine with random sample phrase
    private func playVariant(_ variant: VoiceVariant, jobId: UUID) {
        let uniqueVariantId = "\(jobId.uuidString)_\(variant.id)"

        // If already generating/playing this variant, stop it
        if generatingVariantId == uniqueVariantId {
            ttsEngine.stopPlayback()
            generatingVariantId = nil
            return
        }

        // Stop any other playback and start this one
        ttsEngine.stopPlayback()
        generatingVariantId = uniqueVariantId

        let voice = Voice(
            voice_name: "preview_\(variant.label)",
            ref_text: variant.transcript,
            codes: variant.codes,
            num_codes: variant.num_codes
        )

        let selectedPhrase = sampleTestPhrases.randomElement()
        let testPhrase = selectedPhrase?.text ?? "Testing custom voice preview."

        Task {
            // Ensure TTS is initialized (shows popup on first use)
            let ttsReady = await ttsEngine.ensureInitialized()
            guard ttsReady || ttsEngine.usingAppleFallback else {
                await MainActor.run { generatingVariantId = nil }
                return
            }

            do {
                try await ttsEngine.testVoice(voice: voice, text: testPhrase) {
                    // Show toast after generation, before playback
                    Task { @MainActor in
                        let source = selectedPhrase?.attribution ?? "Test"
                        showToast(title: source, message: testPhrase, isPreview: true)
                    }
                }
            } catch {
                if !(error is CancellationError) {
                    print("❌ Failed to play variant: \(error)")
                }
            }
            // Only clear if we're still the active one
            await MainActor.run {
                if generatingVariantId == uniqueVariantId {
                    generatingVariantId = nil
                }
            }
        }
    }

    // Play voice preview using TTS engine with random sample phrase
    private func playVoicePreview(_ voice: Voice) {
        let voiceId = voice.id

        // If already generating/playing this voice, stop it
        if generatingVoiceId == voiceId {
            ttsEngine.stopPlayback()
            generatingVoiceId = nil
            return
        }

        // Stop any other playback and start this one
        ttsEngine.stopPlayback()
        generatingVoiceId = voiceId

        let selectedPhrase = sampleTestPhrases.randomElement()
        let testPhrase = selectedPhrase?.text ?? "Testing voice preview."

        Task {
            // Ensure TTS is initialized (shows popup on first use)
            let ttsReady = await ttsEngine.ensureInitialized()
            guard ttsReady || ttsEngine.usingAppleFallback else {
                await MainActor.run { generatingVoiceId = nil }
                return
            }

            do {
                try await ttsEngine.testVoice(voice: voice, text: testPhrase) {
                    // Show toast after generation, before playback
                    Task { @MainActor in
                        let source = selectedPhrase?.attribution ?? "Test"
                        showToast(title: source, message: testPhrase, isPreview: true)
                    }
                }
            } catch {
                if !(error is CancellationError) {
                    print("❌ Failed to play voice preview: \(error)")
                }
            }
            // Only clear if we're still the active one
            await MainActor.run {
                if generatingVoiceId == voiceId {
                    generatingVoiceId = nil
                }
            }
        }
    }

    // Load Apple voices with English + current locale filter
    private func loadAppleVoices() {
        let all = AVSpeechSynthesisVoice.speechVoices()
        let currentCode = Locale.current.identifier

        appleVoices = all.filter { voice in
            voice.language.starts(with: "en") || voice.language.starts(with: currentCode)
        }.sorted { lhs, rhs in
            // Priority groups:
            // 1. Enhanced with "Enhanced" in name
            // 2. Enhanced without "Enhanced" in name
            // 3. Default voices

            let lhsHasEnhancedLabel = lhs.name.lowercased().contains("enhanced")
            let rhsHasEnhancedLabel = rhs.name.lowercased().contains("enhanced")

            let lhsPriority: Int
            if lhs.quality == .enhanced && lhsHasEnhancedLabel {
                lhsPriority = 1  // Premium enhanced
            } else if lhs.quality == .enhanced {
                lhsPriority = 2  // Other enhanced
            } else {
                lhsPriority = 3  // Default
            }

            let rhsPriority: Int
            if rhs.quality == .enhanced && rhsHasEnhancedLabel {
                rhsPriority = 1  // Premium enhanced
            } else if rhs.quality == .enhanced {
                rhsPriority = 2  // Other enhanced
            } else {
                rhsPriority = 3  // Default
            }

            // Sort by priority first, then by name
            if lhsPriority == rhsPriority {
                return lhs.name < rhs.name
            }
            return lhsPriority < rhsPriority
        }

        let enhancedWithLabel = appleVoices.filter { $0.quality == .enhanced && $0.name.lowercased().contains("enhanced") }.count
        let enhancedWithoutLabel = appleVoices.filter { $0.quality == .enhanced && !$0.name.lowercased().contains("enhanced") }.count
        let defaultCount = appleVoices.count - enhancedWithLabel - enhancedWithoutLabel
        print("✅ Loaded \(appleVoices.count) Apple voices (\(enhancedWithLabel) premium enhanced, \(enhancedWithoutLabel) other enhanced, \(defaultCount) default)")
    }

    // Play Apple voice preview using AVSpeechSynthesizer
    private func playAppleVoicePreview(_ voice: AVSpeechSynthesisVoice) {
        // If already playing this voice, stop it
        if playingAppleVoiceId == voice.identifier {
            appleSynthesizer.stopSpeaking(at: .immediate)
            playingAppleVoiceId = nil
            return
        }

        // Stop any currently playing Apple voice
        appleSynthesizer.stopSpeaking(at: .immediate)

        // Use random sample phrase for testing
        let testPhrase = sampleTestPhrases.randomElement()?.text ?? "Testing voice preview."
        let utterance = AVSpeechUtterance(string: testPhrase)
        utterance.voice = voice

        appleSynthesizer.speak(utterance)
        playingAppleVoiceId = voice.identifier

        print("▶️ Playing Apple voice: \(voice.name)")

        // Reset state after a reasonable duration (approximation)
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
            if self.playingAppleVoiceId == voice.identifier {
                self.playingAppleVoiceId = nil
            }
        }
    }

    // MARK: - Unified Toast Helper

    /// Shows a toast notification that adapts to the current style
    /// - Parameters:
    ///   - title: Toast title
    ///   - message: Toast message
    ///   - type: Toast type (normal, success, error) - affects neo-brutalism style
    ///   - duration: How long to show the toast
    ///   - isPreview: If true, uses overlay toast in classic mode; if false, uses alert
    private func showToast(
        title: String,
        message: String,
        type: NBToastType = .normal,
        duration: TimeInterval = 3.0,
        isPreview: Bool = false
    ) {
        if styleManager.isNeo {
            creationManager.toastManager.show(
                title: title,
                message: message,
                type: type,
                duration: duration
            )
        } else if isPreview {
            // Use overlay toast for previews in classic mode
            voicePreviewToastDismissTask?.cancel()
            voicePreviewToastTitle = title
            voicePreviewToastMessage = message

            voicePreviewToastDismissTask = Task {
                try? await Task.sleep(for: .seconds(duration))
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    voicePreviewToastTitle = nil
                    voicePreviewToastMessage = nil
                }
            }
        } else {
            // Use alert for actions in classic mode
            classicModeToastMessage = message
            showClassicToast = true
        }
    }

    // Save variant as custom voice
    private func saveVariant() {
        guard let variant = variantToSave,
              let jobId = variantToSaveJobId else { return }

        // Generate unique voice name with variant label suffix
        let finalVoiceName = saveVoiceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "custom_voice"
            : saveVoiceName

        let customVoice = CustomVoice(
            from: variant,
            voiceName: finalVoiceName,
            createdAt: Date()
        )

        voiceManager.saveCustomVoice(customVoice)
        let uniqueVariantId = "\(jobId.uuidString)_\(variant.id)"
        savedVariantIds.insert(uniqueVariantId)

        // Reload voices to show the new one
        voiceManager.loadVoices()

        // Select the newly saved voice
        if let savedVoice = voiceManager.customVoices.first(where: { $0.voice_name.hasPrefix(finalVoiceName) }) {
            voiceManager.selectedVoice = savedVoice
            TTSSettings.shared.selectedVoiceId = savedVoice.voice_name
            print("✅ Auto-selected newly saved voice: \(savedVoice.voice_name)")
        }

        // Show success toast
        showToast(title: "Voice Saved", message: "\(finalVoiceName) added to custom voices", type: .success)

        print("✅ Saved variant '\(variant.displayLabel)' as '\(finalVoiceName)'")
    }

    // Rename custom voice
    private func renameVoice() {
        guard let voice = voiceToRename else { return }

        let newName = renameVoiceName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !newName.isEmpty else { return }

        // Update the voice name
        voiceManager.renameCustomVoice(voice, newName: newName)

        // Reload voices
        voiceManager.loadVoices()

        // Show success toast
        showToast(title: "Voice Renamed", message: "Voice renamed to '\(newName)'", type: .success)

        print("✅ Renamed voice to '\(newName)'")
    }

    // Delete custom voice with confirmation
    private func deleteVoice() {
        guard let voice = voiceToDelete else { return }

        // Stop preview if generating or playing this voice
        if generatingVoiceId == voice.id {
            ttsEngine.stopPlayback()
            generatingVoiceId = nil
        }

        // Delete the voice
        voiceManager.deleteCustomVoice(voice)

        // Show toast
        showToast(title: "Voice Deleted", message: "'\(voice.displayName)' has been deleted")

        print("🗑️ Deleted voice: \(voice.displayName)")
    }

    // MARK: - Export/Import

    /// Export a voice to a .localvoice package and show share sheet
    private func exportVoice(_ voice: Voice) {
        isExporting = true
        exportError = nil

        Task {
            do {
                let exportService = VoiceExportService.shared
                let packageURL = try exportService.exportVoice(voice)

                await MainActor.run {
                    exportedVoiceURL = packageURL
                    showingExportSheet = true
                    isExporting = false

                    // Show success toast
                    showToast(title: "Voice Exported", message: "Ready to share '\(voice.displayName)'", type: .success)
                }
            } catch {
                await MainActor.run {
                    exportError = error.localizedDescription
                    isExporting = false

                    showToast(title: "Export Failed", message: error.localizedDescription, type: .error)
                }
                print("❌ [VoicesTabView] Export failed: \(error)")
            }
        }
    }

    /// Handle voice import from file picker
    private func handleVoiceImport(result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }

            Task {
                do {
                    let importService = VoiceImportService.shared
                    let importResult = try importService.importVoice(from: url, voiceManager: voiceManager)

                    await MainActor.run {
                        // Select the imported voice
                        voiceManager.selectedVoice = importResult.voice
                        TTSSettings.shared.selectedVoiceId = importResult.voice.voice_name
                        TTSSettings.shared.engine = .custom

                        // Show success message
                        var message = "Imported '\(importResult.voice.displayName)'"
                        if importResult.wasRenamed, let original = importResult.originalName {
                            message += " (renamed from '\(original)')"
                        }

                        showToast(title: "Voice Imported", message: message, type: .success)
                    }
                } catch let packageError as LocalVoicePackageError {
                    await MainActor.run {
                        // Check for type mismatch - offer to navigate to personas
                        if case .typeMismatch(_, let found) = packageError, found == .persona {
                            pendingPersonaImportURL = url
                            showingTypeMismatchAlert = true
                        } else {
                            print("❌ [VoicesTabView] Import failed: \(packageError)")
                            showToast(title: "Import Failed", message: "Invalid voice package", type: .error)
                        }
                    }
                } catch {
                    print("❌ [VoicesTabView] Import failed: \(error)")
                    await MainActor.run {
                        showToast(title: "Import Failed", message: "Import failed", type: .error)
                    }
                }
            }

        case .failure(let error):
            print("❌ [VoicesTabView] File picker error: \(error)")
            showToast(title: "Import Failed", message: error.localizedDescription, type: .error)
        }
    }

    private func startRecordingTimer() {
        recordingTimer?.invalidate()
        recordingTimer = Timer.scheduledTimer(withTimeInterval: maxRecordingDuration, repeats: false) { [creationManager] _ in
            creationManager.recorder.stopRecording()
            creationManager.vibrateForRecordingStop()
        }
    }

    private func stopRecordingTimer() {
        recordingTimer?.invalidate()
        recordingTimer = nil
    }

    private var featuredBuiltInVoice: Voice? {
        if let selected = voiceManager.selectedVoice,
           voiceManager.voices.contains(where: { $0.id == selected.id }) {
            return selected
        }
        return voiceManager.voices.first
    }

    private var extraBuiltInVoices: [Voice] {
        guard let featured = featuredBuiltInVoice else { return voiceManager.voices }
        return voiceManager.voices.filter { $0.id != featured.id }
    }

    private var featuredAppleVoice: AVSpeechSynthesisVoice? {
        // If currently selected voice is Apple voice, show it first
        if TTSSettings.shared.engine == .apple,
           let selectedId = TTSSettings.shared.selectedAppleVoiceId.isEmpty ? nil : TTSSettings.shared.selectedAppleVoiceId,
           let selectedVoice = appleVoices.first(where: { $0.identifier == selectedId }) {
            return selectedVoice
        }
        // Otherwise show first enhanced voice, or just first voice
        return appleVoices.first(where: { $0.quality == .enhanced }) ?? appleVoices.first
    }

    private var extraAppleVoices: [AVSpeechSynthesisVoice] {
        guard let featured = featuredAppleVoice else { return appleVoices }
        return appleVoices.filter { $0.identifier != featured.identifier }
    }

    // Audio level meter component
    private var audioLevelMeter: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(styleManager.styledText("Level"))
                    .font(.caption)
                    .fontWeight(styleManager.boldWeight)
                    .foregroundColor(.secondary)

                Spacer()

                // dB value
                Text("\(Int(creationManager.recorder.audioLevel)) dB")
                    .font(.system(.caption, design: .monospaced))
                    .fontWeight(styleManager.boldWeight)
                    .foregroundColor(audioLevelColor)
            }

            // Visual level bars
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    // Background
                    Rectangle()
                        .fill(Color.gray.opacity(0.2))
                        .frame(height: 8)

                    // Level indicator
                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [.green, .yellow, .orange, .red],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: audioLevelWidth(in: geometry.size.width), height: 8)
                }
                .styledContainer(cornerRadius: 4)
            }
            .frame(height: 8)
        }
    }

    // Calculate the width of the audio level bar
    private func audioLevelWidth(in maxWidth: CGFloat) -> CGFloat {
        // Convert dB (-160 to 0) to percentage (0 to 1)
        // -60 dB is very quiet, 0 dB is max
        let minDb: Float = -60.0
        let maxDb: Float = 0.0
        let clampedLevel = max(minDb, min(maxDb, creationManager.recorder.audioLevel))
        let normalized = (clampedLevel - minDb) / (maxDb - minDb)
        return maxWidth * CGFloat(normalized)
    }

    // Get color based on audio level
    private var audioLevelColor: Color {
        let level = creationManager.recorder.audioLevel
        if level > -10 {
            return .red      // Very loud
        } else if level > -20 {
            return .orange   // Loud
        } else if level > -30 {
            return .yellow   // Medium
        } else {
            return .green    // Normal/quiet
        }
    }

    var body: some View {
        combinedLayout
            .navigationTitle("Voices")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                // Only add hamburger in neoBrutalism mode
                // In classic mode, DrawerNavigationView already provides one
                if let onHamburgerTap, styleManager.isNeo {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button(action: onHamburgerTap) {
                            Image(systemName: "line.3.horizontal")
                                .neoToolbarStyle()
                        }
                        .buttonStyle(.glass)
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    if styleManager.isNeo {
                        Button {
                            showingVoiceImporter = true
                        } label: {
                            Image(systemName: "plus")
                                .neoToolbarStyle()
                        }
                        .buttonStyle(.glass)
                    } else {
                        Button {
                            showingVoiceImporter = true
                        } label: {
                            Image(systemName: "plus")
                        }
                        .buttonStyle(.glass)
                    }
                }
            }
            .fileImporter(
                isPresented: $showingVoiceImporter,
                allowedContentTypes: [UTType.localVoicePackage, .zip],
                allowsMultipleSelection: false
            ) { result in
                handleVoiceImport(result: result)
            }
            .sheet(isPresented: $showingExportSheet) {
                if let url = exportedVoiceURL {
                    ShareSheet(activityItems: [url])
                }
            }
            .sheet(isPresented: $showingFilePicker) {
                AudioFilePicker(selectedURL: $creationManager.selectedAudioFile) { _ in
                    creationManager.audioSource = .upload
                    creationManager.autoAssignVoiceNameIfNeeded()
                }
            }
            .onAppear {
                voiceManager.loadVoices()
                loadAppleVoices()
                Task {
                    _ = await creationManager.recorder.checkMicrophonePermission()
                }
                creationManager.autoAssignVoiceNameIfNeeded()

                // Load file info if a file is already selected
                if let url = creationManager.selectedAudioFile {
                    getAudioFileInfo(url: url)
                }

                // Initialize previous encoding history for change detection
                previousEncodingHistory = creationManager.encodingHistory
            }
            .onDisappear {
                creationManager.cleanup()
                stopRecordingTimer()
                stopUploadedFilePlayback()
                uploadedFileError = nil

                // Cancel any voice preview or variant (generating or playing)
                ttsEngine.stopPlayback()
                generatingVoiceId = nil
                generatingVariantId = nil

                // Stop Apple voice playback
                appleSynthesizer.stopSpeaking(at: .immediate)
                playingAppleVoiceId = nil
            }
    }

    private var combinedLayout: some View {
        Group {
            if styleManager.isNeo {
                mainContentStack
                    .nbToast(manager: creationManager.toastManager)
                    .sheet(isPresented: $showSaveVariantDialog) {
                        saveVariantSheetContent
                    }
                    .sheet(isPresented: $showRenameDialog) {
                        renameSheetContent
                    }
                    .nbDialog(isPresented: $showDeleteConfirmation) {
                        deleteConfirmationDialogContent
                    }
            } else {
                mainContentStack
                    .alert("Save Voice", isPresented: $showSaveVariantDialog) {
                        saveVoiceAlert
                    } message: {
                        Text("Enter a name for this voice")
                    }
                    .alert("Rename Voice", isPresented: $showRenameDialog) {
                        renameVoiceAlert
                    } message: {
                        Text("Enter a new name for this voice")
                    }
                    .alert("Delete Voice", isPresented: $showDeleteConfirmation) {
                        deleteVoiceAlert
                    } message: {
                        deleteVoiceAlertMessage
                    }
            }
        }
        .alert(classicModeToastMessage ?? "", isPresented: $showClassicToast) {
            Button("OK", role: .cancel) { }
        }
        .alert("Persona Package", isPresented: $showingTypeMismatchAlert) {
            Button("Open Personas") {
                if let url = pendingPersonaImportURL {
                    NotificationCenter.default.post(
                        name: .navigateToTabWithImport,
                        object: nil,
                        userInfo: ["tab": AppTab.personas, "url": url]
                    )
                }
                pendingPersonaImportURL = nil
            }
            Button("Cancel", role: .cancel) {
                pendingPersonaImportURL = nil
            }
        } message: {
            Text("This is a persona package. Would you like to open Personas and import it there?")
        }
        .onReceive(NotificationCenter.default.publisher(for: .triggerImportInTab)) { notification in
            // Handle import trigger from cross-tab navigation - only if targeting voices
            if let userInfo = notification.userInfo,
               let url = userInfo["url"] as? URL,
               let targetTab = userInfo["targetTab"] as? AppTab,
               targetTab == .voices {
                handleVoiceImport(result: .success([url]))
            }
        }
        .onChange(of: creationManager.selectedAudioFile) { newValue in
            handleAudioFileChange(newValue)
        }
    }

    @ViewBuilder
    private var saveVoiceAlert: some View {
        TextField("Voice Name", text: $saveVoiceName)
        Button("Cancel", role: .cancel) {
            showSaveVariantDialog = false
        }
        Button("Save") {
            saveVariant()
            showSaveVariantDialog = false
        }
    }

    @ViewBuilder
    private var renameVoiceAlert: some View {
        TextField("Voice Name", text: $renameVoiceName)
        Button("Cancel", role: .cancel) {
            showRenameDialog = false
        }
        Button("Rename") {
            renameVoice()
            showRenameDialog = false
        }
    }

    @ViewBuilder
    private var deleteVoiceAlert: some View {
        Button("Cancel", role: .cancel) {
            showDeleteConfirmation = false
        }
        Button("Delete", role: .destructive) {
            deleteVoice()
            showDeleteConfirmation = false
        }
    }

    @ViewBuilder
    private var deleteVoiceAlertMessage: some View {
        if let voice = voiceToDelete {
            Text("Are you sure you want to delete '\(voice.displayName)'? This action cannot be undone.")
        }
    }

    private var mainContentStack: some View {
        Group {
            if styleManager.isNeo {
                neoVoicesContent
            } else {
                classicVoicesContent
            }
        }
        .overlay(alignment: .top) {
            // Voice preview toast overlay (for classic mode - neo uses NBToast)
            if let title = voicePreviewToastTitle, let message = voicePreviewToastMessage {
                VoicePreviewToast(title: title, message: message)
                    .padding(.top, 12)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .animation(.spring(response: 0.35, dampingFraction: 0.9), value: voicePreviewToastMessage)
            }
        }
    }

    // MARK: - Neo-Brutalism Content

    private var neoVoicesContent: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 16) {
                    if !heroHeaderDismissed {
                        heroHeader
                    }

                    // Record or Upload Your Voice
                    NBCard(type: .neutral) {
                        Text("Record or Upload Your Voice")
                            .font(.headline.weight(.bold))
                    } main: {
                        VStack(spacing: 16) {
                            recordingSection
                            uploadSection
                        }
                    } footer: {
                        Text("Record a sample or upload an audio file to create a custom voice.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    // Encoding Jobs
                    if !creationManager.encodingHistory.isEmpty {
                        NBCard(type: .neutral) {
                            Text("Encoding Jobs (\(creationManager.encodingHistory.count))")
                                .font(.headline.weight(.bold))
                        } main: {
                            VStack(spacing: 0) {
                                ForEach(Array(creationManager.encodingHistory.enumerated()), id: \.element.id) { index, job in
                                    encodingJobCard(job)
                                    if index < creationManager.encodingHistory.count - 1 {
                                        Divider()
                                            .padding(.vertical, 8)
                                    }
                                }
                            }
                        }
                    }

                    // Custom Voices
                    NBCard(type: .neutral) {
                        Text("Custom Voices (\(voiceManager.customVoices.count))")
                            .font(.headline.weight(.bold))
                    } main: {
                        if voiceManager.customVoices.isEmpty {
                            Text("Create your first custom voice by recording or uploading above.")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                                .padding(.vertical, 8)
                        } else {
                            VStack(spacing: 0) {
                                ForEach(Array(voiceManager.customVoices.enumerated()), id: \.element.id) { index, voice in
                                    voiceRowView(voice: voice, isCustom: true)
                                    if index < voiceManager.customVoices.count - 1 {
                                        Divider()
                                            .padding(.vertical, 8)
                                    }
                                }
                            }
                        }
                    } footer: {
                        Text("Your voices created from recordings or uploads.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    // Built-in Voices
                    NBCard(type: .neutral) {
                        Text("Built-in Voices (\(voiceManager.voices.count))")
                            .font(.headline.weight(.bold))
                    } main: {
                        if voiceManager.voices.isEmpty {
                            Text("Browse default voices to get started.")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                                .padding(.vertical, 8)
                        } else {
                            VStack(spacing: 0) {
                                if let featuredBuiltInVoice {
                                    voiceRowView(voice: featuredBuiltInVoice, isCustom: false)
                                }
                                if !extraBuiltInVoices.isEmpty {
                                    Divider()
                                        .padding(.vertical, 8)
                                    DisclosureGroup(isExpanded: $showBuiltInVoiceList) {
                                        ForEach(Array(extraBuiltInVoices.enumerated()), id: \.element.id) { index, voice in
                                            voiceRowView(voice: voice, isCustom: false)
                                            if index < extraBuiltInVoices.count - 1 {
                                                Divider()
                                                    .padding(.vertical, 8)
                                            }
                                        }
                                    } label: {
                                        Text(showBuiltInVoiceList ? "Hide other built-in voices" : "Show \(extraBuiltInVoices.count) more")
                                            .font(.footnote.weight(.semibold))
                                            .foregroundColor(.secondary)
                                    }
                                    .accentColor(styleManager.disclosureAccent)
                                }
                            }
                        }
                    } footer: {
                        Text("Pre-packaged voices included with the app.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    // Apple Voices
                    NBCard(type: .neutral) {
                        Text("Apple Voices (\(appleVoices.count))")
                            .font(.headline.weight(.bold))
                    } main: {
                        if appleVoices.isEmpty {
                            Text("No Apple voices available.")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                                .padding(.vertical, 8)
                        } else {
                            VStack(spacing: 0) {
                                if let featuredAppleVoice {
                                    appleVoiceRowView(voice: featuredAppleVoice)
                                }
                                if !extraAppleVoices.isEmpty {
                                    Divider()
                                        .padding(.vertical, 8)
                                    DisclosureGroup(isExpanded: $showAppleVoiceList) {
                                        ForEach(Array(extraAppleVoices.enumerated()), id: \.element.identifier) { index, voice in
                                            appleVoiceRowView(voice: voice)
                                            if index < extraAppleVoices.count - 1 {
                                                Divider()
                                                    .padding(.vertical, 8)
                                            }
                                        }
                                    } label: {
                                        Text(showAppleVoiceList ? "Hide other Apple voices" : "Show \(extraAppleVoices.count) more")
                                            .font(.footnote.weight(.semibold))
                                            .foregroundColor(.secondary)
                                    }
                                    .accentColor(styleManager.disclosureAccent)
                                }
                            }
                        }
                    } footer: {
                        Text("System voices provided by iOS.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .padding()
            }
            .background(styleManager.neoBackground)
            .onChange(of: creationManager.encodingHistory) { newHistory in
                handleEncodingHistoryChange(newHistory, proxy: proxy)
            }
        }
    }

    // MARK: - Classic Content

    private var classicVoicesContent: some View {
        ScrollViewReader { proxy in
            List {
                // Hero Banner
                if !heroHeaderDismissed {
                    Section {
                        heroHeader
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }
                }

                // Record or Upload Your Voice
                Section {
                    recordingSection
                    uploadSection
                } header: {
                    Text("Record or Upload")
                } footer: {
                    Text("Record a sample or upload an audio file to create a custom voice.")
                }

                // Encoding Jobs
                if !creationManager.encodingHistory.isEmpty {
                    Section {
                        ForEach(creationManager.encodingHistory) { job in
                            encodingJobCard(job)
                        }
                    } header: {
                        Text("Encoding Jobs")
                    }
                }

                // Custom Voices
                Section {
                    if voiceManager.customVoices.isEmpty {
                        Text("Create your first custom voice by recording or uploading above.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(voiceManager.customVoices) { voice in
                            voiceRowView(voice: voice, isCustom: true)
                        }
                    }
                } header: {
                    Text("Custom Voices")
                } footer: {
                    Text("Your voices created from recordings or uploads.")
                }

                // Built-in Voices
                Section {
                    if voiceManager.voices.isEmpty {
                        Text("Browse default voices to get started.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    } else {
                        if let featuredBuiltInVoice {
                            voiceRowView(voice: featuredBuiltInVoice, isCustom: false)
                        }
                        if !extraBuiltInVoices.isEmpty {
                            DisclosureGroup(isExpanded: $showBuiltInVoiceList) {
                                ForEach(extraBuiltInVoices) { voice in
                                    voiceRowView(voice: voice, isCustom: false)
                                }
                            } label: {
                                Text(showBuiltInVoiceList ? "Hide other built-in voices" : "Show \(extraBuiltInVoices.count) more")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundColor(.secondary)
                            }
                            .accentColor(styleManager.disclosureAccent)
                        }
                    }
                } header: {
                    Text("Built-in Voices")
                } footer: {
                    Text("Pre-packaged voices included with the app.")
                }

                // Apple Voices
                Section {
                    if appleVoices.isEmpty {
                        Text("No Apple voices available.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    } else {
                        if let featuredAppleVoice {
                            appleVoiceRowView(voice: featuredAppleVoice)
                        }
                        if !extraAppleVoices.isEmpty {
                            DisclosureGroup(isExpanded: $showAppleVoiceList) {
                                ForEach(extraAppleVoices, id: \.identifier) { voice in
                                    appleVoiceRowView(voice: voice)
                                }
                            } label: {
                                Text(showAppleVoiceList ? "Hide other Apple voices" : "Show \(extraAppleVoices.count) more")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundColor(.secondary)
                            }
                            .accentColor(styleManager.disclosureAccent)
                        }
                    }
                } header: {
                    Text("Apple Voices")
                } footer: {
                    Text("System voices provided by iOS.")
                }
            }
            .listStyle(.insetGrouped)
            .onChange(of: creationManager.encodingHistory) { newHistory in
                handleEncodingHistoryChange(newHistory, proxy: proxy)
            }
        }
    }

    private func handleEncodingHistoryChange(_ newHistory: [StoredEncoding], proxy: ScrollViewProxy) {
        for newJob in newHistory {
            if let response = newJob.response {
                let wasCompleted = previousEncodingHistory.first(where: { $0.id == newJob.id })?.response != nil

                if !wasCompleted {
                    expandedEncodingJobIds.insert(newJob.id)

                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        withAnimation(.easeInOut(duration: 0.5)) {
                            proxy.scrollTo("job_\(newJob.id)", anchor: .center)
                        }
                    }

                    print("📍 Auto-expanded and scrolled to completed job: \(newJob.voiceName)")
                }
            }
        }

        previousEncodingHistory = newHistory
    }

    private func handleAudioFileChange(_ newValue: URL?) {
        if let url = newValue {
            creationManager.autoAssignVoiceNameIfNeeded()
            getAudioFileInfo(url: url)
        } else {
            uploadedFileSize = nil
            uploadedFileDuration = nil
            uploadedFileError = nil
        }
    }

    private var neoBrutalismHeader: some View {
        HStack(alignment: .center) {
            // Hamburger button
            if let onHamburgerTap {
                NeoHamburgerButton(action: onHamburgerTap)
            } else {
                Color.clear.frame(width: 40, height: 40)
            }

            Spacer()

            Text("VOICES")
                .font(.headline.weight(.black))
                .padding(.horizontal)
                .padding(.vertical, 4)
                .background(Color.black)
                .foregroundColor(.white)

            Spacer()

            // Import button
            Button {
                showingVoiceImporter = true
            } label: {
                Image(systemName: "square.and.arrow.down")
                    .neoToolbarStyle()
            }
        }
        .padding()
        .background(styleManager.neoBackground)
        .overlay(Rectangle().frame(height: 2).foregroundColor(.black), alignment: .bottom)
    }

    private var heroHeader: some View {
        TabHeroBanner(storageKey: "voices_hero_dismissed", banner: .voiceClone)
    }

    // MARK: - Subviews

    private var voiceNameControl: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(styleManager.styledText("Voice Name"))
                .font(styleManager.sectionHeaderFont)
                .foregroundColor(styleManager.primaryTextColor)

            HStack(spacing: 12) {
                Text(creationManager.voiceName.isEmpty ? "Generating name..." : creationManager.voiceName)
                    .font(.body)
                    .fontWeight(styleManager.boldWeight)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(styleManager.inputBackground)
                    .styledContainer(cornerRadius: 10)

                Button {
                    creationManager.randomizeVoiceName()
                    isEditingVoiceName = false
                } label: {
                    Image(systemName: "shuffle")
                    Text("Shuffle")
                }
                .font(.caption.weight(.semibold))
                .buttonStyle(.bordered)

                Button {
                    isEditingVoiceName.toggle()
                } label: {
                    Text(isEditingVoiceName ? "Done" : "Edit")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
            }

            if isEditingVoiceName {
                TextField("custom_voice_name", text: $creationManager.voiceName)
                    .textInputAutocapitalization(.never)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    .padding(12)
                    .background(styleManager.inputBackground)
                    .styledContainer(cornerRadius: 10)
                    .onChange(of: creationManager.voiceName) { _ in
                        creationManager.voiceNameWasManuallyEdited = true
                    }
            }
        }
        .opacity(showVoiceNameEditor ? 1 : 0)
        .frame(maxHeight: showVoiceNameEditor ? nil : 0)
    }

    private var recordingSection: some View {
        VStack(spacing: 16) {
            // Main recording button - show when no recording OR currently recording
            if creationManager.recorder.recordedAudioURL == nil || creationManager.recorder.isRecording {
                Button(action: {
                    if creationManager.recorder.isRecording {
                        stopRecordingTimer()
                        creationManager.recorder.stopRecording()
                        creationManager.vibrateForRecordingStop()
                    } else {
                        creationManager.autoAssignVoiceNameIfNeeded()
                        creationManager.audioSource = .record
                        Task {
                            // Vibrate to indicate recording start
                            creationManager.vibrateForRecordingStart()
                            // Start recording
                            await creationManager.recorder.startRecording()
                            startRecordingTimer()
                        }
                    }
                }) {
                    HStack(spacing: 12) {
                        Image(systemName: creationManager.recorder.isRecording ? "stop.fill" : "mic.fill")
                        Text(styleManager.styledText(creationManager.recorder.isRecording ? "Stop Recording" : "Start Recording"))
                            .fontWeight(.black)
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                }
                .styledButton(tint: creationManager.recorder.isRecording ? .red : .blue)
                .disabled(creationManager.selectedAudioFile != nil && !creationManager.recorder.isRecording)
                .opacity((creationManager.selectedAudioFile != nil && !creationManager.recorder.isRecording) ? 0.5 : 1.0)
            }

            // Recording status and playback
            if creationManager.recorder.isRecording {
                VStack(spacing: 12) {
                    HStack {
                        Circle()
                            .fill(Color.red)
                            .frame(width: 12, height: 12)
                            .opacity(0.8)
                        Text(styleManager.styledText("Recording..."))
                            .font(styleManager.subheadlineBoldFont)
                            .foregroundColor(.secondary)
                        Spacer()
                        Text(formatDuration(creationManager.recorder.recordingDuration))
                            .font(.system(.title2, design: .monospaced))
                            .fontWeight(styleManager.boldWeight)
                            .foregroundColor(creationManager.recorder.recordingDuration >= 55 ? .red : .primary)
                    }

                    // Audio level meter
                    audioLevelMeter

                    if creationManager.recorder.recordingDuration >= 55 {
                        Text("Auto-stop at \(Int(maxRecordingDuration)) seconds")
                            .font(.caption)
                            .foregroundColor(.orange)
                    }
                }
                .padding()
                .background(styleManager.inputBackground)
                .styledContainer()
            }

            if creationManager.recorder.recordedAudioURL != nil && !creationManager.recorder.isRecording {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                        Text("Recording complete!")
                            .font(.subheadline)
                            .fontWeight(.semibold)
                        Spacer()
                        Text(formatDuration(creationManager.recorder.recordingDuration))
                            .font(.system(.body, design: .monospaced))
                            .fontWeight(styleManager.boldWeight)
                    }

                    HStack(spacing: 12) {
                        Button {
                            if creationManager.isPlayingRecording {
                                creationManager.stopPlayback()
                            } else {
                                creationManager.playRecording()
                            }
                        } label: {
                            Label(
                                creationManager.isPlayingRecording ? "Stop" : "Play",
                                systemImage: creationManager.isPlayingRecording ? "stop.circle.fill" : "play.circle.fill"
                            )
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 4)
                        }
                        .styledButton(tint: creationManager.isPlayingRecording ? .red : .blue)

                        Button {
                            // Stop playback if playing
                            if creationManager.isPlayingRecording {
                                creationManager.stopPlayback()
                            }
                            Task {
                                // Vibrate to indicate recording start
                                creationManager.vibrateForRecordingStart()
                                // Start recording
                                await creationManager.retakeRecording()
                                startRecordingTimer()
                            }
                        } label: {
                            Label("Retake", systemImage: "mic.circle")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 4)
                        }
                        .styledButton(classicStyle: .bordered, tint: .orange)
                    }

                    inlineEncodeButton(label: "Encode This Voice")

                    Button(role: .destructive) {
                        stopRecordingTimer()
                        if creationManager.isPlayingRecording {
                            creationManager.stopPlayback()
                        }
                        creationManager.clearRecording()
                    } label: {
                        Text("Clear recording")
                            .font(.caption)
                            .underline()
                    }
                    .buttonStyle(.borderless)
                    .tint(.red)
                }
                .padding()
                .background(styleManager.inputBackground)
                .styledContainer()
            }

            if let error = creationManager.recorder.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundColor(.red)
            }
        }
    }

    private var uploadSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(styleManager.styledText("Upload an Audio Sample"))
                .font(styleManager.sectionHeaderFont)
                .foregroundColor(.primary)

            if let fileURL = creationManager.selectedAudioFile {
                // Show selected file
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                        Text("File selected!")
                            .font(.subheadline)
                            .fontWeight(.semibold)
                    }

                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "waveform.circle.fill")
                            .font(.title2)
                            .foregroundColor(.primary)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(fileURL.lastPathComponent)
                                .font(styleManager.subheadlineBoldFont)
                                .fontWeight(styleManager.mediumWeight)
                                .lineLimit(1)

                            HStack(spacing: 8) {
                                if let fileSize = uploadedFileSize {
                                    Text(fileSize)
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                if let duration = uploadedFileDuration {
                                    Text("•")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                    Text(formatDuration(duration))
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                            }
                        }

                        Spacer()

                        // Play/Stop button
                        Button {
                            if isPlayingUploadedFile {
                                stopUploadedFilePlayback()
                            } else {
                                playUploadedFile()
                            }
                        } label: {
                            HStack(spacing: 2) {
                                Image(systemName: isPlayingUploadedFile ? "stop.fill" : "play.fill")
                                Text(styleManager.styledText(isPlayingUploadedFile ? "Stop" : "Play"))
                                    .fontWeight(styleManager.boldWeight)
                            }
                            .font(styleManager.buttonCaptionFont)
                        }
                        .styledButton(neoType: .neutral, classicStyle: .bordered)

                        // Clear button
                        Button {
                            stopUploadedFilePlayback()
                            creationManager.selectedAudioFile = nil
                            uploadedFileSize = nil
                            uploadedFileDuration = nil
                            uploadedFileError = nil
                        } label: {
                            HStack(spacing: 2) {
                                Image(systemName: "xmark")
                                Text(styleManager.styledText("Clear"))
                                    .fontWeight(styleManager.boldWeight)
                            }
                            .font(styleManager.buttonCaptionFont)
                        }
                        .styledButton(neoType: .neutral, classicStyle: .bordered, tint: .red)
                    }

                    inlineEncodeButton(label: "Encode Uploaded Voice")
                }
                .padding()
                .background(styleManager.inputBackground)
                .styledContainer()
            } else {
                // Main upload button
                Button(action: { showingFilePicker = true }) {
                    HStack(spacing: 12) {
                        Image(systemName: "arrow.up.doc.fill")
                        Text(styleManager.styledText("Upload Audio File"))
                            .fontWeight(.black)
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                }
                .styledButton()
                .disabled(creationManager.recorder.isRecording || creationManager.recorder.recordedAudioURL != nil)
                .opacity((creationManager.recorder.isRecording || creationManager.recorder.recordedAudioURL != nil) ? 0.5 : 1.0)

                Text(styleManager.styledText("Supports .wav, .mp3, .m4a"))
                    .font(.caption)
                    .foregroundColor(.secondary)

                // Import from .localvoice file link
                Button {
                    showingVoiceImporter = true
                } label: {
                    HStack(spacing: 4) {
                        Text(styleManager.styledText("Or"))
                            .foregroundColor(.secondary)
                        Text(styleManager.styledText("import"))
                            .foregroundColor(.accentColor)
                        Text(styleManager.styledText("from .localvoice file"))
                            .foregroundColor(.secondary)
                    }
                    .font(.caption)
                }
                .buttonStyle(.plain)
            }

            // Show upload error if any
            if let error = uploadedFileError {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.red)
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.red)
                }
                .padding()
                .background(Color.red.opacity(0.1))
                .styledContainer(borderColor: .red, cornerRadius: 8)
            }
        }
    }

    @ViewBuilder
    private func inlineEncodeButton(label: String = "Encode Voice") -> some View {
        Button(action: creationManager.encodeVoice) {
            HStack {
                if creationManager.isEncoding {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle())
                } else {
                    Image(systemName: "waveform.and.mic")
                }
                Text(styleManager.styledText(creationManager.isEncoding ? "Encoding..." : label))
                    .fontWeight(styleManager.boldWeight)
            }
            .frame(maxWidth: .infinity)
            .padding()
        }
        .styledButton()
        .disabled(creationManager.isEncoding || !creationManager.canEncode)
    }

    private func encodingJobCard(_ job: StoredEncoding) -> some View {
        let isExpanded = expandedEncodingJobIds.contains(job.id)

        return VStack(alignment: .leading, spacing: 0) {
            jobCardHeader(job: job, isExpanded: isExpanded)

            if isExpanded {
                jobCardExpandedDetails(job: job)
            }
        }
        .id("job_\(job.id)")
    }

    private func jobCardHeader(job: StoredEncoding, isExpanded: Bool) -> some View {
        Button {
            withAnimation {
                if isExpanded {
                    expandedEncodingJobIds.remove(job.id)
                } else {
                    expandedEncodingJobIds.insert(job.id)
                }
            }
        } label: {
            HStack(alignment: .center, spacing: 12) {
                Circle()
                    .fill(statusColor(for: job))
                    .frame(width: 10, height: 10)

                VStack(alignment: .leading, spacing: 4) {
                    Text(job.voiceName)
                        .font(styleManager.subheadlineBoldFont)
                        .fontWeight(styleManager.mediumWeight)
                        .foregroundColor(.primary)

                    jobCardStatusText(job: job)
                }

                Spacer()

                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .buttonStyle(.plain)
    }

    private func jobCardStatusText(job: StoredEncoding) -> some View {
        HStack(spacing: 8) {
            Text(jobStatusText(for: job))
                .font(.caption)
                .foregroundColor(statusColor(for: job))

            if let response = job.response {
                Text("•")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text("\(response.variants.count) variants")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }

    private func jobCardExpandedDetails(job: StoredEncoding) -> some View {
        Group {
            Divider()

            VStack(alignment: .leading, spacing: 12) {
                jobCardCreationDate(job: job)
                jobCardContent(job: job)
                jobCardDeleteButton(job: job)
            }
        }
    }

    private func jobCardCreationDate(job: StoredEncoding) -> some View {
        HStack {
            Text("Created:")
                .font(.caption)
                .foregroundColor(.secondary)
            Text(job.createdAt.formatted(date: .abbreviated, time: .shortened))
                .font(.caption)
                .foregroundColor(.primary)
        }
    }

    @ViewBuilder
    private func jobCardContent(job: StoredEncoding) -> some View {
        if let response = job.response {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(response.variants) { variant in
                    variantRow(variant: variant, jobId: job.id, jobVoiceName: job.voiceName)
                }
            }
            .padding(.vertical, 4)
        } else if let error = job.errorMessage {
            Text(error)
                .font(.caption)
                .foregroundColor(.red)
                .padding(.vertical, 4)
        } else {
            HStack(spacing: 8) {
                ProgressView()
                    .scaleEffect(0.8)
                Text("Processing... this can take a minute")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(.vertical, 4)
        }
    }

    private func jobCardDeleteButton(job: StoredEncoding) -> some View {
        Button(role: .destructive) {
            creationManager.deleteEncodingHistoryEntry(id: job.id)
        } label: {
            Text(styleManager.styledText("Delete Job"))
                .font(.caption)
                .underline()
        }
        .buttonStyle(.borderless)
        .tint(.red)
    }

    private func jobStatusText(for job: StoredEncoding) -> String {
        if job.response != nil {
            return "Completed"
        } else if job.errorMessage != nil {
            return "Failed"
        } else {
            return job.status
        }
    }

    private func variantRow(variant: VoiceVariant, jobId: UUID, jobVoiceName: String) -> some View {
        let uniqueVariantId = "\(jobId.uuidString)_\(variant.id)"
        let isSaved = savedVariantIds.contains(uniqueVariantId)
        let isGenerating = generatingVariantId == uniqueVariantId

        return HStack(spacing: 12) {
            // Variant label
            Text(variant.displayLabel)
                .font(styleManager.subheadlineBoldFont)
                .frame(maxWidth: .infinity, alignment: .leading)

            // Play button - 2 states: idle or loading (click to cancel)
            Button {
                playVariant(variant, jobId: jobId)
            } label: {
                HStack(spacing: 2) {
                    if isGenerating {
                        ProgressView()
                            .scaleEffect(0.7)
                    } else {
                        Image(systemName: "play.fill")
                    }
                    Text(styleManager.styledText(isGenerating ? "Stop" : "Play"))
                        .fontWeight(styleManager.boldWeight)
                }
                .font(styleManager.buttonCaptionFont)
            }
            .styledButton(neoType: .neutral, classicStyle: .bordered)

            // Save button
            Button {
                if !isSaved {
                    variantToSave = variant
                    variantToSaveJobId = jobId
                    saveVoiceName = jobVoiceName
                    showSaveVariantDialog = true
                }
            } label: {
                HStack(spacing: 2) {
                    Image(systemName: isSaved ? "checkmark" : "square.and.arrow.down")
                    Text(styleManager.styledText(isSaved ? "Saved" : "Save"))
                        .fontWeight(styleManager.boldWeight)
                }
                .font(styleManager.buttonCaptionFont)
            }
            .styledButton()
            .disabled(isSaved)
            .opacity(isSaved ? 0.6 : 1.0)
        }
        .padding(.vertical, 4)
    }

    private var saveVariantSheetContent: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("Enter a name for this custom voice")
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                TextField("Voice Name", text: $saveVoiceName)
                    .padding(12)
                    .background(styleManager.currentNeoColor.theme.bw)
                    .border(Color.black, width: 2)
                    .textInputAutocapitalization(.words)

                Spacer()
            }
            .padding()
            .background(styleManager.currentNeoColor.theme.background)
            .navigationTitle("Save Voice")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        showSaveVariantDialog = false
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saveVariant()
                        showSaveVariantDialog = false
                    }
                    .fontWeight(.bold)
                }
            }
        }
        .presentationDetents([.height(200)])
    }

    private var renameSheetContent: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("Enter a new name for this voice")
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                TextField("Voice Name", text: $renameVoiceName)
                    .padding(12)
                    .background(styleManager.currentNeoColor.theme.bw)
                    .border(Color.black, width: 2)
                    .textInputAutocapitalization(.words)

                Spacer()
            }
            .padding()
            .background(styleManager.currentNeoColor.theme.background)
            .navigationTitle("Rename Voice")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        showRenameDialog = false
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Rename") {
                        renameVoice()
                        showRenameDialog = false
                    }
                    .fontWeight(.bold)
                }
            }
        }
        .presentationDetents([.height(200)])
    }

    private var deleteConfirmationDialogContent: some View {
        VStack(spacing: 0) {
            NBDialogHeader {
                NBDialogTitle("Delete Voice")
                if let voice = voiceToDelete {
                    NBDialogDescription("Are you sure you want to delete '\(voice.displayName)'? This action cannot be undone.")
                }
            }

            NBDialogFooter {
                Button("Cancel") {
                    withAnimation {
                        showDeleteConfirmation = false
                    }
                }
                .buttonStyle(.neoBrutalism(type: .neutral))

                Button("Delete") {
                    deleteVoice()
                    withAnimation {
                        showDeleteConfirmation = false
                    }
                }
                .buttonStyle(.neoBrutalism(variant: .reverse))
            }
        }
    }

    private func statusColor(for job: StoredEncoding) -> Color {
        if job.response != nil {
            return .green
        }
        if job.errorMessage != nil {
            return .red
        }
        return .secondary
    }

    private func voiceRowView(voice: Voice, isCustom: Bool) -> some View {
        let isSelected = ttsSettings.engine == .custom && voiceManager.selectedVoice?.id == voice.id

        return HStack(spacing: 12) {
            // Selection indicator (visual only)
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundColor(isSelected ? styleManager.selectionAccent : .secondary)

            // Voice name
            Text(voice.displayName)
                .font(styleManager.bodyBoldFont)
                .fontWeight(styleManager.boldWeight)

            Spacer()

            // Play/Stop Button - 2 states: idle or generating/playing
            let isGenerating = generatingVoiceId == voice.id
            Button {
                playVoicePreview(voice)
            } label: {
                HStack(spacing: 2) {
                    if isGenerating {
                        ProgressView()
                            .scaleEffect(0.7)
                    } else {
                        Image(systemName: "play.fill")
                    }
                    Text(styleManager.styledText(isGenerating ? "Stop" : "Play"))
                        .fontWeight(styleManager.boldWeight)
                }
                .font(styleManager.buttonCaptionFont)
            }
            .styledButton(neoType: .neutral, classicStyle: .bordered)

            // Actions Menu (only for custom voices)
            if isCustom {
                Menu {
                    Button {
                        voiceToRename = voice
                        renameVoiceName = voice.displayName
                        showRenameDialog = true
                    } label: {
                        Label("Rename", systemImage: "pencil")
                    }

                    Button {
                        exportVoice(voice)
                    } label: {
                        Label("Export", systemImage: "square.and.arrow.up")
                    }

                    Divider()

                    Button(role: .destructive) {
                        voiceToDelete = voice
                        showDeleteConfirmation = true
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
        }
        .contentShape(Rectangle())
        .onTapGesture {
            // Select this voice
            TTSSettings.shared.engine = .custom
            voiceManager.selectedVoice = voice
            TTSSettings.shared.selectedVoiceId = voice.voice_name
            print("✅ Selected \(isCustom ? "custom" : "built-in") voice: \(voice.displayName), switched engine to Custom")
        }
        .contextMenu {
            if isCustom {
                Button {
                    voiceToRename = voice
                    renameVoiceName = voice.displayName
                    showRenameDialog = true
                } label: {
                    Label("Rename", systemImage: "pencil")
                }

                Button {
                    exportVoice(voice)
                } label: {
                    Label("Export", systemImage: "square.and.arrow.up")
                }

                Divider()

                Button(role: .destructive) {
                    voiceToDelete = voice
                    showDeleteConfirmation = true
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
        }
    }

    private func appleVoiceRowView(voice: AVSpeechSynthesisVoice) -> some View {
        let isSelected = ttsSettings.engine == .apple && ttsSettings.selectedAppleVoiceId == voice.identifier
        let isPlaying = playingAppleVoiceId == voice.identifier

        return HStack(spacing: 12) {
            // Selection indicator (visual only)
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundColor(isSelected ? styleManager.selectionAccent : .secondary)

            // Voice info
            VStack(alignment: .leading, spacing: 2) {
                Text(voice.name)
                    .font(styleManager.bodyBoldFont)
                    .fontWeight(styleManager.boldWeight)

                Text("\(voice.language) • \(voice.quality == .enhanced ? "Enhanced" : "Default")")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Spacer()

            // Play/Stop Button
            Button {
                playAppleVoicePreview(voice)
            } label: {
                HStack(spacing: 2) {
                    Image(systemName: isPlaying ? "stop.fill" : "play.fill")
                    Text(styleManager.styledText(isPlaying ? "Stop" : "Play"))
                        .fontWeight(styleManager.boldWeight)
                }
                .font(styleManager.buttonCaptionFont)
            }
            .styledButton(neoType: .neutral, classicStyle: .bordered)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            // Select this Apple voice
            TTSSettings.shared.engine = .apple
            TTSSettings.shared.selectedAppleVoiceId = voice.identifier
            print("✅ Selected Apple voice: \(voice.name), switched engine to Apple TTS")
        }
    }

}

// MARK: - Voice Preview Toast

@available(iOS 18.0, *)
private struct VoicePreviewToast: View {
    let title: String
    let message: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundColor(.white.opacity(0.8))

            Text(message)
                .font(.subheadline)
                .foregroundColor(.white)
                .multilineTextAlignment(.leading)
                .lineLimit(3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.ultraThinMaterial)
        .background(Color.black.opacity(0.7))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.horizontal)
    }
}
