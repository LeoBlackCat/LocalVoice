//
//  GrammarCorrector.swift
//  LocalVoice
//
//  Runs Unbabel/gec-t5_small (Apache 2.0) with ONNX Runtime: text in, corrected text out.
//
//  Two bundled models, exported by tools/grammar/export_gec_onnx.py:
//    gec_encoder.onnx   input_ids, attention_mask -> last_hidden_state
//    gec_decoder.onnx   decoder_input_ids, encoder_hidden_states, encoder_attention_mask
//                       -> next_token (the argmax, shape [1])
//
//  Decoding is greedy and re-runs the decoder for every new token. For one spoken
//  sentence on T5-small that is cheap, and it keeps this file free of cache plumbing.
//  The same loop is verified in Python against PyTorch on the 55-sentence test set.
//
//  An actor, so inference never runs on the main thread.
//

import Foundation
import OnnxRuntimeBindings
import Tokenizers

actor GrammarCorrector {

    private let env: ORTEnv
    private let encoder: ORTSession
    private let decoder: ORTSession
    private var tokenizer: Tokenizer?

    private let prefix = "gec: "
    private let padToken: Int64 = 0   // T5 starts decoding from <pad>
    private let eosToken: Int64 = 1
    private let maxInputTokens = 128
    private let maxNewTokens = 96

    init() throws {
        env = try ORTEnv(loggingLevel: .warning)
        let options = try ORTSessionOptions()
        encoder = try ORTSession(env: env, modelPath: try Self.bundlePath("gec_encoder", "onnx"), sessionOptions: options)
        decoder = try ORTSession(env: env, modelPath: try Self.bundlePath("gec_decoder", "onnx"), sessionOptions: options)
    }

    // MARK: - Public

    /// Returns the model's corrected version of one sentence.
    func correct(_ text: String) async throws -> String {
        let inputIds = try await tokenize(text)
        let outputIds = try generate(inputIds)
        guard let tokenizer else { throw Self.failure("Tokenizer not loaded") }
        let decoded = try tokenizer.decode(tokens: outputIds.map { Int($0) })
        return decoded.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Token ids exactly as fed to the encoder. Exposed for the self-test.
    func tokenize(_ text: String) async throws -> [Int64] {
        try await loadTokenizerIfNeeded()
        guard let tokenizer else { throw Self.failure("Tokenizer not loaded") }
        var ids = try tokenizer.encode(text: prefix + text).map { Int64($0) }
        // The model expects exactly one end-of-sequence token; tokenizer versions differ on adding it.
        ids.removeAll { $0 == eosToken }
        ids = Array(ids.prefix(maxInputTokens - 1))
        ids.append(eosToken)
        return ids
    }

    /// Greedy decoding. Exposed for the self-test.
    func generate(_ inputIds: [Int64]) throws -> [Int64] {
        let inputTensor = try Self.tensor(inputIds)
        let maskTensor = try Self.tensor(Array(repeating: Int64(1), count: inputIds.count))

        let encoded = try encoder.run(
            withInputs: ["input_ids": inputTensor, "attention_mask": maskTensor],
            outputNames: ["last_hidden_state"],
            runOptions: nil
        )
        guard let hidden = encoded["last_hidden_state"] else {
            throw Self.failure("Encoder returned no output")
        }

        var generated: [Int64] = [padToken]
        for _ in 0..<maxNewTokens {
            let step = try decoder.run(
                withInputs: [
                    "decoder_input_ids": try Self.tensor(generated),
                    "encoder_hidden_states": hidden,
                    "encoder_attention_mask": maskTensor,
                ],
                outputNames: ["next_token"],
                runOptions: nil
            )
            guard let nextValue = step["next_token"] else {
                throw Self.failure("Decoder returned no output")
            }
            let data = try nextValue.tensorData() as Data
            guard data.count >= MemoryLayout<Int64>.size else {
                throw Self.failure("Decoder output too short")
            }
            let next = data.withUnsafeBytes { $0.loadUnaligned(as: Int64.self) }
            if next == eosToken { break }
            generated.append(next)
        }
        return Array(generated.dropFirst())
    }

    // MARK: - Tokenizer

    /// The tokenizer files are bundled under unique names (the bundle already holds another
    /// model's tokenizer.json). They are copied into a private folder under the names the
    /// tokenizer library expects.
    private func loadTokenizerIfNeeded() async throws {
        if tokenizer != nil { return }
        let fm = FileManager.default
        let folder = fm.temporaryDirectory.appendingPathComponent("gec-t5-tokenizer", isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)

        let files = [
            ("gec_tokenizer", "json", "tokenizer.json"),
            ("gec_tokenizer_config", "json", "tokenizer_config.json"),
        ]
        for (name, ext, target) in files {
            let source = URL(fileURLWithPath: try Self.bundlePath(name, ext))
            let destination = folder.appendingPathComponent(target)
            if fm.fileExists(atPath: destination.path) {
                try fm.removeItem(at: destination)
            }
            try fm.copyItem(at: source, to: destination)
        }
        let config = folder.appendingPathComponent("config.json")
        try Data("{\"model_type\": \"t5\"}".utf8).write(to: config)

        tokenizer = try await AutoTokenizer.from(modelFolder: folder)
    }

    // MARK: - Helpers

    private static func tensor(_ values: [Int64]) throws -> ORTValue {
        let data = NSMutableData(bytes: values, length: values.count * MemoryLayout<Int64>.size)
        return try ORTValue(
            tensorData: data,
            elementType: .int64,
            shape: [1, NSNumber(value: values.count)]
        )
    }

    /// Finds a bundled resource whether Xcode copied it to the bundle root or kept its folder.
    private static func bundlePath(_ name: String, _ ext: String) throws -> String {
        if let path = Bundle.main.path(forResource: name, ofType: ext) {
            return path
        }
        if let root = Bundle.main.resourceURL,
           let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) {
            for case let url as URL in walker where url.lastPathComponent == "\(name).\(ext)" {
                return url.path
            }
        }
        throw failure("\(name).\(ext) is not in the app bundle. Run tools/grammar/export_gec_onnx.py and add its output to LocalAI/Resources.")
    }

    private static func failure(_ message: String) -> NSError {
        NSError(domain: "GrammarCorrector", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
