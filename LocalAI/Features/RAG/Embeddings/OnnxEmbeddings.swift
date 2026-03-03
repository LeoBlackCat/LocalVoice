//
//  OnnxEmbeddings.swift
//  ONNX-based text embeddings
//
//  Uses ONNX Runtime for embedding generation (alternative to MLTensor)
//

import Foundation
import OnnxRuntimeBindings
import Tokenizers

/// ONNX-based embedding model for sentence embeddings
class OnnxEmbeddings {

    private var session: ORTSession?
    private let env: ORTEnv
    private var tokenizer: Tokenizer?

    private let maxSequenceLength = 512

    /// Initialize ONNX embeddings with model from bundle
    init() throws {
        print("🔧 [OnnxEmbed] Initializing ONNX embeddings...")

        // Create ONNX Runtime environment
        self.env = try ORTEnv(loggingLevel: .warning)

        // Load model from bundle
        guard let modelPath = Bundle.main.path(
            forResource: "all-minilm-l6-v2",
            ofType: "onnx"
        ) else {
            throw EmbeddingError.modelNotFound(
                "ONNX model not found. Add all-minilm-l6-v2.onnx to your Xcode project."
            )
        }

        print("📦 [OnnxEmbed] ONNX model path: \(modelPath)")

        // Create session
        let options = try ORTSessionOptions()
        self.session = try ORTSession(
            env: env,
            modelPath: modelPath,
            sessionOptions: options
        )

        print("✅ [OnnxEmbed] ONNX session initialized")
    }

    /// Load tokenizer from app bundle (no network required)
    func loadTokenizer() async throws {
        print("📥 [OnnxEmbed] Loading tokenizer from bundle...")

        // Try folder reference first (blue folder in Xcode)
        if let tokenizerPath = Bundle.main.path(
            forResource: "all-minilm-l6-v2-tokenizer",
            ofType: nil
        ) {
            let tokenizerURL = URL(fileURLWithPath: tokenizerPath)
            self.tokenizer = try await AutoTokenizer.from(modelFolder: tokenizerURL)
            print("✅ [OnnxEmbed] Tokenizer loaded from folder reference")
            return
        }

        // Fallback: files copied to bundle root (individual files in Copy Bundle Resources)
        guard let resourceURL = Bundle.main.resourceURL,
              FileManager.default.fileExists(atPath: resourceURL.appendingPathComponent("tokenizer.json").path) else {
            throw EmbeddingError.tokenizerNotFound(
                "Tokenizer files not found. Add tokenizer.json, tokenizer_config.json, config.json to Copy Bundle Resources."
            )
        }

        self.tokenizer = try await AutoTokenizer.from(modelFolder: resourceURL)
        print("✅ [OnnxEmbed] Tokenizer loaded from bundle root")
    }

    /// Encode text to embedding vector
    func encode(_ text: String) async throws -> [Float] {
        guard let session = session else {
            throw EmbeddingError.sessionNotInitialized
        }

        guard let tokenizer = tokenizer else {
            throw EmbeddingError.tokenizerNotLoaded
        }

        // 1. Tokenize text
        let rawTokenIds = try tokenizer.encode(text: text)

        // Truncate if needed
        let inputIds = Array(rawTokenIds.prefix(maxSequenceLength))

        // Create attention mask (all 1s for real tokens)
        let attentionMask = Array(repeating: 1, count: inputIds.count)

        // Token type IDs (all zeros for single sentence)
        let tokenTypeIds = Array(repeating: 0, count: inputIds.count)

        // 2. Create ONNX input tensors
        let inputIdsTensor = try createTensor(
            from: inputIds.map { Int64($0) },
            shape: [1, inputIds.count]
        )

        let attentionMaskTensor = try createTensor(
            from: attentionMask.map { Int64($0) },
            shape: [1, attentionMask.count]
        )

        let tokenTypeIdsTensor = try createTensor(
            from: tokenTypeIds.map { Int64($0) },
            shape: [1, tokenTypeIds.count]
        )

        // 3. Run inference
        let outputs = try session.run(
            withInputs: [
                "input_ids": inputIdsTensor,
                "attention_mask": attentionMaskTensor,
                "token_type_ids": tokenTypeIdsTensor
            ],
            outputNames: ["last_hidden_state"],
            runOptions: nil
        )

        // 4. Extract embeddings
        guard let hiddenStateTensor = outputs["last_hidden_state"],
              let hiddenStateData = try hiddenStateTensor.tensorData() as Data? else {
            throw EmbeddingError.outputExtractionFailed
        }

        // Convert to Float array
        let hiddenStates = hiddenStateData.withUnsafeBytes { ptr in
            Array(ptr.bindMemory(to: Float.self))
        }

        // 5. Mean pooling (average token embeddings, weighted by attention mask)
        let embedding = try meanPooling(
            hiddenStates: hiddenStates,
            attentionMask: attentionMask,
            sequenceLength: inputIds.count,
            hiddenSize: 384
        )

        return embedding
    }

