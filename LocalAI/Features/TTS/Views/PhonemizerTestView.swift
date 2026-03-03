//
//  PhonemizerTestView.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI


// MARK: - Phonemizer Test View

struct PhonemizerTestView: View {
    @State private var inputText: String = ""
    @State private var outputPhonemes: String = ""
    @State private var isProcessing: Bool = false

    private let phonemizer = Phonemizer.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    // Status
                    HStack {
                        Circle()
                            .fill(EspeakWrapper.isInitialized() ? Color.green : Color.red)
                            .frame(width: 10, height: 10)

                        Text(EspeakWrapper.isInitialized() ? "✅ espeak ready" : "❌ espeak not initialized")
                            .font(.caption)
                            .foregroundColor(.secondary)

                        Spacer()
                    }
                    .padding(.horizontal)

                    // Input section
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Input Text")
                            .font(.headline)

                        TextEditor(text: $inputText)
                            .frame(minHeight: 100)
                            .padding(8)
                            .background(Color(.systemGray6))
                            .cornerRadius(8)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                            )

                        Text("Type any English text to convert to IPA phonemes")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding()
                    .background(Color(.systemBackground))
                    .cornerRadius(10)

                    // Convert button
                    Button(action: convertToPhonemes) {
                        HStack {
                            if isProcessing {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                    .padding(.trailing, 8)
                            }

                            Image(systemName: "arrow.right.circle.fill")
                            Text(isProcessing ? "Converting..." : "Convert to Phonemes")
                                .fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(inputText.isEmpty ? Color.gray : Color.blue)
                        .foregroundColor(.white)
                        .cornerRadius(10)
                    }
                    .disabled(inputText.isEmpty || isProcessing)

                    // Output section (show after conversion attempt)
                    if !outputPhonemes.isEmpty || isProcessing {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("IPA Phonemes")
                                .font(.headline)

                            if outputPhonemes.isEmpty {
                                Text("Processing...")
                                    .font(.system(size: 18))
                                    .foregroundColor(.secondary)
                                    .padding()
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(Color(.systemGray6))
                                    .cornerRadius(8)
                            } else {
                                Text(outputPhonemes)
                                    .font(.system(size: 18))
                                    .padding()
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(Color(.systemGray6))
                                    .cornerRadius(8)
                                    .textSelection(.enabled)

                                Text("Tap to copy phonemes • \(outputPhonemes.count) chars")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        .padding()
                        .background(Color(.systemBackground))
                        .cornerRadius(10)
                    }

                    // Quick examples
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Quick Examples")
                            .font(.headline)

                        ForEach(exampleTexts, id: \.self) { example in
                            Button(action: {
                                inputText = example
                                convertToPhonemes()
                            }) {
                                HStack {
                                    Text(example)
                                        .font(.caption)
                                        .foregroundColor(.primary)
                                    Spacer()
                                    Image(systemName: "arrow.right.circle")
                                        .foregroundColor(.blue)
                                }
                                .padding()
                                .background(Color(.systemGray6))
                                .cornerRadius(8)
                            }
                        }
                    }
                    .padding()
                    .background(Color(.systemBackground))
                    .cornerRadius(10)
                }
                .padding()
            }
            .navigationTitle("Phonemizer Test")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private let exampleTexts = [
        "Hey, how's it going?",
        "So I'm live on radio.",
        "I say, well, my dear friend James",
        "The quick brown fox jumps over the lazy dog",
        "I love neural text-to-speech synthesis"
    ]

    // Run quick tests on appear
    private func runQuickTests() {
        let testCases: [(String, String)] = [
            ("Hey, how's it going?", "hˈeɪ, hˌaʊz ɪt ɡˈoʊɪŋ?"),
            ("So I'm live on radio.", "sˌoʊ aɪm lˈaɪv ˌɔn ɹˈeɪdɪˌoʊ."),
        ]

        print("\n" + String(repeating: "=", count: 80))
        print("PHONEMIZER QUICK TESTS")
        print(String(repeating: "=", count: 80))

        Task {
            for (input, expected) in testCases {
                let actual = await phonemizer.phonemize(input)
                let matches = actual == expected

                print("\nTest:")
                print("  Input:    \"\(input)\"")
                print("  Expected: \"\(expected)\"")
                print("  Actual:   \"\(actual)\"")
                print("  Result:   \(matches ? "✅ PASS" : "❌ FAIL")")
            }

            print("\n" + String(repeating: "=", count: 80))
        }
    }

    private func convertToPhonemes() {
        isProcessing = true
        outputPhonemes = ""

        // Use async version to not block UI
        Task {
            let phonemes = await phonemizer.phonemize(inputText)

            await MainActor.run {
                outputPhonemes = phonemes
                isProcessing = false
            }
        }
    }
}
