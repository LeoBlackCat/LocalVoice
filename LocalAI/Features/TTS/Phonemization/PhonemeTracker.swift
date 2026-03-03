// PhonemeTracker.swift
// Real-time phoneme and word tracking for viseme animation and karaoke

import Foundation

/// Metadata for a single chunk of audio
struct ChunkMetadata {
    let chunkIndex: Int
    let codeStartIndex: Int  // Starting code index (relative to full code array)
    let codeCount: Int       // How many codes in this chunk
    let audioSamples: Int    // Number of audio samples in this chunk
    var playbackStartTime: Date?  // When this chunk started playing

    var codeRange: Range<Int> {
        return codeStartIndex..<(codeStartIndex + codeCount)
    }
}

/// Information about a single phoneme
struct PhonemeInfo: Identifiable {
    let id = UUID()
    let phoneme: String      // The phoneme symbol (e.g. "v", "ˈeɪ", "p", "s")
    let codeIndex: Int       // Which code index this phoneme corresponds to
    let wordIndex: Int       // Which word this phoneme belongs to

    // Estimated frame range (each code ≈ 1 frame at 50Hz)
    var frameIndex: Int { codeIndex }
}

/// Information about a word
struct WordInfo: Identifiable {
    let id = UUID()
    let word: String
    let wordIndex: Int
    let phonemes: [PhonemeInfo]

    var startCodeIndex: Int { phonemes.first?.codeIndex ?? 0 }
    var endCodeIndex: Int { phonemes.last?.codeIndex ?? 0 }
}

/// Current playback state
struct PlaybackState {
    let currentPhoneme: PhonemeInfo?
    let currentWord: WordInfo?
    let currentCodeIndex: Int
    let progress: Double  // 0.0 to 1.0
}

/// Maps speech codes to phonemes and words for real-time tracking
class PhonemeTracker {

    private(set) var phonemes: [PhonemeInfo] = []
    private(set) var words: [WordInfo] = []
    private(set) var chunks: [ChunkMetadata] = []

    private let inputText: String
    private let phonemeString: String
    private let codes: [Int32]
    private let totalExpectedCodes: Int?  // Total codes for complete text (optional)

    init(inputText: String, phonemeString: String, codes: [Int32], totalExpectedCodes: Int? = nil) {
        self.inputText = inputText
        self.phonemeString = phonemeString
        self.codes = codes
        self.totalExpectedCodes = totalExpectedCodes

        buildMapping()
    }

    /// Build the mapping from codes → phonemes → words
    private func buildMapping() {
        guard !codes.isEmpty else { return }

        // Calculate what portion of the text these codes represent
        let textPortion: Double
        if let total = totalExpectedCodes, total > 0 {
            textPortion = min(1.0, Double(codes.count) / Double(total))
        } else {
            textPortion = 1.0  // Assume we have all codes
        }

        // Split input text into words
        let allWords = inputText.split(separator: " ").map { String($0) }
        guard !allWords.isEmpty else { return }

        // Split phoneme string by SPACES to get phonemes per word
        let allPhonemeWords = phonemeString.split(separator: " ").map { String($0) }
        guard !allPhonemeWords.isEmpty else { return }

        // Only use portion of text that corresponds to available codes
        let numWordsToUse = max(1, Int(Double(allWords.count) * textPortion))
        let wordArray = Array(allWords.prefix(numWordsToUse))
        let phonemeWords = Array(allPhonemeWords.prefix(numWordsToUse))

        // Each phoneme word corresponds to a text word
        // Extract characters from each phoneme word
        var allPhonemeChars: [[String]] = []
        for phonemeWord in phonemeWords {
            let chars = extractPhonemeCharacters(phonemeWord)
            allPhonemeChars.append(chars)
        }

        // Calculate total phoneme count
        let totalPhonemes = allPhonemeChars.flatMap { $0 }.count
        guard totalPhonemes > 0 else { return }

        // Distribute codes across all phonemes
        let codesPerPhoneme = Double(codes.count) / Double(totalPhonemes)

        var phonemeInfos: [PhonemeInfo] = []
        var wordInfos: [WordInfo] = []
        var globalPhonemeIndex = 0

        // Process each word with its phonemes
        for (wordIndex, word) in wordArray.enumerated() {
            guard wordIndex < allPhonemeChars.count else { break }

            let wordPhonemeChars = allPhonemeChars[wordIndex]
            var wordPhonemes: [PhonemeInfo] = []

            for phonemeChar in wordPhonemeChars {
                // Calculate which code this phoneme starts at
                let codeIndex = Int(Double(globalPhonemeIndex) * codesPerPhoneme)

                let info = PhonemeInfo(
                    phoneme: phonemeChar,
                    codeIndex: codeIndex,
                    wordIndex: wordIndex
                )
                phonemeInfos.append(info)
                wordPhonemes.append(info)
                globalPhonemeIndex += 1
            }

            if !wordPhonemes.isEmpty {
                let wordInfo = WordInfo(
                    word: word,
                    wordIndex: wordIndex,
                    phonemes: wordPhonemes
                )
                wordInfos.append(wordInfo)
            }
        }

        self.phonemes = phonemeInfos
        self.words = wordInfos

        // Only log if verbose or if this is the final tracker (100% complete)
        let isFinal = totalExpectedCodes == nil || codes.count >= (totalExpectedCodes ?? 0)
        if isFinal {
            print("📊 [Tracker] \(phonemes.count) phonemes, \(words.count) words, \(codes.count) codes \(words.count >= 2 ? "   Range: \"\(words[0].word)\" → \"\(words[words.count-1].word)\"" : "")")
        }
    }

