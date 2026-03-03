//
//  Phonemizer.swift
//  Swift interface for espeak-ng phonemization
//

import Foundation

class Phonemizer {

    // Singleton for thread safety and single initialization
    static let shared = Phonemizer()

    private var isReady = false
    private let queue = DispatchQueue(label: "com.phonemizer", qos: .userInitiated)

    private init() {
        // Initialize in background
        queue.async { [weak self] in
            self?.initialize()
        }
    }

    /// Initialize espeak-ng
    private func initialize() {
        guard !isReady else { return }

        // Find data bundle
        guard let bundlePath = Bundle.main.path(forResource: "EspeakResources", ofType: "bundle"),
              let bundle = Bundle(path: bundlePath),
              let resourcePath = bundle.resourcePath else {
            print("❌ EspeakResources.bundle not found in main bundle")
            print("   Expected location: Bundle.main/EspeakResources.bundle")
            return
        }

        // Get data path (inside the bundle where the actual files are)
        let dataPath = resourcePath

        // print("📦 Found EspeakResources.bundle at: \(bundlePath)")
        // print("📂 Data path: \(dataPath)")

        // Initialize espeak via Objective-C wrapper
        if EspeakWrapper.initialize(withDataPath: dataPath) {
            isReady = true
            // print("✅ Phonemizer ready")
        } else {
            print("❌ Phonemizer initialization failed")
        }
    }

    /// Convert text to IPA phonemes (thread-safe)
    /// - Parameter text: English text
    /// - Returns: IPA phonemes with stress markers
    func phonemize(_ text: String) -> String {
        // print("🔤 [Phonemizer] phonemize() called with text: \"\(text)\"")
        // print("🔤 [Phonemizer] isReady = \(isReady)")

        // Wait for initialization if needed (with timeout)
        var attempts = 0
        while !isReady && attempts < 50 {  // Wait up to 5 seconds
            Thread.sleep(forTimeInterval: 0.1)
            attempts += 1
        }

        guard isReady else {
            print("❌ [Phonemizer] NOT READY after 5s timeout")
            print("❌ [Phonemizer] Returning original text: \(text)")
            return text  // Return original text as fallback
        }

        // print("🔤 [Phonemizer] Calling EspeakWrapper.text(toPhonemes:)")
        guard let phonemes = EspeakWrapper.text(toPhonemes: text) else {
            print("❌ [Phonemizer] EspeakWrapper returned nil!")
            print("❌ [Phonemizer] Returning original text: \(text)")
            return text  // Return original text as fallback
        }

        // print("✅ [Phonemizer] SUCCESS! Input: \"\(text)\" → Output: \"\(phonemes)\"")
        return phonemes
    }

    /// Async version for modern Swift
    func phonemize(_ text: String) async -> String {
        // print("🔤 [Phonemizer] async phonemize() called with text: \"\(text)\"")
        return await withCheckedContinuation { continuation in
            queue.async {
                // print("🔤 [Phonemizer] Executing on background queue")
                let result = self.phonemize(text)
                // print("🔤 [Phonemizer] Background result: \"\(result)\"")
                continuation.resume(returning: result)
            }
        }
    }

    /// Clean up resources (call on app termination)
    func terminate() {
        EspeakWrapper.terminate()
        isReady = false
    }
}