    /// Batch encode multiple texts
    func batchEncode(_ texts: [String]) async throws -> [[Float]] {
        var embeddings: [[Float]] = []

        for text in texts {
            let embedding = try await encode(text)
            embeddings.append(embedding)
        }

        return embeddings
    }

    // MARK: - Helper Methods

    /// Create ONNX tensor from Int64 array
    private func createTensor(from data: [Int64], shape: [Int]) throws -> ORTValue {
        let dataSize = data.count * MemoryLayout<Int64>.size
        let inputData = NSMutableData(bytes: data, length: dataSize)

        let shape = shape.map { NSNumber(value: $0) }

        return try ORTValue(
            tensorData: inputData,
            elementType: .int64,
            shape: shape
        )
    }

    /// Mean pooling: average token embeddings weighted by attention mask
    private func meanPooling(
        hiddenStates: [Float],
        attentionMask: [Int],
        sequenceLength: Int,
        hiddenSize: Int
    ) throws -> [Float] {
        guard hiddenStates.count == sequenceLength * hiddenSize else {
            throw EmbeddingError.dimensionMismatch
        }

        var pooled = [Float](repeating: 0, count: hiddenSize)
        var sumMask: Float = 0

        // Sum embeddings for tokens with attention_mask = 1
        for tokenIdx in 0..<sequenceLength {
            let mask = Float(attentionMask[tokenIdx])
            sumMask += mask

            for dimIdx in 0..<hiddenSize {
                let embedIdx = tokenIdx * hiddenSize + dimIdx
                pooled[dimIdx] += hiddenStates[embedIdx] * mask
            }
        }

        // Average by dividing by sum of mask
        guard sumMask > 0 else {
            throw EmbeddingError.emptyAttentionMask
        }

        for i in 0..<hiddenSize {
            pooled[i] /= sumMask
        }

        return pooled
    }

    /// L2 normalize embedding
    func normalize(_ embedding: [Float]) -> [Float] {
        let norm = sqrt(embedding.reduce(0) { $0 + $1 * $1 })
        guard norm > 0 else { return embedding }
        return embedding.map { $0 / norm }
    }
}

// MARK: - Error Types

enum EmbeddingError: LocalizedError {
    case modelNotFound(String)
    case tokenizerNotFound(String)
    case sessionNotInitialized
    case tokenizerNotLoaded
    case outputExtractionFailed
    case dimensionMismatch
    case emptyAttentionMask

    var errorDescription: String? {
        switch self {
        case .modelNotFound(let message):
            return message
        case .tokenizerNotFound(let message):
            return message
        case .sessionNotInitialized:
            return "ONNX session not initialized"
        case .tokenizerNotLoaded:
            return "Tokenizer not loaded. Call loadTokenizer() first"
        case .outputExtractionFailed:
            return "Failed to extract output from ONNX model"
        case .dimensionMismatch:
            return "Hidden state dimensions don't match expected shape"
        case .emptyAttentionMask:
            return "Attention mask is empty or all zeros"
        }
    }
}

// MARK: - Setup Instructions

/*
 To use ONNX embeddings:

 1. ONNX model (already bundled as all-minilm-l6-v2.onnx)

 2. Tokenizer files (already bundled in all-minilm-l6-v2-tokenizer/):
    - tokenizer.json
    - tokenizer_config.json
    - config.json

 3. Usage:
    let embeddings = try OnnxEmbeddings()
    try await embeddings.loadTokenizer()  // Loads from bundle, no network
    let vector = try await embeddings.encode("Hello world")
 */
