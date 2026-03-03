//
//  LocalVoicePackageService.swift
//  LocalVoice
//
//  Service for creating and reading .localvoice packages (ZIP archives)
//

import Foundation
import ZIPFoundation

@available(iOS 18.0, *)
class LocalVoicePackageService {

    static let shared = LocalVoicePackageService()

    private let fileManager = FileManager.default
    private let jsonEncoder: JSONEncoder
    private let jsonDecoder: JSONDecoder

    private init() {
        jsonEncoder = JSONEncoder()
        jsonEncoder.dateEncodingStrategy = .iso8601
        jsonEncoder.outputFormatting = [.prettyPrinted, .sortedKeys]

        jsonDecoder = JSONDecoder()
        jsonDecoder.dateDecodingStrategy = .iso8601
    }

    // MARK: - Package Creation

    /// Create a .localvoice package from files in a directory
    /// - Parameters:
    ///   - sourceDirectory: Directory containing the package files
    ///   - packageName: Name for the package file (without extension)
    /// - Returns: URL to the created .localvoice file
    func createPackage(from sourceDirectory: URL, packageName: String) throws -> URL {
        let outputURL = fileManager.temporaryDirectory
            .appendingPathComponent("\(packageName).localvoice")

        // Remove existing file if present
        if fileManager.fileExists(atPath: outputURL.path) {
            try fileManager.removeItem(at: outputURL)
        }

        // Create ZIP archive
        try fileManager.zipItem(at: sourceDirectory, to: outputURL)

        print("✅ [LocalVoicePackageService] Created package: \(outputURL.lastPathComponent)")
        return outputURL
    }

    /// Create a temporary directory for building a package
    func createTempDirectory() throws -> URL {
        let tempDir = fileManager.temporaryDirectory
            .appendingPathComponent("localvoice_package_\(UUID().uuidString)")
        try fileManager.createDirectory(at: tempDir, withIntermediateDirectories: true)
        return tempDir
    }

    /// Clean up a temporary directory
    func cleanupTempDirectory(_ url: URL) {
        try? fileManager.removeItem(at: url)
    }

    // MARK: - Package Extraction

    /// Extract a .localvoice package to a temporary directory
    /// - Parameter packageURL: URL to the .localvoice file
    /// - Returns: URL to the extracted directory containing package files
    func extractPackage(at packageURL: URL) throws -> URL {
        // Check if already a directory
        var isDirectory: ObjCBool = false
        if fileManager.fileExists(atPath: packageURL.path, isDirectory: &isDirectory),
           isDirectory.boolValue {
            return packageURL
        }

        // Create temp directory for extraction
        let tempDir = fileManager.temporaryDirectory
            .appendingPathComponent("localvoice_extract_\(UUID().uuidString)")
        try fileManager.createDirectory(at: tempDir, withIntermediateDirectories: true)

        print("📦 [LocalVoicePackageService] Extracting package to: \(tempDir.path)")

        do {
            try fileManager.unzipItem(at: packageURL, to: tempDir)
            print("✅ [LocalVoicePackageService] Package extracted successfully")

            // Check if manifest.json is directly in tempDir or nested in a subdirectory
            let manifestPath = tempDir.appendingPathComponent(LocalVoicePackageFiles.manifest)
            if fileManager.fileExists(atPath: manifestPath.path) {
                // Files are at root level
                return tempDir
            }

            // Check for nested directory (zipItem zips the directory itself)
            let contents = try fileManager.contentsOfDirectory(at: tempDir, includingPropertiesForKeys: nil)
            if contents.count == 1,
               let firstItem = contents.first {
                var isDir: ObjCBool = false
                if fileManager.fileExists(atPath: firstItem.path, isDirectory: &isDir), isDir.boolValue {
                    let nestedManifest = firstItem.appendingPathComponent(LocalVoicePackageFiles.manifest)
                    if fileManager.fileExists(atPath: nestedManifest.path) {
                        print("📦 [LocalVoicePackageService] Found nested directory: \(firstItem.lastPathComponent)")
                        return firstItem
                    }
                }
            }

            return tempDir
        } catch {
            print("❌ [LocalVoicePackageService] Extraction failed: \(error)")
            try? fileManager.removeItem(at: tempDir)
            throw LocalVoicePackageError.invalidPackage("Failed to extract: \(error.localizedDescription)")
        }
    }

    // MARK: - Manifest Operations

