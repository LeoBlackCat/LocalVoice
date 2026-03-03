// LlamaContext.swift
// Swift wrapper for llama.cpp C API
// Based on llama.cpp/examples/llama.swiftui

import Foundation

// Import the llama.cpp C API
// You'll get this after building llama.cpp with `make swift`
import llama
#if canImport(Metal)
import Metal
#endif
import Darwin

// MARK: - Batch Helper Functions

public func llama_batch_clear(_ batch: inout llama_batch) {
    batch.n_tokens = 0
}

public func llama_batch_add(_ batch: inout llama_batch, _ id: llama_token, _ pos: llama_pos, _ seq_ids: [llama_seq_id], _ logits: Bool) {
    // Safety check to prevent crash
    guard let seqIdArray = batch.seq_id[Int(batch.n_tokens)] else {
        print("❌ [llama_batch_add] seq_id array is nil at position \(batch.n_tokens)")
        print("   This usually means the batch is full or not properly initialized")
        print("   Current batch size: \(batch.n_tokens)")
        return
    }

    batch.token   [Int(batch.n_tokens)] = id
    batch.pos     [Int(batch.n_tokens)] = pos
    batch.n_seq_id[Int(batch.n_tokens)] = Int32(seq_ids.count)
    for i in 0..<seq_ids.count {
        seqIdArray[Int(i)] = seq_ids[i]
    }
    batch.logits  [Int(batch.n_tokens)] = logits ? 1 : 0

    batch.n_tokens += 1
}

// MARK: - LlamaContext

actor LlamaContext {
#if !targetEnvironment(simulator)
    /// Check if device has a modern GPU (Apple8+ = A14 and newer)
    /// Older devices (iPhone 11/A13 and earlier) have Metal issues with llama.cpp
    private static var isModernGPU: Bool {
#if canImport(Metal)
        guard let device = MTLCreateSystemDefaultDevice() else { return false }
        if #available(iOS 18.0, macOS 15.0, *) {
            // Apple8 = A14, Apple9 = A15/A16, Apple10 = A17+
            return device.supportsFamily(.apple8) || device.supportsFamily(.apple9)
        }
        return false
#else
        return false
#endif
    }

    private static var shouldUseMetalAcceleration: Bool {
        // Check user setting first (defaults to true)
        guard LLMBackendType.useMetalGPU else {
            return false
        }
        // Check if device has modern GPU (Apple8+ / A14+)
        // Older GPUs (A13 and below) have Metal performance issues with llama.cpp
        guard isModernGPU else {
            return false
        }
        // Metal is available and device is modern
#if canImport(Metal)
        return MTLCreateSystemDefaultDevice() != nil
#else
        return false
#endif
    }

    private static func disableMetalResidencyIfNeeded() {
        print("🔍 Checking Metal compatibility for LLM...")
        fflush(stdout)

        if !LLMBackendType.useMetalGPU {
            // User disabled Metal in settings
            setenv("GGML_USE_METAL", "0", 1)
            setenv("GGML_METAL_DISABLE", "1", 1)
            print("🔧 Metal DISABLED by user setting, using CPU")
            fflush(stdout)
        } else if !isModernGPU {
            // Older device - disable Metal for stability
            setenv("GGML_USE_METAL", "0", 1)
            setenv("GGML_METAL_DISABLE", "1", 1)
            print("🔧 Metal DISABLED (older GPU - A13 and below have issues)")
            fflush(stdout)
        } else if shouldUseMetalAcceleration {
            print("✅ Metal acceleration ENABLED for LLM inference")
            fflush(stdout)
        } else {
            print("🔧 Metal not available, using CPU")
            fflush(stdout)
        }
    }

    private static func debugLogMetalDecision() {
#if canImport(Metal)
        if let device = MTLCreateSystemDefaultDevice() {
            if #available(iOS 18.0, macOS 15.0, *) {
                let apple8 = device.supportsFamily(.apple8)
                let apple9 = device.supportsFamily(.apple9)
                print("🔍 Metal device: \(device.name) | Apple8=\(apple8) | Apple9=\(apple9)")
                fflush(stdout)
            } else {
                print("🔍 Metal device: \(device.name) | iOS < 18.0")
                fflush(stdout)
            }
        } else {
            print("🔍 Metal device unavailable, defaulting to CPU decode")
            fflush(stdout)
        }
#endif
    }
