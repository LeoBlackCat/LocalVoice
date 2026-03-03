//
//  LocalVoicePackage.swift
//  LocalVoice
//
//  Models for .localvoice package format (ZIP archive)
//

import Foundation
import UniformTypeIdentifiers

// MARK: - UTType Extension

extension UTType {
    /// Custom UTType for .localvoice package files (must match Info.plist UTExportedTypeDeclarations)
    static let localVoicePackage = UTType(exportedAs: "com.localvoice.package", conformingTo: .zip)
}

// MARK: - Package Type

/// The type of content in a .localvoice package
enum LocalVoicePackageType: String, Codable {
    case voice
    case persona
}

// MARK: - Manifest

/// Manifest file (manifest.json) at the root of a .localvoice package
struct LocalVoiceManifest: Codable {
    /// Type of package content
    let type: LocalVoicePackageType

    /// Package format version
    let version: String

    /// When the package was created
    let createdAt: Date

    /// App version that created the package
    let appVersion: String

    /// Embedding dimension (only for persona packages)
    let embeddingDimension: Int?

    /// Current package format version
    static let currentVersion = "1.0"

    /// Current app version
    static var currentAppVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }

    enum CodingKeys: String, CodingKey {
        case type
        case version
        case createdAt = "created_at"
        case appVersion = "app_version"
        case embeddingDimension = "embedding_dimension"
    }

    /// Create a manifest for a voice package
    static func voice() -> LocalVoiceManifest {
        LocalVoiceManifest(
            type: .voice,
            version: currentVersion,
            createdAt: Date(),
            appVersion: currentAppVersion,
            embeddingDimension: nil
        )
    }

    /// Create a manifest for a persona package
    static func persona(embeddingDimension: Int = 384) -> LocalVoiceManifest {
        LocalVoiceManifest(
            type: .persona,
            version: currentVersion,
            createdAt: Date(),
            appVersion: currentAppVersion,
            embeddingDimension: embeddingDimension
        )
    }
}

// MARK: - Package Errors

/// Errors that can occur when working with .localvoice packages
enum LocalVoicePackageError: LocalizedError {
    case invalidPackage(String)
    case unsupportedVersion(String)
    case typeMismatch(expected: LocalVoicePackageType, found: LocalVoicePackageType)
    case missingFile(String)
    case corruptedData(String)
    case fileAccessDenied(String)
    case exportFailed(underlying: Error)
    case importFailed(underlying: Error)
    case duplicateName(String)
    case databaseError(String)
    case embeddingDimensionMismatch(expected: Int, found: Int)

    var errorDescription: String? {
        switch self {
        case .invalidPackage(let reason):
            return "Invalid package: \(reason)"
        case .unsupportedVersion(let version):
            return "Unsupported package version: \(version)"
        case .typeMismatch(let expected, let found):
            return "Package type mismatch: expected \(expected.rawValue), found \(found.rawValue)"
        case .missingFile(let filename):
            return "Missing required file: \(filename)"
        case .corruptedData(let reason):
            return "Corrupted data: \(reason)"
        case .fileAccessDenied(let path):
            return "File access denied: \(path)"
        case .exportFailed(let underlying):
            return "Export failed: \(underlying.localizedDescription)"
        case .importFailed(let underlying):
            return "Import failed: \(underlying.localizedDescription)"
        case .duplicateName(let name):
            return "A voice or persona named '\(name)' already exists"
        case .databaseError(let reason):
            return "Database error: \(reason)"
        case .embeddingDimensionMismatch(let expected, let found):
            return "Embedding dimension mismatch: expected \(expected), found \(found)"
        }
    }
}

// MARK: - Package File Names

/// Standard file names within a .localvoice package
enum LocalVoicePackageFiles {
    static let manifest = "manifest.json"
    static let voiceData = "voice_data.json"
    static let personaData = "persona.json"
    static let chunksData = "chunks.json"
    static let embeddingsBinary = "embeddings.bin"
}
