//
//  PDFFileManager.swift
//  PDF File Management
//
//  Handles copying and managing PDF files in app storage
//

import Foundation

class PDFFileManager {
    static let shared = PDFFileManager()

    private let fileManager = FileManager.default
    private let pdfDirectoryName = "PDFs"

    private init() {}

    /// Get the PDF storage directory (creates if doesn't exist)
    func getPDFDirectory() throws -> URL {
        let documentsURL = try fileManager.url(
            for: .documentDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )

        let pdfURL = documentsURL.appendingPathComponent(pdfDirectoryName, isDirectory: true)

        // Create directory if it doesn't exist
        if !fileManager.fileExists(atPath: pdfURL.path) {
            try fileManager.createDirectory(at: pdfURL, withIntermediateDirectories: true)
            print("📁 [PDFFileManager] Created PDF directory: \(pdfURL.path)")
        }

        return pdfURL
    }

    /// Copy a PDF from external source to app storage
    /// Returns the new file path in app storage
    func copyPDF(from sourceURL: URL) throws -> URL {
        // Get PDF directory
        let pdfDirectory = try getPDFDirectory()

        // Generate unique filename to avoid conflicts
        let filename = sourceURL.lastPathComponent
        let destinationURL = pdfDirectory.appendingPathComponent(filename)

        print("📥 [PDFFileManager] Copying PDF...")
        print("   From: \(sourceURL.path)")
        print("   To: \(destinationURL.path)")

        // If file already exists with same name, add timestamp to make unique
        let finalDestinationURL: URL
        if fileManager.fileExists(atPath: destinationURL.path) {
            let timestamp = Int(Date().timeIntervalSince1970)
            let nameWithoutExt = filename.replacingOccurrences(of: ".pdf", with: "")
            let uniqueFilename = "\(nameWithoutExt)_\(timestamp).pdf"
            finalDestinationURL = pdfDirectory.appendingPathComponent(uniqueFilename)
            print("   ⚠️ File exists, using unique name: \(uniqueFilename)")
        } else {
            finalDestinationURL = destinationURL
        }

        // Copy the file
        try fileManager.copyItem(at: sourceURL, to: finalDestinationURL)

        print("✅ [PDFFileManager] PDF copied successfully")
        print("   Destination: \(finalDestinationURL.path)")

        return finalDestinationURL
    }

    /// Delete a PDF file
    func deletePDF(at path: String) throws {
        let fileURL = URL(fileURLWithPath: path)

        guard fileManager.fileExists(atPath: fileURL.path) else {
            print("⚠️ [PDFFileManager] File not found: \(path)")
            return
        }

        try fileManager.removeItem(at: fileURL)
        print("🗑️ [PDFFileManager] Deleted PDF: \(path)")
    }

    /// Check if a PDF file exists
    func pdfExists(at path: String) -> Bool {
        return fileManager.fileExists(atPath: path)
    }

    /// Get the size of a PDF file in bytes
    func getPDFSize(at path: String) -> Int64? {
        guard let attributes = try? fileManager.attributesOfItem(atPath: path),
              let fileSize = attributes[.size] as? Int64 else {
            return nil
        }
        return fileSize
    }

    /// Get all PDFs in storage
    func getAllPDFs() throws -> [URL] {
        let pdfDirectory = try getPDFDirectory()

        let contents = try fileManager.contentsOfDirectory(
            at: pdfDirectory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: .skipsHiddenFiles
        )

        return contents.filter { $0.pathExtension.lowercased() == "pdf" }
    }

    /// Clean up orphaned PDFs (PDFs in storage but not in database)
    func cleanupOrphanedPDFs(validPaths: Set<String>) throws {
        let allPDFs = try getAllPDFs()
        var deletedCount = 0

        for pdfURL in allPDFs {
            if !validPaths.contains(pdfURL.path) {
                try fileManager.removeItem(at: pdfURL)
                deletedCount += 1
                print("🗑️ [PDFFileManager] Deleted orphaned PDF: \(pdfURL.lastPathComponent)")
            }
        }

        if deletedCount > 0 {
            print("✅ [PDFFileManager] Cleaned up \(deletedCount) orphaned PDFs")
        } else {
            print("✅ [PDFFileManager] No orphaned PDFs found")
        }
    }

    /// Resolve PDF path from database (handles app container ID changes after reinstall)
    /// If the exact path doesn't exist, tries to find the file by name in PDFs directory
    func resolvePDFPath(_ storedPath: String) -> String? {
        // First check if the stored path exists (fast path)
        if fileManager.fileExists(atPath: storedPath) {
            return storedPath
        }

        print("⚠️ [PDFFileManager] Stored path not found: \(storedPath)")
        print("   Attempting to resolve by filename...")

        // Extract filename from stored path
        let filename = URL(fileURLWithPath: storedPath).lastPathComponent

        // Try to find the file in current PDF directory
        guard let pdfDirectory = try? getPDFDirectory() else {
            print("❌ [PDFFileManager] Could not get PDF directory")
            return nil
        }

        let resolvedURL = pdfDirectory.appendingPathComponent(filename)

        if fileManager.fileExists(atPath: resolvedURL.path) {
            print("✅ [PDFFileManager] Resolved path: \(resolvedURL.path)")
            return resolvedURL.path
        } else {
            print("   File not found in Documents/PDFs. Checking bundled resources...")
        }

        // Fallback: search the app bundle for a matching PDF
        if let bundledURL = findBundledPDF(named: filename) {
            // Copy to Documents/PDFs so future lookups succeed
            do {
                try fileManager.copyItem(at: bundledURL, to: resolvedURL)
                print("✅ [PDFFileManager] Copied bundled PDF to Documents: \(resolvedURL.lastPathComponent)")
                return resolvedURL.path
            } catch {
                print("⚠️ [PDFFileManager] Failed to copy bundled PDF (\(filename)): \(error)")
                print("   Falling back to bundled path")
                return bundledURL.path
            }
        }

        print("❌ [PDFFileManager] File not found in PDF directory or bundle: \(filename)")
        return nil
    }

    /// Find a bundled PDF by filename anywhere in the app bundle
    private func findBundledPDF(named filename: String) -> URL? {
        // Prefer Data/PDFs directory when present
        if let bundlePDFDirectory = Bundle.main.resourceURL?.appendingPathComponent("Data/PDFs", isDirectory: true) {
            let bundledURL = bundlePDFDirectory.appendingPathComponent(filename)
            if fileManager.fileExists(atPath: bundledURL.path) {
                print("✅ [PDFFileManager] Found bundled PDF in Data/PDFs: \(filename)")
                return bundledURL
            }
        }

        // Fall back to scanning entire bundle for PDFs to handle flattened resources
        let pdfResources = Bundle.main.urls(forResourcesWithExtension: "pdf", subdirectory: nil) ?? []
        if let match = pdfResources.first(where: { $0.lastPathComponent == filename }) {
            print("✅ [PDFFileManager] Found bundled PDF in bundle root: \(filename)")
            return match
        }

        if let bundleRoot = Bundle.main.resourceURL?.path {
            print("⚠️ [PDFFileManager] Available bundled PDFs at \(bundleRoot):")
            for url in pdfResources {
                print("   - \(url.lastPathComponent)")
            }
        }

        return nil
    }

}
