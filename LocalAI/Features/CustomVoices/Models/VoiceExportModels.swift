//
//  VoiceExportModels.swift
//  LocalVoice
//
//  Models for voice export/import in .localvoice packages
//

import Foundation

/// Voice data for export/import
/// This is the contents of voice_data.json in a voice package
struct VoiceExportData: Codable, Equatable {
    /// Voice name (identifier)
    let voiceName: String

    /// Reference text (phonemes/transcript)
    let refText: String

    /// Voice codes array
    let codes: [Int32]

    /// Number of codes
    let numCodes: Int

    /// Variant label (single, beginning, middle, ending) - optional for custom voices
    let variantLabel: String?

    /// When the voice was created
    let createdAt: Date?

    /// Source audio duration in seconds
    let sourceDuration: Double?

    enum CodingKeys: String, CodingKey {
        case voiceName = "voice_name"
        case refText = "ref_text"
        case codes
        case numCodes = "num_codes"
        case variantLabel = "variant_label"
        case createdAt = "created_at"
        case sourceDuration = "source_duration"
    }

    /// Create export data from a Voice struct
    init(from voice: Voice, variantLabel: String? = nil, createdAt: Date? = nil, sourceDuration: Double? = nil) {
        self.voiceName = voice.voice_name
        self.refText = voice.ref_text
        self.codes = voice.codes
        self.numCodes = voice.num_codes
        self.variantLabel = variantLabel
        self.createdAt = createdAt
        self.sourceDuration = sourceDuration
    }

    /// Create export data from a CustomVoice struct
    init(from customVoice: CustomVoice) {
        self.voiceName = customVoice.voice_name
        self.refText = customVoice.ref_text
        self.codes = customVoice.codes
        self.numCodes = customVoice.num_codes
        self.variantLabel = customVoice.variant_label
        self.createdAt = customVoice.created_at
        self.sourceDuration = customVoice.source_duration
    }

    /// Create export data directly
    init(
        voiceName: String,
        refText: String,
        codes: [Int32],
        numCodes: Int,
        variantLabel: String? = nil,
        createdAt: Date? = nil,
        sourceDuration: Double? = nil
    ) {
        self.voiceName = voiceName
        self.refText = refText
        self.codes = codes
        self.numCodes = numCodes
        self.variantLabel = variantLabel
        self.createdAt = createdAt
        self.sourceDuration = sourceDuration
    }

    /// Convert to Voice struct for use in the app
    func toVoice() -> Voice {
        Voice(
            voice_name: voiceName,
            ref_text: refText,
            codes: codes,
            num_codes: numCodes
        )
    }

    /// Convert to CustomVoice struct for saving
    func toCustomVoice() -> CustomVoice {
        // Create a VoiceVariant to use CustomVoice's init
        let variant = VoiceVariant(
            label: variantLabel ?? "single",
            start: 0,
            end: sourceDuration ?? 0,
            transcript: refText,
            num_codes: numCodes,
            duration_seconds: sourceDuration ?? 0,
            codes: codes
        )
        return CustomVoice(from: variant, voiceName: voiceName, createdAt: createdAt ?? Date())
    }
}

/// Result of a voice import operation
struct VoiceImportResult {
    /// The imported voice
    let voice: Voice

    /// Whether a new name was generated due to collision
    let wasRenamed: Bool

    /// The original name from the package (if different)
    let originalName: String?
}
