// PhonemizationBridge.swift
// Bridge between Objective-C EspeakWrapper and Swift PunctuationPreserver
//
// This allows the Objective-C code to use the verified Swift implementation

import Foundation

@objc public class PhonemizationBridge: NSObject {

    /// Phonemize text with punctuation preservation
    /// Uses the exact Python phonemizer algorithm
    ///
    /// - Parameters:
    ///   - text: Input text with punctuation
    ///   - espeakPhonemizer: Block that calls raw espeak (without punctuation)
    /// - Returns: Phonemes with punctuation preserved
    @objc public static func phonemize(
        text: String,
        espeakPhonemizer: @escaping (String) -> String?
    ) -> String? {

        let preserver = PunctuationPreserver()

        // 1. Preserve punctuation
        let (chunks, marks) = preserver.preserve(text: [text])

        // 2. Phonemize each chunk without punctuation
        var phonemizedChunks: [String] = []
        for chunk in chunks {
            guard let phonemes = espeakPhonemizer(chunk) else {
                return nil
            }
            phonemizedChunks.append(phonemes)
        }

        // 3. Restore punctuation
        let restored = preserver.restore(
            text: phonemizedChunks,
            marks: marks,
            separator: " ",
            strip: false
        )

        // 4. Join and normalize
        let result = restored.joined(separator: " ")
            .components(separatedBy: .whitespaces)
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        return result
    }
}