#else
    private static let shouldUseMetalAcceleration = false
    private static func disableMetalResidencyIfNeeded() {}
    private static func debugLogMetalDecision() {}
#endif

    private var model: OpaquePointer?
    private var context: OpaquePointer?
    private var vocab: OpaquePointer?
    private var batch: llama_batch
    private var tokens: [llama_token] = []

    var modelPath: String

    init(modelPath: String) throws {
        self.modelPath = modelPath

        // CRITICAL: Disable Metal BEFORE backend init to prevent crashes on unsupported devices
#if !targetEnvironment(simulator)
        Self.disableMetalResidencyIfNeeded()
        Self.debugLogMetalDecision()
#endif

        // Initialize llama backend (only once per process)
        // Note: llama_backend_init() can be called multiple times safely
        // This MUST happen AFTER Metal env vars are set
        llama_backend_init()
        llama_numa_init(GGML_NUMA_STRATEGY_DISABLED)

        // Set custom log callback to suppress all llama.cpp logs
        llama_log_set({ level, text, user_data in
            // Suppress all llama.cpp output
        }, nil)

        print("✓ Backend initialized")

        // Model parameters
        var model_params = llama_model_default_params()

        // Important: Set devices to NULL to use all available devices
        model_params.devices = nil

#if targetEnvironment(simulator)
        model_params.n_gpu_layers = 0
        print("Running on simulator, Metal disabled")
#else
        if Self.shouldUseMetalAcceleration {
            model_params.n_gpu_layers = 999 // Use all available GPU layers
        } else {
            model_params.n_gpu_layers = 0
            if !LLMBackendType.useMetalGPU {
                print("ℹ️ Using CPU inference (Metal disabled in settings)")
            } else if !Self.isModernGPU {
                print("ℹ️ Using CPU inference (older GPU - A13 and below)")
            } else {
                print("ℹ️ Using CPU inference (Metal not available)")
            }
        }
#endif

        // Load model
        guard let model = llama_model_load_from_file(modelPath, model_params) else {
            throw LlamaError.modelLoadFailed("Failed to load model at \(modelPath)")
        }
        self.model = model

        print("✓ Model loaded successfully")

        // Context parameters
        // Use all available cores for maximum performance (was processorCount - 2)
        let n_threads = max(1, ProcessInfo.processInfo.processorCount)

        var ctx_params = llama_context_default_params()
        ctx_params.n_ctx = 4096 // Context size
        ctx_params.n_batch = 2048 // Increased for TTS prompts (was 512)
        ctx_params.n_threads = Int32(n_threads)
        ctx_params.n_threads_batch = Int32(n_threads)

        // Create context (this may initialize the tokenizer)
        guard let context = llama_init_from_model(model, ctx_params) else {
            llama_model_free(model)
            throw LlamaError.contextCreationFailed("Failed to create context")
        }
        self.context = context

        print("✓ Context created")

        // Initialize batch with larger size to handle TTS prompts
        self.batch = llama_batch_init(2048, 0, 1)

        // Get vocab LAST (after everything else is initialized)
        self.vocab = llama_model_get_vocab(model)

        print("✅ Loaded llama.cpp model: \(modelPath). Context size: \(ctx_params.n_ctx) Batch size: \(ctx_params.n_batch). Threads: \(n_threads)")
#if targetEnvironment(simulator)
        print("   GPU: Disabled (simulator)")
#else
        if Self.shouldUseMetalAcceleration {
            print("   GPU: Metal enabled")
        } else if !LLMBackendType.useMetalGPU {
            print("   GPU: Disabled (user setting)")
        } else if !Self.isModernGPU {
            print("   GPU: Disabled (older GPU - A13 and below)")
        } else {
            print("   GPU: Not available, using CPU")
        }
#endif
    }

    deinit {
        llama_batch_free(batch)
        if let ctx = context {
            llama_free(ctx)
        }
        if let mdl = model {
            llama_free_model(mdl)
        }
        // Note: Don't call llama_backend_free() here
        // The backend should persist for the lifetime of the app
        // Calling it can cause crashes if other operations are still using it
    }

    /// Tokenize text (actor-isolated version)
    private func tokenize(text: String, addBos: Bool = true) -> [llama_token] {
        guard let vocab = vocab else {
            print("❌ Vocab is null in tokenize")
            return []
        }
        return Self.tokenizeNonisolated(text: text, vocab: vocab, addBos: addBos)
    }

    /// Tokenize text (nonisolated version)
    nonisolated private static func tokenizeNonisolated(text: String, vocab: OpaquePointer, addBos: Bool = true) -> [llama_token] {

        // Allocate buffer with extra space
        let utf8Count = text.utf8.count
        let bufferSize = utf8Count + (addBos ? 1 : 0) + 256 // Extra space for BOS and special tokens
        let tokens = UnsafeMutablePointer<llama_token>.allocate(capacity: bufferSize)
        defer { tokens.deallocate() }

        print("   Tokenizing: '\(text.prefix(50))...' (length: \(utf8Count))")

        // CRITICAL: Pass vocab, not model!
        // special = true to parse <|speech_XXX|> as single tokens
        let tokenCount = llama_tokenize(
            vocab,
            text,
            Int32(utf8Count),
            tokens,
            Int32(bufferSize),
            addBos,
            true // special tokens - MUST be true for <|speech_XXX|> tokens
        )

        guard tokenCount >= 0 else {
            print("❌ Tokenization failed: returned \(tokenCount)")
            return []
        }

        print("   Tokenized into \(tokenCount) tokens")

        return Array(UnsafeBufferPointer(start: tokens, count: Int(tokenCount)))
    }

    /// Performance metrics from generation
    struct GenerationMetrics {
        let promptTokens: Int
        let generatedTokens: Int
        let promptProcessingTime: TimeInterval  // Time to first token (TTFT)
        let generationTime: TimeInterval        // Time spent generating tokens
        let totalTime: TimeInterval
        let stopReason: String

        var tokensPerSecond: Double {
            generationTime > 0 ? Double(generatedTokens) / generationTime : 0
        }

        var promptTokensPerSecond: Double {
            promptProcessingTime > 0 ? Double(promptTokens) / promptProcessingTime : 0
        }
    }

    /// Generate text with sampling
    func generate(
        prompt: String,
        maxTokens: Int32 = 2048,
        temperature: Float = 1.0,
        topK: Int32 = 50,
        topP: Float = 0.95,
        stopSequences: [String] = [],
        useRandomSeed: Bool = false
    ) throws -> (text: String, elapsedTime: TimeInterval, stopReason: String, tokensGenerated: Int, metrics: GenerationMetrics) {
        let startTime = Date()
        guard let model = model,
              let context = context,
              let vocab = vocab else {
            throw LlamaError.notInitialized
        }

        // Creating sampler and setting all parameters
        let seed = useRandomSeed ? UInt32.random(in: 0..<UInt32.max) : 1234
        let sampler = llama_sampler_chain_init(llama_sampler_chain_default_params())
        llama_sampler_chain_add(sampler, llama_sampler_init_temp(temperature))
        llama_sampler_chain_add(sampler, llama_sampler_init_top_k(topK))
        llama_sampler_chain_add(sampler, llama_sampler_init_top_p(topP, 1))
        llama_sampler_chain_add(sampler, llama_sampler_init_dist(seed))

        defer {
            llama_sampler_free(sampler)
        }

        // Clear KV cache before new generation (critical!)
        llama_memory_clear(llama_get_memory(context), false)

        // Tokenize prompt
        let promptTokens = tokenize(text: prompt, addBos: true)
        let promptTokenCount = promptTokens.count

        // Validate prompt size
        guard promptTokens.count < 2048 else {
            throw LlamaError.decodeFailed("Prompt too long: \(promptTokens.count) tokens (max 2048)")
        }

        // Clear batch
        llama_batch_free(batch)
        batch = llama_batch_init(2048, 0, 1)

        // Add prompt tokens to batch
        for (i, token) in promptTokens.enumerated() {
            llama_batch_add(&batch, token, Int32(i), [0], false)
        }

        // Set logits for last token
        batch.logits[Int(batch.n_tokens) - 1] = 1

        // Process prompt (measure TTFT - time to first token)
        let promptStartTime = Date()
        if llama_decode(context, batch) != 0 {
            throw LlamaError.decodeFailed("Failed to decode prompt")
        }
        let promptProcessingTime = Date().timeIntervalSince(promptStartTime)

        // Start generation timing
        let generationStartTime = Date()

        // Generate tokens
        var generatedText = ""
        var nCur = batch.n_tokens
        var stopReason = "max_tokens"
        var tokensGenerated = 0

        for i in 0..<maxTokens {
            // Sample next token from the LAST position in the CURRENT batch
            // (not from absolute sequence position!)
            let newToken = llama_sampler_sample(sampler, context, batch.n_tokens - 1)

            // Detokenize first (before checking EOS)
            let piece = tokenToPiece(token: newToken)
            generatedText += piece

            // Check stop sequences BEFORE checking EOS
            if !stopSequences.isEmpty && stopSequences.contains(where: { generatedText.contains($0) }) {
                // Trim stop sequence
                for stopSeq in stopSequences {
                    if let range = generatedText.range(of: stopSeq) {
                        generatedText = String(generatedText[..<range.lowerBound])
                        stopReason = "stop_sequence"
                        tokensGenerated = Int(i)
                        let generationTime = Date().timeIntervalSince(generationStartTime)
                        let totalTime = Date().timeIntervalSince(startTime)
                        let metrics = GenerationMetrics(
                            promptTokens: promptTokenCount,
                            generatedTokens: tokensGenerated,
                            promptProcessingTime: promptProcessingTime,
                            generationTime: generationTime,
                            totalTime: totalTime,
                            stopReason: stopReason
                        )
                        print("   [LlamaContext] ✅ Hit stop sequence: \(stopSeq)")
                        return (generatedText, totalTime, stopReason, tokensGenerated, metrics)
                    }
                }
                break
            }

            // Check for EOS after stop sequences
            if llama_vocab_is_eog(vocab, newToken) {
                stopReason = "eos_token"
                tokensGenerated = Int(i)
                print("   [LlamaContext] ⚠️ Hit EOS token at position \(i)")
                print("   [LlamaContext] Generated text so far: \(generatedText.prefix(200))...")
                break
            }

            // Prepare next batch
            llama_batch_clear(&batch)
            llama_batch_add(&batch, newToken, nCur, [0], true)

            nCur += 1

            // Decode
            if llama_decode(context, batch) != 0 {
                stopReason = "decode_failed"
                tokensGenerated = Int(i)
                break
            }

            // Update token count if reached max
            if i == maxTokens - 1 {
                tokensGenerated = Int(maxTokens)
            }
        }

        let generationTime = Date().timeIntervalSince(generationStartTime)
        let totalTime = Date().timeIntervalSince(startTime)
        let metrics = GenerationMetrics(
            promptTokens: promptTokenCount,
            generatedTokens: tokensGenerated,
            promptProcessingTime: promptProcessingTime,
            generationTime: generationTime,
            totalTime: totalTime,
            stopReason: stopReason
        )
        return (generatedText, totalTime, stopReason, tokensGenerated, metrics)
    }

    /// Generate text as stream (yields tokens as they're generated)
    func generateStream(
        prompt: String,
        maxTokens: Int32 = 2048,
        temperature: Float = 1.0,
        topK: Int32 = 50,
        topP: Float = 0.95,
        stopSequences: [String] = [],
        useRandomSeed: Bool = false
    ) -> AsyncStream<String> {

        return AsyncStream { continuation in
            // Use Task.detached to allow concurrent token processing
            Task.detached {
                await self.generateStreamSync(
                    prompt: prompt,
                    maxTokens: maxTokens,
                    temperature: temperature,
                    topK: topK,
                    topP: topP,
                    stopSequences: stopSequences,
                    useRandomSeed: useRandomSeed,
                    continuation: continuation
                )
            }
        }
    }

    /// Internal streaming method (runs in detached task)
    nonisolated private func generateStreamSync(
        prompt: String,
        maxTokens: Int32,
        temperature: Float,
        topK: Int32,
        topP: Float,
        stopSequences: [String],
        useRandomSeed: Bool,
        continuation: AsyncStream<String>.Continuation
    ) async {
        // Capture actor-isolated properties
        let capturedModel: OpaquePointer?
        let capturedContext: OpaquePointer?
        let capturedVocab: OpaquePointer?

        // Access actor properties in isolated context
        capturedModel = await self.model
        capturedContext = await self.context
        capturedVocab = await self.vocab

        guard let model = capturedModel,
              let context = capturedContext,
              let vocab = capturedVocab else {
            print("❌ [LlamaContext] Not initialized for streaming")
            continuation.finish()
            return
        }

        // Create sampler
        let seed = useRandomSeed ? UInt32.random(in: 0..<UInt32.max) : 1234
        let sampler = llama_sampler_chain_init(llama_sampler_chain_default_params())
        llama_sampler_chain_add(sampler, llama_sampler_init_temp(temperature))
        llama_sampler_chain_add(sampler, llama_sampler_init_top_k(topK))
        llama_sampler_chain_add(sampler, llama_sampler_init_top_p(topP, 1))
        llama_sampler_chain_add(sampler, llama_sampler_init_dist(seed))

        defer {
            llama_sampler_free(sampler)
        }

        // Clear KV cache
        llama_memory_clear(llama_get_memory(context), false)

        // Tokenize prompt
        let promptTokens = Self.tokenizeNonisolated(text: prompt, vocab: vocab, addBos: true)

        guard promptTokens.count < 2048 else {
            print("❌ [LlamaContext] Prompt too long: \(promptTokens.count)")
            continuation.finish()
            return
        }

        // Create local batch for streaming (not actor's batch)
        var streamBatch = llama_batch_init(2048, 0, 1)
        defer {
            llama_batch_free(streamBatch)
        }

        // Add prompt tokens
        for (i, token) in promptTokens.enumerated() {
            llama_batch_add(&streamBatch, token, Int32(i), [0], false)
        }
        streamBatch.logits[Int(streamBatch.n_tokens) - 1] = 1

        // Process prompt
        if llama_decode(context, streamBatch) != 0 {
            print("❌ [LlamaContext] Failed to decode prompt")
            continuation.finish()
            return
        }

        // Generate tokens one by one
        var generatedText = ""
        var nCur = streamBatch.n_tokens
        var tokenCount = 0

        for i in 0..<maxTokens {
            // Sample token
            let newToken = llama_sampler_sample(sampler, context, streamBatch.n_tokens - 1)

            // Convert to text
            let piece = Self.tokenToPieceNonisolated(token: newToken, vocab: vocab)
            generatedText += piece
            tokenCount += 1

            // Yield token immediately
            continuation.yield(piece)

            // Yield execution to allow consumer to process the token
            await Task.yield()

            // Check stop sequences
            if !stopSequences.isEmpty {
                for stopSeq in stopSequences {
                    if generatedText.contains(stopSeq) {
                        continuation.finish()
                        return
                    }
                }
            }

            // NOTE: Don't check EOS for TTS streaming!
            // The model may output EOS-like tokens during generation.
            // We rely on stop sequences ("<|SPEECH_GENERATION_END|>") instead.
            // If no stop sequence is found, we'll hit maxTokens and stop naturally.

            // Prepare next batch
            llama_batch_clear(&streamBatch)
            llama_batch_add(&streamBatch, newToken, nCur, [0], true)
            nCur += 1

            // Decode
            if llama_decode(context, streamBatch) != 0 {
                print("❌ [LlamaContext] Decode failed at token \(tokenCount)")
                continuation.finish()
                return
            }
        }

        continuation.finish()
    }

    /// Convert token to string piece (actor-isolated version)
    private func tokenToPiece(token: llama_token) -> String {
        guard let vocab = vocab else { return "" }
        return Self.tokenToPieceNonisolated(token: token, vocab: vocab)
    }

    /// Convert token to string piece (nonisolated version)
    nonisolated private static func tokenToPieceNonisolated(token: llama_token, vocab: OpaquePointer) -> String {
        let bufferSize = 128  // Larger buffer for special tokens like <|speech_123|>
        var buffer = [CChar](repeating: 0, count: bufferSize)

        // IMPORTANT: Set special=true to handle <|speech_XXX|> tokens properly
        let nTokens = llama_token_to_piece(vocab, token, &buffer, Int32(bufferSize), 0, true)

        if nTokens < 0 {
            // Buffer too small, try again with larger buffer
            let largerSize = Int(-nTokens)
            var largerBuffer = [CChar](repeating: 0, count: largerSize)
            llama_token_to_piece(vocab, token, &largerBuffer, Int32(largerSize), 0, false)
            return String(cString: largerBuffer)
        }

        return String(cString: buffer)
    }
}

// MARK: - Errors

enum LlamaError: Error, LocalizedError {
    case modelLoadFailed(String)
    case contextCreationFailed(String)
    case notInitialized
    case decodeFailed(String)

    var errorDescription: String? {
        switch self {
        case .modelLoadFailed(let msg): return "Model load failed: \(msg)"
        case .contextCreationFailed(let msg): return "Context creation failed: \(msg)"
        case .notInitialized: return "Llama context not initialized"
        case .decodeFailed(let msg): return "Decode failed: \(msg)"
        }
    }
}
