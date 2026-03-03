// VoiceManager.swift
// Load and manage voice codes from JSON files

import Foundation
import Combine

/// Represents a single voice with its reference codes
struct Voice: Codable, Identifiable, Hashable {
    let voice_name: String
    let ref_text: String
    let codes: [Int32]
    let num_codes: Int
    var display_name: String? = nil  // Optional custom display name

    var id: String { voice_name }

    /// Display name - use custom display_name if provided, otherwise capitalize voice_name
    var displayName: String {
        if let name = display_name {
            return name
        }
        return voice_name.prefix(1).uppercased() + voice_name.dropFirst()
    }

    /// Phonemes from ref_text (will be phonemized later)
    var refPhonemes: String {
        // For now, return ref_text as placeholder
        // In production, this would be pre-phonemized in JSON
        return ref_text
    }
}

/// Manifest metadata for all voices
struct VoicesManifest: Decodable {
    let total_voices: Int
    let voices: [VoiceInfo]

    struct VoiceInfo: Decodable {
        let id: String?
        let name: String
        let file: String
        let num_codes: Int?
        let duration_seconds: Double?
        let ref_text: String?
        let source: String?
        let builtin: Bool?

        private enum CodingKeys: String, CodingKey {
            case id
            case name
            case file
            case codesFile = "codes_file"
            case num_codes
            case duration_seconds
            case ref_text
            case source
            case builtin
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            id = try container.decodeIfPresent(String.self, forKey: .id)
            name = try container.decode(String.self, forKey: .name)
            num_codes = try container.decodeIfPresent(Int.self, forKey: .num_codes)
            duration_seconds = try container.decodeIfPresent(Double.self, forKey: .duration_seconds)
            ref_text = try container.decodeIfPresent(String.self, forKey: .ref_text)
            source = try container.decodeIfPresent(String.self, forKey: .source)
            builtin = try container.decodeIfPresent(Bool.self, forKey: .builtin)

            if let explicitFile = try container.decodeIfPresent(String.self, forKey: .file) {
                file = explicitFile
            } else if let codesFile = try container.decodeIfPresent(String.self, forKey: .codesFile) {
                file = codesFile
            } else {
                let context = DecodingError.Context(
                    codingPath: decoder.codingPath,
                    debugDescription: "Voice entry '\(name)' must include 'file' or 'codes_file'"
                )
                throw DecodingError.keyNotFound(CodingKeys.file, context)
            }
        }
    }
}

class VoiceManager: ObservableObject {
    static let shared: VoiceManager = {
        let manager = VoiceManager()
        manager.loadVoices()
        return manager
    }()

    @Published var voices: [Voice] = []
    @Published var customVoices: [Voice] = []
    @Published var selectedVoice: Voice? {
        didSet {
            // Save to settings when changed
            if let voiceId = selectedVoice?.voice_name {
                TTSSettings.shared.selectedVoiceId = voiceId
            }
        }
    }
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?

    private let customVoicesDirectory: URL = {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("CustomVoices", isDirectory: true)
    }()

    /// Load all voices from bundle and custom voices from documents
    func loadVoices() {
        isLoading = true
        errorMessage = nil

        // Load built-in voices
        if let manifest = loadManifest() {
            print("📋 Found \(manifest.total_voices) voices in manifest")
            loadVoicesFromManifest(manifest)
        } else {
            // Fallback: load voices by trying common names
            print("⚠️  Manifest not found, loading known voices...")
            loadKnownVoices()
        }

        // Load custom voices
        loadCustomVoices()

        isLoading = false

        // Combine built-in and custom for selection
        let allVoices = voices + customVoices

        // Select voice from settings, or default to trump
        if !allVoices.isEmpty {
            let savedVoiceId = TTSSettings.shared.selectedVoiceId
            selectedVoice = allVoices.first(where: { $0.voice_name == savedVoiceId })
                ?? voices.first(where: { $0.voice_name.lowercased() == "jo_lite" })
                ?? allVoices[0]
            print("✅ Loaded \(voices.count) built-in + \(customVoices.count) custom voices")
            print("   Selected: \(selectedVoice?.voice_name ?? "unknown")")
        } else {
            errorMessage = "No voices found in bundle"
            print("❌ No voices loaded!")
        }
    }

