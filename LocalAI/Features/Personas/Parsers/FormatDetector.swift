//
//  FormatDetector.swift
//  PersonaBuilder Integration
//
//  Detects the format of input archive/folder
//  Adapted from: /Users/leo/dev/personal/extractor/persona_builder/Sources/PersonaBuilder/FormatDetector.swift
//

import Foundation
import UniformTypeIdentifiers
import ZIPFoundation

@available(iOS 18.0, *)
class FormatDetector {

    enum DetectionResult {
        case instagram(URL)      // Path to your_instagram_activity folder
        case facebook(URL)       // Path to your_facebook_activity folder
        case whatsapp(URL)       // Path to .txt file
        case book(URL)           // Path to .md or .txt book file
        case bookDirectory(URL)  // Path to directory containing book files
        case localVoice(URL)   // .localvoice package containing a voice
        case localPersona(URL) // .localvoice package containing a persona
        case unknown
    }

    /// Detect format from a path (folder or ZIP file)
    func detect(at path: URL) throws -> DetectionResult {
        let fm = FileManager.default
        var isDirectory: ObjCBool = false

        guard fm.fileExists(atPath: path.path, isDirectory: &isDirectory) else {
            throw DetectorError.pathNotFound(path.path)
        }

        let ext = path.pathExtension.lowercased()

        // Check for .localvoice package first
        if ext == "localvoice" {
            return try detectLocalVoicePackage(at: path)
        }

        if ext == "zip" {
            // Extract and detect
            let extractedURL = try extractZip(at: path)
            return try detectInFolder(extractedURL)
        } else if isDirectory.boolValue {
            return try detectInFolder(path)
        } else if ext == "md" || ext == "markdown" {
            // Markdown file - book format
            return .book(path)
        } else if ext == "txt" {
            // Could be WhatsApp export or plain text book
            if isWhatsAppFormat(at: path) {
                return .whatsapp(path)
            } else {
                // Treat as book
                return .book(path)
            }
        }

        return .unknown
    }

    /// Detect the type of a .localvoice package (voice or persona)
    private func detectLocalVoicePackage(at path: URL) throws -> DetectionResult {
        let packageService = LocalVoicePackageService.shared

        do {
            let packageType = try packageService.getPackageType(at: path)

            switch packageType {
            case .voice:
                print("✅ [FormatDetector] Detected .localvoice voice package")
                return .localVoice(path)
            case .persona:
                print("✅ [FormatDetector] Detected .localvoice persona package")
                return .localPersona(path)
            }
        } catch {
            print("⚠️ [FormatDetector] Failed to detect .localvoice package type: \(error)")
            return .unknown
        }
    }

    /// Detect format within a folder
    private func detectInFolder(_ folder: URL) throws -> DetectionResult {
        let fm = FileManager.default
        let contents = try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)

        // Check for Instagram
        if let instagram = contents.first(where: { $0.lastPathComponent == "your_instagram_activity" }) {
            return .instagram(instagram)
        }

        // Check for Facebook
        if let facebook = contents.first(where: { $0.lastPathComponent == "your_facebook_activity" }) {
            return .facebook(facebook)
        }

        // Check if this folder IS instagram/facebook activity
        if folder.lastPathComponent == "your_instagram_activity" {
            return .instagram(folder)
        }
        if folder.lastPathComponent == "your_facebook_activity" {
            return .facebook(folder)
        }

        // Check for messages subfolder (Meta format)
        let messagesFolder = folder.appendingPathComponent("messages")
        if fm.fileExists(atPath: messagesFolder.path) {
            // Could be either, check parent folder name
            if folder.lastPathComponent.contains("instagram") {
                return .instagram(folder)
            } else if folder.lastPathComponent.contains("facebook") {
                return .facebook(folder)
            }
            // Default to instagram if can't determine
            return .instagram(folder)
        }

        // Check for WhatsApp .txt file
        for item in contents {
            if item.pathExtension.lowercased() == "txt" && isWhatsAppFormat(at: item) {
                return .whatsapp(item)
            }
        }

        // Check for _chat.txt specifically
        let chatTxt = folder.appendingPathComponent("_chat.txt")
        if fm.fileExists(atPath: chatTxt.path) && isWhatsAppFormat(at: chatTxt) {
            return .whatsapp(chatTxt)
        }

        // Check for book files (.md or .txt that aren't WhatsApp)
        let bookExtensions = ["md", "markdown", "txt"]
        let bookFiles = contents.filter { item in
            let ext = item.pathExtension.lowercased()
            guard bookExtensions.contains(ext) else { return false }

            // Exclude WhatsApp files
            if ext == "txt" && isWhatsAppFormat(at: item) {
                return false
            }
            return true
        }

        if !bookFiles.isEmpty {
            return .bookDirectory(folder)
        }

        return .unknown
    }

    /// Check if a .txt file is WhatsApp format
    private func isWhatsAppFormat(at path: URL) -> Bool {
        guard let content = try? String(contentsOf: path, encoding: .utf8) else {
            return false
        }

        // WhatsApp format: [MM/DD/YY, HH:MM:SS AM/PM] Sender: Message
        // or similar patterns
        let patterns = [
            #"^\[\d{1,2}/\d{1,2}/\d{2,4},\s*\d{1,2}:\d{2}(:\d{2})?\s*(AM|PM)?\]"#,  // [MM/DD/YY, HH:MM:SS AM/PM]
            #"^\d{1,2}/\d{1,2}/\d{2,4},\s*\d{1,2}:\d{2}\s*-"#  // MM/DD/YY, HH:MM -
        ]

        let firstLines = content.components(separatedBy: .newlines).prefix(10)

        for line in firstLines {
            for pattern in patterns {
                if line.range(of: pattern, options: .regularExpression) != nil {
                    return true
                }
            }
        }

        return false
    }

    /// Extract ZIP to temp directory using ZIPFoundation
    private func extractZip(at zipPath: URL) throws -> URL {
        let fm = FileManager.default

        // Check if the path is already a directory (no extraction needed)
        var isDirectory: ObjCBool = false
        if fm.fileExists(atPath: zipPath.path, isDirectory: &isDirectory), isDirectory.boolValue {
            print("✅ [FormatDetector] Path is already a directory, using directly")
            return zipPath
        }

        // Create temp directory for extraction
        let tempDir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)

        print("📦 [FormatDetector] Extracting ZIP to: \(tempDir.path)")

        do {
            // Extract ZIP using ZIPFoundation
            try fm.unzipItem(at: zipPath, to: tempDir)
            print("✅ [FormatDetector] ZIP extracted successfully")
            return tempDir
        } catch {
            print("❌ [FormatDetector] ZIP extraction failed: \(error)")
            throw DetectorError.extractionFailed
        }
    }

    enum DetectorError: LocalizedError {
        case pathNotFound(String)
        case extractionFailed

        var errorDescription: String? {
            switch self {
            case .pathNotFound(let path):
                return "Path not found: \(path)"
            case .extractionFailed:
                return "Failed to extract ZIP archive. Ensure the file is a valid ZIP and you have permission to access it."
            }
        }
    }
}
