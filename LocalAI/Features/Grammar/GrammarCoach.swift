//
//  GrammarCoach.swift
//  LocalVoice
//
//  Checks each finished spoken sentence for grammar mistakes.
//
//  Pipeline:  utterance -> remove fillers -> model rewrite -> word diff -> gate
//  The gate is what keeps the coach quiet: no real word change, no correction.
//

import Foundation
import Combine

@MainActor
final class GrammarCoach: ObservableObject {

    static let shared = GrammarCoach()

    /// Corrections from this app session, newest last. Feeds a future review screen.
    @Published private(set) var history: [GrammarCorrection] = []
    /// Set when the model could not be loaded; the coach then stays silent.
    @Published private(set) var loadError: String?

    private static let enabledKey = "grammar_coach_enabled"

    /// On by default. Stored in UserDefaults so a settings toggle can bind to it later.
    var isEnabled: Bool {
        get { UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: Self.enabledKey)
            objectWillChange.send()
        }
    }

    private var corrector: GrammarCorrector?
    private var didRunSelfTest = false

    private init() {}

    /// Returns a correction for one spoken sentence, or nil when there is nothing to say.
    func check(_ utterance: String) async -> GrammarCorrection? {
        guard isEnabled, loadError == nil else { return nil }

        let fluent = GrammarText.prefilter(utterance)
        guard GrammarText.normalize(fluent).count >= GrammarText.minimumWords else { return nil }

        do {
            let corrector = try await loadCorrector()
            #if DEBUG
            if !didRunSelfTest {
                didRunSelfTest = true
                await runSelfTest(corrector)
            }
            #endif
            let started = Date()
            let output = try await corrector.correct(fluent)
            let ms = Int(Date().timeIntervalSince(started) * 1000)
            let correction = GrammarText.correction(fluent: fluent, modelOutput: output)
            print("📝 [Grammar] \(ms) ms | \"\(fluent)\" -> \"\(output)\" | edits: \(correction?.edits ?? [])")
            if let correction {
                history.append(correction)
            }
            return correction
        } catch {
            print("❌ [Grammar] \(error.localizedDescription)")
            loadError = error.localizedDescription
            return nil
        }
    }

    func clearHistory() {
        history.removeAll()
    }

    /// Loading two ONNX sessions takes a moment, so it happens off the main thread.
    private func loadCorrector() async throws -> GrammarCorrector {
        if let corrector { return corrector }
        let created = try await Task.detached(priority: .userInitiated) {
            try GrammarCorrector()
        }.value
        corrector = created
        return created
    }

    // MARK: - Self-test (debug builds, once per launch)

    /// Replays sentences whose token ids and outputs were recorded from the Python reference.
    /// A tokenizer mismatch here means the Swift tokenizer disagrees with the one the model
    /// was exported with, which would quietly degrade every correction.
    private func runSelfTest(_ corrector: GrammarCorrector) async {
        guard let url = Bundle.main.url(forResource: "gec_test_vectors", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let vectors = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            print("⚠️ [Grammar] self-test skipped: gec_test_vectors.json not in bundle")
            return
        }
        var tokenizerOK = 0, outputOK = 0
        for vector in vectors {
            guard let text = vector["text"] as? String,
                  let expectedIds = (vector["input_ids"] as? [NSNumber])?.map({ $0.int64Value }),
                  let expectedOut = (vector["output_ids"] as? [NSNumber])?.map({ $0.int64Value }) else { continue }
            do {
                let ids = try await corrector.tokenize(text)
                if ids == expectedIds {
                    tokenizerOK += 1
                } else {
                    print("⚠️ [Grammar] tokenizer mismatch for \"\(text)\"\n   got      \(ids)\n   expected \(expectedIds)")
                }
                // Feed the reference ids, so a tokenizer problem cannot hide a model problem.
                let out = try await corrector.generate(expectedIds)
                if out == expectedOut {
                    outputOK += 1
                } else {
                    print("⚠️ [Grammar] model output mismatch for \"\(text)\"\n   got      \(out)\n   expected \(expectedOut)")
                }
            } catch {
                print("⚠️ [Grammar] self-test error for \"\(text)\": \(error.localizedDescription)")
            }
        }
        let verdict = tokenizerOK == vectors.count && outputOK == vectors.count ? "PASS" : "FAIL"
        print("🧪 [Grammar] self-test \(verdict): tokenizer \(tokenizerOK)/\(vectors.count), model \(outputOK)/\(vectors.count)")
    }
}
