//
//  PersonaExportService.swift
//  LocalVoice
//
//  Service for exporting personas to .localvoice packages
//

import Foundation

@available(iOS 18.0, *)
class PersonaExportService {

    static let shared = PersonaExportService()

    private let packageService = LocalVoicePackageService.shared

    private init() {}

    // MARK: - Export

    /// Export a persona to a .localvoice package
    /// - Parameters:
    ///   - persona: The persona to export
    ///   - database: PersonaDatabase instance
    ///   - progressCallback: Optional callback for progress updates (0.0 to 1.0)
    /// - Returns: URL to the created .localvoice file in temp directory
    func exportPersona(
        _ persona: StoredPersona,
        database: PersonaDatabase,
        progressCallback: ((Double, String) -> Void)? = nil
    ) async throws -> URL {
        print("📦 [PersonaExportService] Exporting persona: \(persona.displayName)")

        progressCallback?(0.1, "Preparing export...")

        // Create temp directory for package contents
        let tempDir = try packageService.createTempDirectory()

        do {
            // Write manifest
            progressCallback?(0.15, "Writing manifest...")
            let manifest = LocalVoiceManifest.persona(embeddingDimension: 384)
            try packageService.writeManifest(manifest, to: tempDir)

            // Write persona metadata
            progressCallback?(0.2, "Writing persona data...")
            let personaData = PersonaExportData(from: persona)
            try packageService.writeJSON(personaData, to: tempDir, filename: LocalVoicePackageFiles.personaData)

            // Fetch chunks with embeddings
            progressCallback?(0.3, "Fetching chunks...")
            let chunksWithEmbeddings = try await database.getPersonaChunksWithEmbeddings(personaId: persona.id)

            print("📦 [PersonaExportService] Found \(chunksWithEmbeddings.count) chunks with embeddings")

            // Write chunks
            progressCallback?(0.5, "Writing chunks...")
            let chunkExportData = chunksWithEmbeddings.map { ChunkExportData(from: $0.chunk) }
            let chunksContainer = ChunksExportContainer(chunks: chunkExportData)
            try packageService.writeJSON(chunksContainer, to: tempDir, filename: LocalVoicePackageFiles.chunksData)

            // Write embeddings as binary
            progressCallback?(0.7, "Writing embeddings...")
            let embeddings = chunksWithEmbeddings.map { $0.embedding }
            try packageService.writeEmbeddings(embeddings, to: tempDir)

            // Create the package
            progressCallback?(0.9, "Creating package...")
            let packageURL = try packageService.createPackage(
                from: tempDir,
                packageName: sanitizeFilename(persona.displayName)
            )

            // Clean up temp directory
            packageService.cleanupTempDirectory(tempDir)

            progressCallback?(1.0, "Export complete")
            print("✅ [PersonaExportService] Exported to: \(packageURL.lastPathComponent)")
            return packageURL

        } catch {
            // Clean up on failure
            packageService.cleanupTempDirectory(tempDir)
            print("❌ [PersonaExportService] Export failed: \(error)")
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