    /// Load manifest file
    private func loadManifest() -> VoicesManifest? {
        guard let url = Bundle.main.url(forResource: "voices_manifest", withExtension: "json") else {
            print("⚠️  voices_manifest.json not found in bundle")
            return nil
        }

        do {
            let data = try Data(contentsOf: url)
            let manifest = try JSONDecoder().decode(VoicesManifest.self, from: data)
            return manifest
        } catch {
            print("❌ Failed to load manifest (\(url.lastPathComponent)): \(error)")
            return nil
        }
    }

    /// Load voices listed in manifest
    private func loadVoicesFromManifest(_ manifest: VoicesManifest) {
        for voiceInfo in manifest.voices {
            if let voice = loadVoice(filename: voiceInfo.file) {
                voices.append(voice)
            }
        }
    }

    /// Load known voice names (fallback if no manifest)
    private func loadKnownVoices() {
        let knownNames = [
            "dave", "jo", "don", "lana",
            "arabic1", "arabic2",
            "finnish1", "finnish2",
            "indian",
            "malay1", "malay2",
            "siarhei", "singaporean",
            "slavic1", "slavic2", "slavic3",
            "vietnamese1", "vietnamese2"
        ]

        for name in knownNames {
            if let voice = loadVoice(filename: "\(name)_codes") {
                voices.append(voice)
            }
        }
    }

    /// Load a single voice file
    private func loadVoice(filename: String) -> Voice? {
        // Remove .json extension if present
        let name = filename.replacingOccurrences(of: ".json", with: "")

        guard let url = Bundle.main.url(forResource: name, withExtension: "json") else {
            print("⚠️  Voice file not found: \(name).json")
            return nil
        }

        do {
            let data = try Data(contentsOf: url)
            let voice = try JSONDecoder().decode(Voice.self, from: data)
            return voice
        } catch {
            print("  ✗ Failed to load \(name): \(error)")
            return nil
        }
    }

    // MARK: - Custom Voice Management

    private let variantSuffixes = ["_single", "_middle", "_beginning", "_ending"]

    /// Load custom voices from Documents directory
    private func loadCustomVoices() {
        customVoices.removeAll()

        // Create directory if it doesn't exist
        if !FileManager.default.fileExists(atPath: customVoicesDirectory.path) {
            do {
                try FileManager.default.createDirectory(at: customVoicesDirectory, withIntermediateDirectories: true)
                print("📁 Created custom voices directory")
            } catch {
                print("❌ Failed to create custom voices directory: \(error)")
                return
            }
        }

        // Load all JSON files from custom voices directory
        do {
            let files = try FileManager.default.contentsOfDirectory(
                at: customVoicesDirectory,
                includingPropertiesForKeys: nil
            )

            for fileURL in files where fileURL.pathExtension == "json" {
                if let voice = loadCustomVoice(from: fileURL) {
                    customVoices.append(voice)
                }
            }

            print("📱 Loaded \(customVoices.count) custom voice(s)")
        } catch {
            print("❌ Failed to load custom voices: \(error)")
        }
    }

    /// Load a single custom voice file
    private func loadCustomVoice(from url: URL) -> Voice? {
        do {
            let data = try Data(contentsOf: url)
            let voice = try JSONDecoder().decode(Voice.self, from: data)
            return voice
        } catch {
            print("  ✗ Failed to load custom voice \(url.lastPathComponent): \(error)")
            return nil
        }
    }

