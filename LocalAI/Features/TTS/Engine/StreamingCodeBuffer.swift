// StreamingCodeBuffer.swift
// Manages code accumulation and chunking for streaming TTS

import Foundation

/// Information about a chunk ready to decode
struct ChunkInfo {
    let codes: [Int32]        // Codes to decode (with context)
    let extractStart: Int     // Frame index to start extraction
    let extractLength: Int?   // Frames to extract (nil = to end)

    // For phoneme tracking
    let codeStartIndex: Int  // Starting index in full code sequence (excluding ref codes)
    let codeCount: Int       // Number of NEW codes in this chunk (not including context)
}

/// Buffers speech codes and determines when chunks are ready to decode
class StreamingCodeBuffer {

    // Configuration (from Python implementation)
    // 🎛️ TUNING: Increase chunkSize for less overhead (but more latency)
    //           25 frames = ~0.5s chunks, 50 frames = ~1.0s chunks
    private let chunkSize = 50              // Frames per chunk
    private let overlapFrames = 1           // Overlap for smooth transitions
    private let lookforward = 5             // Future context for quality
    private let lookback = 50               // Past context for quality

    // Expose configuration for StreamingAudioPlayer
    var framesPerChunk: Int { chunkSize }

    // State
    private var codes: [Int32] = []
    private var lastDecodedIndex = 0
    private var refCodeCount = 0

    /// Parse and add a token to the buffer
    /// - Parameter token: Token string like "<|speech_123|>"
    func addToken(_ token: String) {
        // Parse speech code from token
        if let code = parseCode(from: token) {
            codes.append(code)
        } else if token.contains("speech") {
            print("⚠️  [Buffer] Failed to parse token: '\(token)'")
        }
    }

    /// Add a code directly (already parsed)
    func addCode(_ code: Int32) {
        codes.append(code)
    }

    /// Check if we have enough codes for the next chunk
    /// Need: chunk_size + lookforward + overlapFrames codes since last decode
    func isReadyForNextChunk() -> Bool {
        let newCodes = codes.count - lastDecodedIndex
        return newCodes >= chunkSize + lookforward + overlapFrames
    }

    /// Get the next chunk with context
    /// Returns codes to decode and metadata for extraction
    func getNextChunk() -> ChunkInfo? {
        guard isReadyForNextChunk() else { return nil }

        // Calculate decode window with context
        let start = max(lastDecodedIndex - lookback - overlapFrames, 0)
        let end = lastDecodedIndex + chunkSize + lookforward + overlapFrames

        guard end <= codes.count else { return nil }

        // Extract codes for decoding
        let chunkCodes = Array(codes[start..<end])

        // Calculate extraction indices (within decoded audio)
        let extractStart = lastDecodedIndex - start
        let extractLength = chunkSize + 2 * overlapFrames

        // Calculate code tracking info (for phoneme tracking)
        // codeStartIndex is relative to NEW codes (excluding ref codes)
        let codeStartIndex = lastDecodedIndex - refCodeCount
        let codeCount = chunkSize

        // Update position
        lastDecodedIndex += chunkSize

        return ChunkInfo(
            codes: chunkCodes,
            extractStart: extractStart,
            extractLength: extractLength,
            codeStartIndex: codeStartIndex,
            codeCount: codeCount
        )
    }

    /// Get the final chunk (for end of generation)
    /// This handles remaining codes that don't fill a complete chunk
    func getFinalChunk() -> ChunkInfo? {
        let remainingCodes = codes.count - lastDecodedIndex
        guard remainingCodes > 0 else { return nil }

        let start = max(lastDecodedIndex - lookback - overlapFrames, 0)
        let chunkCodes = Array(codes[start..<codes.count])
        let extractStart = lastDecodedIndex - start

        // Calculate code tracking info
        let codeStartIndex = lastDecodedIndex - refCodeCount
        let codeCount = remainingCodes

        return ChunkInfo(
            codes: chunkCodes,
            extractStart: extractStart,
            extractLength: nil,  // Extract to end
            codeStartIndex: codeStartIndex,
            codeCount: codeCount
        )
    }

    /// Initialize buffer with reference codes (from prompt)
    /// This matches Python's initialization: token_cache starts with ref_codes
    func initializeWithReferenceCodes(_ refCodes: [Int32]) {
        codes = refCodes
        lastDecodedIndex = refCodes.count
        refCodeCount = refCodes.count
    }

    /// Reset buffer for new generation
    func reset() {
        codes.removeAll()
        lastDecodedIndex = 0
        refCodeCount = 0
    }

    /// Get all new codes (excluding reference codes)
    /// Used for phoneme mapping
    func getNewCodes() -> [Int32] {
        guard codes.count > refCodeCount else { return [] }
        return Array(codes[refCodeCount..<codes.count])
    }

    /// Get all codes including reference codes
    /// Used for exporting complete code sequence
    func getAllCodes() -> [Int32] {
        return codes
    }

    /// Get current statistics
    var stats: (total: Int, decoded: Int, remaining: Int) {
        return (codes.count, lastDecodedIndex, codes.count - lastDecodedIndex)
    }

    // MARK: - Private Helpers

    /// Parse speech code from token string
    /// - Parameter token: Token like "<|speech_123|>"
    /// - Returns: Code number or nil if not a speech token
    private func parseCode(from token: String) -> Int32? {
        // Pattern: <|speech_(\d+)|>
        let pattern = #"<\|speech_(\d+)\|>"#

        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return nil
        }

        let range = NSRange(token.startIndex..., in: token)

        guard let match = regex.firstMatch(in: token, range: range),
              let codeRange = Range(match.range(at: 1), in: token),
              let code = Int32(token[codeRange]) else {
            return nil
        }

        return code
    }
}
