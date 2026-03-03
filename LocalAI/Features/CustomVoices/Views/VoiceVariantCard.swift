//
//  VoiceVariantCard.swift
//  tts
//
//  Card to display and test a voice variant
//

import SwiftUI

@available(iOS 18.0, *)
struct VoiceVariantCard: View {
    let variant: VoiceVariant
    @Binding var voiceName: String
    @ObservedObject var ttsEngine: SharedTTSEngine
    @ObservedObject var voiceManager: VoiceManager

    @State private var customText: String = ""
    @State private var showingCustomTextInput: Bool = false
    @State private var isTesting: Bool = false
    @State private var showingSaveConfirmation: Bool = false
    @State private var currentRandomPhrase: SamplePhrase = sampleTestPhrases.randomElement()!

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(variant.displayLabel)
                        .font(.headline)
                    Text("\(variant.num_codes) codes • \(String(format: "%.1f", variant.duration_seconds))s")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
                variantIcon
            }

            // Transcript
            VStack(alignment: .leading, spacing: 4) {
                Text("Transcript")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text(variant.transcript)
                    .font(.subheadline)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.systemGray6))
                    .cornerRadius(8)
            }

            Divider()

            // Test Controls
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Test Voice")
                        .font(.subheadline)
                        .fontWeight(.semibold)

                    Spacer()

                    Button {
                        showingCustomTextInput = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "text.bubble")
                            Text("Custom Text")
                        }
                        .font(.caption)
                    }
                    .buttonStyle(.bordered)
                }

                // Play button (uses random phrase)
                Button {
                    testVoice()
                } label: {
                    HStack {
                        if isTesting {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle())
                        } else {
                            Image(systemName: "play.circle.fill")
                        }
                        Text(isTesting ? "Generating..." : "Test with Random Phrase")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(isTesting)

                // Show the phrase that will be used
                VStack(alignment: .leading, spacing: 4) {
                    Text("Phrase:")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(currentRandomPhrase.text)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(3)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(.systemGray6))
                        .cornerRadius(6)
                    Text("— \(currentRandomPhrase.attribution)")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .italic()
                }
            }

            Divider()

            // Save button
            Button(action: { showingSaveConfirmation = true }) {
                HStack {
                    Image(systemName: "arrow.down.circle.fill")
                    Text("Save This Voice")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.secondarySystemBackground))
        )
        .alert("Save Voice", isPresented: $showingSaveConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                saveVoice()
            }
        } message: {
            Text("Save '\(resolvedVoiceName)' to your custom voices?")
        }
        .sheet(isPresented: $showingCustomTextInput) {
            customTextInputSheet
        }
    }

    private var variantIcon: some View {
        Image(systemName: iconName)
            .font(.title2)
            .foregroundColor(iconColor)
    }

    private var iconName: String {
        switch variant.label {
        case "single": return "waveform.circle.fill"
        case "beginning": return "1.circle.fill"
        case "middle": return "2.circle.fill"
        case "ending": return "3.circle.fill"
        default: return "waveform.circle"
        }
    }

    private var iconColor: Color {
        switch variant.label {
        case "single": return .blue
        case "beginning": return .green
        case "middle": return .orange
        case "ending": return .red
        default: return .gray
        }
    }

    private func testVoice(withText customTextOverride: String? = nil) {
        // Use custom text if provided, otherwise use current random phrase
        let textToSpeak: String
        let shouldChangePhrase: Bool
        if let override = customTextOverride, !override.isEmpty {
            textToSpeak = override
            shouldChangePhrase = false
        } else {
            // Use the currently displayed phrase
            textToSpeak = currentRandomPhrase.text
            shouldChangePhrase = true
        }

        isTesting = true

        Task {
            do {
                // Create temporary voice from this variant
                let tempVoice = Voice(
                    voice_name: "\(voiceName)_\(variant.label)_test",
                    ref_text: variant.transcript,
                    codes: variant.codes,
                    num_codes: variant.num_codes
                )

                // Generate and play TTS using the test voice
                try await ttsEngine.testVoice(voice: tempVoice, text: textToSpeak)

                await MainActor.run {
                    isTesting = false
                    // Pick a new random phrase AFTER playback is complete
                    if shouldChangePhrase {
                        currentRandomPhrase = sampleTestPhrases.randomElement()!
                    }
                }
            } catch {
                print("❌ [VoiceTest] Error: \(error)")
                await MainActor.run {
                    isTesting = false
                }
            }
        }
    }

    private var resolvedVoiceName: String {
        voiceManager.nextAvailableCustomVoiceName(for: voiceName)
    }

    private func saveVoice() {
        let customVoice = CustomVoice(
            from: variant,
            voiceName: resolvedVoiceName,
            createdAt: Date()
        )
        voiceManager.saveCustomVoice(customVoice)
        print("✅ Saved voice: \(customVoice.voice_name)")
    }

    private var customTextInputSheet: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Text("Enter custom text to test the voice")
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                TextEditor(text: $customText)
                    .frame(height: 150)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.secondary.opacity(0.2))
                    )
                    .padding(.horizontal)

                Button {
                    showingCustomTextInput = false
                    testVoice(withText: customText)
                    customText = "" // Clear for next time
                } label: {
                    HStack {
                        Image(systemName: "play.circle.fill")
                        Text("Test Voice")
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                }
                .buttonStyle(.borderedProminent)
                .disabled(customText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .padding(.horizontal)

                Spacer()
            }
            .padding(.top)
            .navigationTitle("Custom Test Text")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Cancel") {
                        showingCustomTextInput = false
                        customText = ""
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
