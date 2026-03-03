//
//  VoiceImportService.swift
//  LocalVoice
//
//  Service for importing voices from .localvoice packages
//

import Foundation

@available(iOS 18.0, *)
class VoiceImportService {

    static let shared = VoiceImportService()

    private let packageService = LocalVoicePackageService.shared
    private let fileManager = FileManager.default

    private init() {}

    // MARK: - Import

    /// Import a voice from a .localvoice package
    /// - Parameters:
    ///   - url: URL to the .localvoice file
    ///   - voiceManager: VoiceManager to save the imported voice
    /// - Returns: Import result with the voice and any renaming info
    func importVoice(from url: URL, voiceManager: VoiceManager) throws -> VoiceImportResult {
        print("📦 [VoiceImportService] Importing voice from: \(url.lastPathComponent)")

        // Start security-scoped access if needed
        let gotAccess = url.startAccessingSecurityScopedResource()
        defer {
            if gotAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }

        // Extract package
        let extractedDir = try packageService.extractPackage(at: url)
        defer {
            packageService.cleanupTempDirectory(extractedDir)
        }

        // Read and validate manifest
        let manifest = try packageService.readManifest(from: extractedDir)
        try packageService.validatePackageType(manifest, expected: .voice)

        // Read voice data
        let voiceData = try packageService.readJSON(
            VoiceExportData.self,
            from: extractedDir,
            filename: LocalVoicePackageFiles.voiceData
        )

        // Validate voice data
        guard !voiceData.codes.isEmpty else {
            throw LocalVoicePackageError.corruptedData("Voice has no codes")
        }

        guard voiceData.numCodes == voiceData.codes.count else {
            throw LocalVoicePackageError.corruptedData(
                "Code count mismatch: num_codes=\(voiceData.numCodes), actual=\(voiceData.codes.count)"
            )
        }

        // Check for name collision and get unique name
        let originalName = voiceData.voiceName
        let finalName = voiceManager.nextAvailableCustomVoiceName(for: originalName)
        let wasRenamed = finalName != originalName

        if wasRenamed {
            print("⚠️ [VoiceImportService] Name collision, renamed: \(originalName) → \(finalName)")
        }

        // Create CustomVoice for saving
        let customVoice = CustomVoice(
            from: VoiceVariant(
                label: voiceData.variantLabel ?? "single",
                start: 0,
                end: voiceData.sourceDuration ?? 0,
                transcript: voiceData.refText,
                num_codes: voiceData.numCodes,
                duration_seconds: voiceData.sourceDuration ?? 0,
                codes: voiceData.codes
            ),
            voiceName: finalName,
            createdAt: voiceData.createdAt ?? Date()
        )

        // Save the voice
        voiceManager.saveCustomVoice(customVoice)

        // Get the saved voice
        let savedVoice = Voice(
            voice_name: finalName,
            ref_text: voiceData.refText,
            codes: voiceData.codes,
            num_codes: voiceData.numCodes
        )

        print("✅ [VoiceImportService] Imported voice: \(finalName)")

        return VoiceImportResult(
            voice: savedVoice,
            wasRenamed: wasRenamed,
            originalName: wasRenamed ? originalName : nil
        )
    }

    /// Preview voice data from a package without importing
    /// - Parameter url: URL to the .localvoice file
    /// - Returns: The voice export data from the package
    func previewVoice(from url: URL) throws -> VoiceExportData {
        print("👁️ [VoiceImportService] Previewing voice from: \(url.lastPathComponent)")

        let gotAccess = url.startAccessingSecurityScopedResource()
        defer {
            if gotAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }

        let extractedDir = try packageService.extractPackage(at: url)
        defer {
            packageService.cleanupTempDirectory(extractedDir)
        }

        // Read and validate manifest
        let manifest = try packageService.readManifest(from: extractedDir)
        try packageService.validatePackageType(manifest, expected: .voice)

        // Read voice data
        let voiceData = try packageService.readJSON(
            VoiceExportData.self,
            from: extractedDir,
            filename: LocalVoicePackageFiles.voiceData
        )

        return voiceData
    }

    /// Check if a URL is a valid voice package
    /// - Parameter url: URL to check
    /// - Returns: True if it's a valid voice .localvoice package
    func isValidVoicePackage(_ url: URL) -> Bool {
        guard packageService.isLocalVoicePackage(url) else {
            return false
        }

        do {
            let packageType = try packageService.getPackageType(at: url)
            return packageType == .voice
        } catch {
            return false
        }
    }
}
