//
//  GrammarText.swift
//  LocalVoice
//
//  Pure text logic for the grammar coach: filler removal, normalisation and
//  word-level diff. No model, no UI. Ported from the Python harness in
//  tools/grammar/bakeoff.py, where the same logic was tested on 55 sentences.
//

import Foundation

/// One correction for one spoken sentence.
struct GrammarCorrection: Identifiable, Equatable {
    let id = UUID()
    let date = Date()
    /// What was said, fillers removed.
    let original: String
    /// What the model suggests.
    let corrected: String
    /// Word-level edits, e.g. "go -> goes", "+a", "-am".
    let edits: [String]

    static func == (lhs: GrammarCorrection, rhs: GrammarCorrection) -> Bool { lhs.id == rhs.id }
}

enum GrammarText {

    // MARK: - Filler removal

    private static let fillers: Set<String> = ["um", "uh", "er", "erm", "hmm", "mm", "ah", "eh", "umm", "uhh"]
    /// Removed only when set off by commas, so the verb "like" and a real "I mean it" stay.
    private static let markers = ["you know", "i mean", "like", "well", "so", "yeah"]

    /// Letters, digits, underscore and apostrophe only, lowercased. Mirrors re.sub(r"[^\w']", "", w).lower().
    private static func core(_ word: String) -> String {
        String(word.lowercased().unicodeScalars.filter {
            CharacterSet.alphanumerics.contains($0) || $0 == "_" || $0 == "'"
        })
    }

    private static func replacing(_ text: String, pattern: String, with template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return text }
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: template)
    }

    /// Remove fillers, comma-delimited discourse markers and immediate repetitions.
    static func prefilter(_ text: String) -> String {
        // 1. Fillers. The comma hanging before one ("should, uh, start") goes with it.
        var kept: [String] = []
        for word in text.split(whereSeparator: { $0.isWhitespace }).map(String.init) {
            if fillers.contains(core(word)) {
                if let last = kept.last, last.hasSuffix(",") {
                    var trimmed = last
                    while trimmed.hasSuffix(",") { trimmed.removeLast() }
                    kept[kept.count - 1] = trimmed
                }
                continue
            }
            kept.append(word)
        }
        var t = kept.joined(separator: " ")

        // 2. Discourse markers: ", like," in the middle, then "Well, ..." at the start.
        for marker in markers {
            t = replacing(t, pattern: ",\\s*\(marker)\\s*,", with: " ")
        }
        let start = markers.joined(separator: "|")
        var previous: String? = nil
        while previous != t {
            previous = t
            t = replacing(t, pattern: "^\\s*(?:\(start))\\s*,\\s*", with: "")
        }
        kept = t.split(whereSeparator: { $0.isWhitespace }).map(String.init)

        // 3. Collapse immediate repetitions of 1-3 word spans: "I I", "the the", "it's it's".
        var changed = true
        while changed {
            changed = false
            for n in [3, 2, 1] {
                var i = 0
                var out: [String] = []
                while i < kept.count {
                    let a = kept[i..<min(i + n, kept.count)].map { core($0) }
                    let b = kept[min(i + n, kept.count)..<min(i + 2 * n, kept.count)].map { core($0) }
                    if a.count == n, a == b, a.allSatisfy({ !$0.isEmpty }) {
                        out.append(contentsOf: kept[(i + n)..<(i + 2 * n)]) // keep the second copy
                        i += 2 * n
                        changed = true
                    } else {
                        out.append(kept[i])
                        i += 1
                    }
                }
                kept = out
            }
        }

        var s = kept.joined(separator: " ").trimmingCharacters(in: .whitespaces)
        s = replacing(s, pattern: "^[,\\s]+", with: "")
        if let first = s.first {
            s = first.uppercased() + String(s.dropFirst())
        }
        return s
    }

    // MARK: - Normalisation

    private static let contractions: [String: [String]] = [
        "won't": ["will", "not"], "can't": ["can", "not"], "shan't": ["shall", "not"],
        "cannot": ["can", "not"], "i'm": ["i", "am"],
        "gonna": ["going", "to"], "wanna": ["want", "to"], "gotta": ["got", "to"],
    ]

    /// Lowercase, expand contractions, drop punctuation. Punctuation, capitalisation and
    /// contraction differences are transcription artifacts and must never count as edits.
    static func normalize(_ text: String) -> [String] {
        let t = text.lowercased()
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: "`", with: "'")
        guard let regex = try? NSRegularExpression(pattern: "[a-z0-9]+(?:'[a-z]+)?") else { return [] }
        var out: [String] = []
        for match in regex.matches(in: t, range: NSRange(t.startIndex..., in: t)) {
            guard let range = Range(match.range, in: t) else { continue }
            let w = String(t[range])
            if let expanded = contractions[w] {
                out.append(contentsOf: expanded)
            } else if w.hasSuffix("n't") {
                out.append(contentsOf: [String(w.dropLast(3)), "not"])
            } else if w.hasSuffix("'re") {
                out.append(contentsOf: [String(w.dropLast(3)), "are"])
            } else if w.hasSuffix("'ve") {
                out.append(contentsOf: [String(w.dropLast(3)), "have"])
            } else if w.hasSuffix("'ll") {
                out.append(contentsOf: [String(w.dropLast(3)), "will"])
            } else {
                out.append(w) // 's and 'd are ambiguous, left as they are
            }
        }
        return out
    }

    // MARK: - Diff

    /// Word-level edits between two token lists, as readable strings.
    /// Longest-common-subsequence alignment; adjacent deletes and inserts merge into a replacement.
    static func diffEdits(_ src: [String], _ hyp: [String]) -> [String] {
        let n = src.count, m = hyp.count
        var lcs = Array(repeating: Array(repeating: 0, count: m + 1), count: n + 1)
        if n > 0 && m > 0 {
            for i in stride(from: n - 1, through: 0, by: -1) {
                for j in stride(from: m - 1, through: 0, by: -1) {
                    lcs[i][j] = src[i] == hyp[j] ? lcs[i + 1][j + 1] + 1 : max(lcs[i + 1][j], lcs[i][j + 1])
                }
            }
        }
        var edits: [String] = []
        var removed: [String] = []
        var added: [String] = []
        func flush() {
            if !removed.isEmpty && !added.isEmpty {
                edits.append("\(removed.joined(separator: " ")) -> \(added.joined(separator: " "))")
            } else if !removed.isEmpty {
                edits.append("-\(removed.joined(separator: " "))")
            } else if !added.isEmpty {
                edits.append("+\(added.joined(separator: " "))")
            }
            removed.removeAll()
            added.removeAll()
        }
        var i = 0, j = 0
        while i < n || j < m {
            if i < n, j < m, src[i] == hyp[j] {
                flush()
                i += 1
                j += 1
            } else if i < n, j == m || lcs[i + 1][j] >= lcs[i][j + 1] {
                removed.append(src[i])
                i += 1
            } else {
                added.append(hyp[j])
                j += 1
            }
        }
        flush()
        return edits
    }

    // MARK: - Gate

    /// Sentences shorter than this are not checked: fragments like "Yeah, okay" carry no grammar.
    static let minimumWords = 3

    /// Returns a correction when the model's rewrite differs in real words, otherwise nil (stay silent).
    static func correction(fluent: String, modelOutput: String) -> GrammarCorrection? {
        let edits = diffEdits(normalize(fluent), normalize(modelOutput))
        guard !edits.isEmpty else { return nil }
        return GrammarCorrection(original: fluent, corrected: modelOutput, edits: edits)
    }
}