    /// Extract individual phoneme characters from phoneme string
    /// Each character (excluding spaces/punctuation) is one phoneme
    private func extractPhonemeCharacters(_ phonemeStr: String) -> [String] {
        var result: [String] = []

        for char in phonemeStr {
            // Skip spaces, commas, periods, colons, exclamation marks
            if char.isWhitespace || char == "," || char == "." || char == ":" || char == "!" || char == "?" {
                continue
            }

            // Each character is a phoneme
            result.append(String(char))
        }

        return result
    }


    /// Register a chunk with its code range
    func registerChunk(chunkIndex: Int, codeStartIndex: Int, codeCount: Int, audioSamples: Int) {
        let metadata = ChunkMetadata(
            chunkIndex: chunkIndex,
            codeStartIndex: codeStartIndex,
            codeCount: codeCount,
            audioSamples: audioSamples,
            playbackStartTime: nil
        )
        chunks.append(metadata)
    }

    /// Mark when a chunk started playing
    func markChunkStarted(chunkIndex: Int, at time: Date) {
        if chunkIndex < chunks.count {
            chunks[chunkIndex].playbackStartTime = time
        }
    }

    /// Get current playback state based on sample position
    /// - Parameter currentSample: The current audio sample position (0-based)
    /// - Returns: Current phoneme, word, and progress
    func getCurrentState(currentSample: Int, totalSamples: Int) -> PlaybackState {
        guard !codes.isEmpty else {
            return PlaybackState(
                currentPhoneme: nil,
                currentWord: nil,
                currentCodeIndex: 0,
                progress: 0.0
            )
        }

        // Direct mapping: sample position → code index
        // Each code = 480 samples (24kHz sample rate / 50Hz frame rate)
        let samplesPerCode = 480
        let estimatedCodeIndex = currentSample / samplesPerCode

        // Clamp to valid range
        let codeIndex = min(max(0, estimatedCodeIndex), codes.count - 1)

        // Find phoneme at this code index
        let currentPhoneme = phonemes.first { $0.codeIndex == codeIndex }
            ?? phonemes.last { $0.codeIndex <= codeIndex }

        // Find word using phoneme's word index (more reliable than code index search)
        let currentWord: WordInfo?
        if let phoneme = currentPhoneme {
            currentWord = words.first { $0.wordIndex == phoneme.wordIndex }
        } else {
            // Fallback: find word with closest start code index
            currentWord = words.min(by: { word1, word2 in
                abs(word1.startCodeIndex - codeIndex) < abs(word2.startCodeIndex - codeIndex)
            })
        }

        let progress = totalSamples > 0 ? Double(currentSample) / Double(totalSamples) : 0.0

        return PlaybackState(
            currentPhoneme: currentPhoneme,
            currentWord: currentWord,
            currentCodeIndex: codeIndex,
            progress: progress
        )
    }
}
