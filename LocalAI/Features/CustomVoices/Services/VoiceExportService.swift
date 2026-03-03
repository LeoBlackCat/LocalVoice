//
//  VoiceExportService.swift
//  LocalVoice
//
//  Service for exporting custom voices to .localvoice packages
//

import Foundation

@available(iOS 18.0, *)
class VoiceExportService {

    static let shared = VoiceExportService()

    private let packageService = LocalVoicePackageService.shared
    private let fileManager = FileManager.default

    private init() {}

    // MARK: - Export

    /// Export a voice to a .localvoice package
    /// - Parameter voice: The voice to export
    /// - Returns: URL to the created .localvoice file in temp directory
    func exportVoice(_ voice: Voice) throws -> URL {
        print("📦 [VoiceExportService] Exporting voice: \(voice.voice_name)")

        // Create temp directory for package contents
        let tempDir = try packageService.createTempDirectory()

        do {
            // Write manifest
            let manifest = LocalVoiceManifest.voice()
            try packageService.writeManifest(manifest, to: tempDir)

            // Create voice export data
            let voiceData = VoiceExportData(from: voice)

            // Write voice data
            try packageService.writeJSON(voiceData, to: tempDir, filename: LocalVoicePackageFiles.voiceData)

            // Create the package
            let packageURL = try packageService.createPackage(
                from: tempDir,
                packageName: sanitizeFilename(voice.voice_name)
            )

            // Clean up temp directory
            packageService.cleanupTempDirectory(tempDir)

            print("✅ [VoiceExportService] Exported to: \(packageURL.lastPathComponent)")
            return packageURL

        } catch {
            // Clean up on failure
            packageService.cleanupTempDirectory(tempDir)
            print("❌ [VoiceExportService] Export failed: \(error)")
            throw LocalVoicePackageError.exportFailed(underlying: error)
        }
    }

    /// Export a voice with additional metadata (for custom voices)
    /// - Parameters:
    ///   - voice: The voice to export
    ///   - variantLabel: The variant label (single, beginning, etc.)
    ///   - createdAt: When the voice was created
    ///   - sourceDuration: Original audio duration
    /// - Returns: URL to the created .localvoice file
    func exportVoice(
        _ voice: Voice,
        variantLabel: String?,
        createdAt: Date?,
        sourceDuration: Double?
    ) throws -> URL {
        print("📦 [VoiceExportService] Exporting voice with metadata: \(voice.voice_name)")

        let tempDir = try packageService.createTempDirectory()

        do {
            // Write manifest
            let manifest = LocalVoiceManifest.voice()
            try packageService.writeManifest(manifest, to: tempDir)

            // Create voice export data with metadata
            let voiceData = VoiceExportData(
                from: voice,
                variantLabel: variantLabel,
                createdAt: createdAt,
                sourceDuration: sourceDuration
            )

            // Write voice data
            try packageService.writeJSON(voiceData, to: tempDir, filename: LocalVoicePackageFiles.voiceData)

            // Create the package
            let packageURL = try packageService.createPackage(
                from: tempDir,
                packageName: sanitizeFilename(voice.voice_name)
            )

            packageService.cleanupTempDirectory(tempDir)

            print("✅ [VoiceExportService] Exported to: \(packageURL.lastPathComponent)")
            return packageURL

        } catch {
            packageService.cleanupTempDirectory(tempDir)
            print("❌ [VoiceExportService] Export failed: \(error)")
            throw LocalVoicePackageError.exportFailed(underlying: error)
        }
    }

    // MARK: - Helpers

    /// Sanitize a filename for use in the file system
    private func sanitizeFilename(_ name: String) -> String {
        let invalidChars = CharacterSet(charactersIn: "/\\:*?\"<>|")
        let sanitized = name.components(separatedBy: invalidChars).joined(separator: "_")
        return sanitized.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