    /// Save a custom voice
    func saveCustomVoice(_ customVoice: CustomVoice) {
        // Create directory if needed
        if !FileManager.default.fileExists(atPath: customVoicesDirectory.path) {
            try? FileManager.default.createDirectory(at: customVoicesDirectory, withIntermediateDirectories: true)
        }

        let targetName = nextAvailableCustomVoiceName(for: customVoice.voice_name)
        let voice = Voice(
            voice_name: targetName,
            ref_text: customVoice.ref_text,
            codes: customVoice.codes,
            num_codes: customVoice.num_codes
        )
        let filename = "\(targetName).json"
        let fileURL = customVoicesDirectory.appendingPathComponent(filename)

        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .prettyPrinted
            let data = try encoder.encode(voice)
            try data.write(to: fileURL)

            print("✅ Saved custom voice: \(filename)")

            // Reload custom voices
            loadCustomVoices()
        } catch {
            print("❌ Failed to save custom voice: \(error)")
            errorMessage = "Failed to save voice: \(error.localizedDescription)"
        }
    }

    /// Delete a custom voice
    func deleteCustomVoice(_ voice: Voice) {
        let filename = "\(voice.voice_name).json"
        let fileURL = customVoicesDirectory.appendingPathComponent(filename)

        do {
            try FileManager.default.removeItem(at: fileURL)
            print("🗑️ Deleted custom voice: \(filename)")

            // Reload custom voices
            loadCustomVoices()

            // If deleted voice was selected, select another
            if selectedVoice?.voice_name == voice.voice_name {
                selectedVoice = voices.first ?? customVoices.first
            }
        } catch {
            print("❌ Failed to delete custom voice: \(error)")
            errorMessage = "Failed to delete voice: \(error.localizedDescription)"
        }
    }

    /// Rename a custom voice
    func renameCustomVoice(_ voice: Voice, newName: String) {
        let oldFilename = "\(voice.voice_name).json"
        let oldFileURL = customVoicesDirectory.appendingPathComponent(oldFilename)

        // Get unique name for the new voice
        let targetName = nextAvailableCustomVoiceName(for: newName)
        let newFilename = "\(targetName).json"
        let newFileURL = customVoicesDirectory.appendingPathComponent(newFilename)

        do {
            // Read the existing voice data
            let data = try Data(contentsOf: oldFileURL)
            var decodedVoice = try JSONDecoder().decode(Voice.self, from: data)

            // Create a new voice with updated name
            let renamedVoice = Voice(
                voice_name: targetName,
                ref_text: decodedVoice.ref_text,
                codes: decodedVoice.codes,
                num_codes: decodedVoice.num_codes
            )

            // Save with new name
            let encoder = JSONEncoder()
            encoder.outputFormatting = .prettyPrinted
            let encodedData = try encoder.encode(renamedVoice)
            try encodedData.write(to: newFileURL)

            // Delete old file
            try FileManager.default.removeItem(at: oldFileURL)

            print("✏️ Renamed custom voice: \(oldFilename) → \(newFilename)")

            // Update selected voice if this was the selected one
            let wasSelected = selectedVoice?.voice_name == voice.voice_name

            // Reload custom voices
            loadCustomVoices()

            // Re-select the renamed voice if it was previously selected
            if wasSelected {
                selectedVoice = customVoices.first(where: { $0.voice_name == targetName })
                if let newVoice = selectedVoice {
                    TTSSettings.shared.selectedVoiceId = newVoice.voice_name
                }
            }
        } catch {
            print("❌ Failed to rename custom voice: \(error)")
            errorMessage = "Failed to rename voice: \(error.localizedDescription)"
        }
    }

    /// Check if a voice is custom (not built-in)
    func isCustomVoice(_ voice: Voice) -> Bool {
        return customVoices.contains(where: { $0.voice_name == voice.voice_name })
    }

    /// Get the file URL for a custom voice
    /// - Parameter voice: The voice to get the URL for
    /// - Returns: URL to the voice JSON file, or nil if not found
    func getCustomVoiceFileURL(for voice: Voice) -> URL? {
        guard isCustomVoice(voice) else { return nil }
        let filename = "\(voice.voice_name).json"
        let fileURL = customVoicesDirectory.appendingPathComponent(filename)
        return FileManager.default.fileExists(atPath: fileURL.path) ? fileURL : nil
    }

    /// Save voice data from an import
    /// - Parameter voiceData: The voice export data to save
    /// - Returns: The saved voice name (may be different due to collision handling)
    func saveVoiceFromExport(_ voiceData: VoiceExportData) throws -> String {
        // Create directory if needed
        if !FileManager.default.fileExists(atPath: customVoicesDirectory.path) {
            try FileManager.default.createDirectory(at: customVoicesDirectory, withIntermediateDirectories: true)
        }

        // Get unique name
        let targetName = nextAvailableCustomVoiceName(for: voiceData.voiceName)

        // Create Voice struct
        let voice = Voice(
            voice_name: targetName,
            ref_text: voiceData.refText,
            codes: voiceData.codes,
            num_codes: voiceData.numCodes
        )

        // Save to file
        let filename = "\(targetName).json"
        let fileURL = customVoicesDirectory.appendingPathComponent(filename)

        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        let data = try encoder.encode(voice)
        try data.write(to: fileURL)

        print("✅ Saved imported voice: \(filename)")

        // Reload custom voices
        loadCustomVoices()

        return targetName
    }

    /// Resolve requested name to a collision-free custom voice name.
    func nextAvailableCustomVoiceName(for rawName: String) -> String {
        let sanitizedBase = sanitizeCustomVoiceBaseName(rawName)
        let existingNames = Set((voices + customVoices).map { $0.voice_name.lowercased() })

        if !existingNames.contains(sanitizedBase.lowercased()) {
            return sanitizedBase
        }

        let (prefix, startingNumber) = splitPrefixAndNumber(from: sanitizedBase)

        var candidateNumber = (startingNumber ?? 1) + 1
        var candidate = composeName(prefix: prefix, number: candidateNumber)

        while existingNames.contains(candidate.lowercased()) {
            candidateNumber += 1
            candidate = composeName(prefix: prefix, number: candidateNumber)
        }

        return candidate
    }

    private func sanitizeCustomVoiceBaseName(_ rawName: String) -> String {
        var base = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowercased = base.lowercased()

        for suffix in variantSuffixes {
            if lowercased.hasSuffix(suffix) {
                if let range = base.range(of: suffix, options: [.caseInsensitive, .backwards]) {
                    base = String(base[..<range.lowerBound])
                }
                break
            }
        }

        base = base.trimmingCharacters(in: CharacterSet(charactersIn: "_- ").union(.whitespacesAndNewlines))

        if base.isEmpty {
            return "my custom voice"
        }

        return base
    }

    private func splitPrefixAndNumber(from name: String) -> (prefix: String, number: Int?) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let range = trimmed.range(of: #"\d+$"#, options: .regularExpression) else {
            return (trimmed, nil)
        }

        let numberString = trimmed[range]
        let prefix = trimmed[..<range.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
        return (String(prefix), Int(numberString))
    }

    private func composeName(prefix: String, number: Int) -> String {
        let trimmedPrefix = prefix.trimmingCharacters(in: .whitespaces)
        if trimmedPrefix.isEmpty {
            return "\(number)"
        }

        if trimmedPrefix.last?.isWhitespace == true {
            return "\(trimmedPrefix)\(number)"
        } else {
            return "\(trimmedPrefix) \(number)"
        }
    }
}

// MARK: - Setup Instructions

/*
 To use VoiceManager:

 1. Copy voice JSON files to Xcode project:
    Source: ../ios_conversion/models/voice_codes/
    Files:
    - dave_codes.json
    - jo_codes.json
    - trump_codes.json
    - ... (all 22 voice files)
    - voices_manifest.json

 2. Add to Xcode:
    - Drag all JSON files into Xcode project
    - Check "Add to targets" → tts
    - Verify they're in "Copy Bundle Resources" build phase

 3. Usage:
    let voiceManager = VoiceManager()
    voiceManager.loadVoices()

    // Access voices
    for voice in voiceManager.voices {
        print(voice.displayName)
    }

    // Get selected voice codes
    if let codes = voiceManager.selectedVoice?.codes {
        // Use codes for TTS
    }

 4. JSON Format (each voice file):
    {
      "voice_name": "dave",
      "ref_text": "So I'm live on radio...",
      "codes": [18743, 2363, 35079, ...],
      "num_codes": 372
    }
 */
