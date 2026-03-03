//
//  PersonaImportService.swift
//  LocalVoice
//
//  Service for importing personas from .localvoice packages
//

import Foundation

@available(iOS 18.0, *)
class PersonaImportService {

    static let shared = PersonaImportService()

    private let packageService = LocalVoicePackageService.shared
    private let embeddingDimension = 384

    private init() {}

    // MARK: - Import

    /// Import a persona from a .localvoice package
    /// - Parameters:
    ///   - url: URL to the .localvoice file
    ///   - database: PersonaDatabase instance
    ///   - progressCallback: Optional callback for progress updates (0.0 to 1.0)
    /// - Returns: Import result with the persona ID and any renaming info
    func importPersona(
        from url: URL,
        database: PersonaDatabase,
        progressCallback: ((Double, String) -> Void)? = nil
    ) async throws -> PersonaImportResult {
        print("📦 [PersonaImportService] Importing persona from: \(url.lastPathComponent)")

        progressCallback?(0.05, "Opening package...")

        // Start security-scoped access if needed
        let gotAccess = url.startAccessingSecurityScopedResource()
        defer {
            if gotAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }

        // Extract package
        progressCallback?(0.1, "Extracting package...")
        let extractedDir = try packageService.extractPackage(at: url)
        defer {
            packageService.cleanupTempDirectory(extractedDir)
        }

        // Read and validate manifest
        progressCallback?(0.15, "Validating package...")
        let manifest = try packageService.readManifest(from: extractedDir)
        try packageService.validatePackageType(manifest, expected: .persona)

        // Check embedding dimension
        if let manifestDimension = manifest.embeddingDimension,
           manifestDimension != embeddingDimension {
            throw LocalVoicePackageError.embeddingDimensionMismatch(
                expected: embeddingDimension,
                found: manifestDimension
            )
        }

        // Read persona data
        progressCallback?(0.2, "Reading persona data...")
        let personaData = try packageService.readJSON(
            PersonaExportData.self,
            from: extractedDir,
            filename: LocalVoicePackageFiles.personaData
        )

        // Validate persona data
        guard let sourceType = personaData.sourceTypeEnum,
              let sourceFormat = personaData.sourceFormatEnum else {
            throw LocalVoicePackageError.corruptedData("Invalid source type or format")
        }

        // Read chunks
        progressCallback?(0.3, "Reading chunks...")
        let chunksContainer = try packageService.readJSON(
            ChunksExportContainer.self,
            from: extractedDir,
            filename: LocalVoicePackageFiles.chunksData
        )

        guard chunksContainer.chunks.count == personaData.chunkCount else {
            throw LocalVoicePackageError.corruptedData(
                "Chunk count mismatch: expected \(personaData.chunkCount), found \(chunksContainer.chunks.count)"
            )
        }

        // Read embeddings
        progressCallback?(0.4, "Reading embeddings...")
        let embeddings = try packageService.readEmbeddings(
            from: extractedDir,
            chunkCount: chunksContainer.chunks.count,
            dimension: embeddingDimension
        )

        guard embeddings.count == chunksContainer.chunks.count else {
            throw LocalVoicePackageError.corruptedData(
                "Embedding count mismatch: expected \(chunksContainer.chunks.count), found \(embeddings.count)"
            )
        }

        // Check for name collision and get unique name
        progressCallback?(0.5, "Checking for conflicts...")
        let originalName = personaData.name
        let finalName = try await database.generateUniqueName(baseName: originalName)
        let wasRenamed = finalName != originalName

        if wasRenamed {
            print("⚠️ [PersonaImportService] Name collision, renamed: \(originalName) → \(finalName)")
        }

        // Also update display name if renamed
        let finalDisplayName: String
        if wasRenamed {
            // Extract the suffix that was added (e.g., " 2")
            let suffix = String(finalName.dropFirst(originalName.count))
            finalDisplayName = personaData.displayName + suffix
        } else {
            finalDisplayName = personaData.displayName
        }

        // Create persona in database
        progressCallback?(0.6, "Creating persona...")
        let personaId = try await database.createPersona(
            name: finalName,
            displayName: finalDisplayName,
            sourceType: sourceType,
            sourceFormat: sourceFormat,
            sourcePath: "imported:\(url.lastPathComponent)",
            messageCount: personaData.messageCount,
            chunkCount: personaData.chunkCount,
            bio: personaData.bio,
            speakingStyle: personaData.speakingStyle,
            systemPrompt: personaData.systemPrompt
        )

        // Store chunks with embeddings
        progressCallback?(0.7, "Storing chunks...")
        let chunkMetadata = chunksContainer.chunks.map { $0.toChunkMetadata() }
        try await database.storePersonaChunks(
            personaId: personaId,
            chunks: chunkMetadata,
            embeddings: embeddings
        )

        progressCallback?(1.0, "Import complete")
        print("✅ [PersonaImportService] Imported persona ID: \(personaId)")

        return PersonaImportResult(
            personaId: personaId,
            wasRenamed: wasRenamed,
            originalName: wasRenamed ? originalName : nil,
            displayName: finalDisplayName
        )
    }

    /// Preview persona data from a package without importing
    /// - Parameter url: URL to the .localvoice file
    /// - Returns: The persona export data from the package
    func previewPersona(from url: URL) throws -> PersonaExportData {
        print("👁️ [PersonaImportService] Previewing persona from: \(url.lastPathComponent)")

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
        try packageService.validatePackageType(manifest, expected: .persona)

        // Read persona data
        let personaData = try packageService.readJSON(
            PersonaExportData.self,
            from: extractedDir,
            filename: LocalVoicePackageFiles.personaData
        )

        return personaData
    }

    /// Check if a URL is a valid persona package
    /// - Parameter url: URL to check
    /// - Returns: True if it's a valid persona .localvoice package
    func isValidPersonaPackage(_ url: URL) -> Bool {
        guard packageService.isLocalVoicePackage(url) else {
            return false
        }

        do {
            let packageType = try packageService.getPackageType(at: url)
            return packageType == .persona
        } catch {
            return false
        }
    }
}