    /// Write manifest to a directory
    func writeManifest(_ manifest: LocalVoiceManifest, to directory: URL) throws {
        let manifestURL = directory.appendingPathComponent(LocalVoicePackageFiles.manifest)
        let data = try jsonEncoder.encode(manifest)
        try data.write(to: manifestURL)
    }

    /// Read manifest from a package directory
    func readManifest(from directory: URL) throws -> LocalVoiceManifest {
        let manifestURL = directory.appendingPathComponent(LocalVoicePackageFiles.manifest)

        guard fileManager.fileExists(atPath: manifestURL.path) else {
            throw LocalVoicePackageError.missingFile(LocalVoicePackageFiles.manifest)
        }

        let data = try Data(contentsOf: manifestURL)
        return try jsonDecoder.decode(LocalVoiceManifest.self, from: data)
    }

    /// Validate that a package is the expected type
    func validatePackageType(_ manifest: LocalVoiceManifest, expected: LocalVoicePackageType) throws {
        guard manifest.type == expected else {
            throw LocalVoicePackageError.typeMismatch(expected: expected, found: manifest.type)
        }

        // Check version compatibility
        let supportedVersions = ["1.0"]
        guard supportedVersions.contains(manifest.version) else {
            throw LocalVoicePackageError.unsupportedVersion(manifest.version)
        }
    }

    // MARK: - JSON File Operations

    /// Write encodable data to a JSON file
    func writeJSON<T: Encodable>(_ data: T, to directory: URL, filename: String) throws {
        let fileURL = directory.appendingPathComponent(filename)
        let jsonData = try jsonEncoder.encode(data)
        try jsonData.write(to: fileURL)
    }

    /// Read decodable data from a JSON file
    func readJSON<T: Decodable>(_ type: T.Type, from directory: URL, filename: String) throws -> T {
        let fileURL = directory.appendingPathComponent(filename)

        guard fileManager.fileExists(atPath: fileURL.path) else {
            throw LocalVoicePackageError.missingFile(filename)
        }

        let data = try Data(contentsOf: fileURL)
        return try jsonDecoder.decode(type, from: data)
    }

    // MARK: - Binary File Operations (for embeddings)

    /// Write Float array to binary file
    func writeEmbeddings(_ embeddings: [[Float]], to directory: URL) throws {
        let fileURL = directory.appendingPathComponent(LocalVoicePackageFiles.embeddingsBinary)

        var data = Data()

        for embedding in embeddings {
            for value in embedding {
                var float = value
                data.append(Data(bytes: &float, count: MemoryLayout<Float>.size))
            }
        }

        try data.write(to: fileURL)
        print("✅ [LocalVoicePackageService] Wrote \(embeddings.count) embeddings (\(data.count) bytes)")
    }

    /// Read Float arrays from binary file
    func readEmbeddings(from directory: URL, chunkCount: Int, dimension: Int) throws -> [[Float]] {
        let fileURL = directory.appendingPathComponent(LocalVoicePackageFiles.embeddingsBinary)

        guard fileManager.fileExists(atPath: fileURL.path) else {
            throw LocalVoicePackageError.missingFile(LocalVoicePackageFiles.embeddingsBinary)
        }

        let data = try Data(contentsOf: fileURL)
        let expectedSize = chunkCount * dimension * MemoryLayout<Float>.size

        guard data.count == expectedSize else {
            throw LocalVoicePackageError.corruptedData(
                "Embeddings file size mismatch: expected \(expectedSize) bytes, found \(data.count)"
            )
        }

        var embeddings: [[Float]] = []

        data.withUnsafeBytes { buffer in
            let floats = buffer.bindMemory(to: Float.self)

            for i in 0..<chunkCount {
                let start = i * dimension
                let end = start + dimension
                embeddings.append(Array(floats[start..<end]))
            }
        }

        print("✅ [LocalVoicePackageService] Read \(embeddings.count) embeddings")
        return embeddings
    }

    // MARK: - Package Info

    /// Get package type without fully extracting (reads manifest only)
    func getPackageType(at url: URL) throws -> LocalVoicePackageType {
        let extractedURL = try extractPackage(at: url)
        defer { cleanupTempDirectory(extractedURL) }

        let manifest = try readManifest(from: extractedURL)
        return manifest.type
    }

    /// Check if a URL is a .localvoice package
    func isLocalVoicePackage(_ url: URL) -> Bool {
        url.pathExtension.lowercased() == "localvoice"
    }
}
