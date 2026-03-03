//
//  MessageActionButtons.swift
//  LocalVoice
//
//  Created by Leo on 1/10/26.
//

import SwiftUI

@available(iOS 26.0, *)
struct MessageActionButtons: View {
    let content: String
    let theme: TTSSettings.VisualTheme
    @State private var showCopiedFeedback = false
    @State private var isPlaying = false

    var body: some View {
        HStack(spacing: 20) {
            // Copy button with feedback
            Button(action: {
                print("📋 [Copy] Button tapped, content length: \(content.count)")
                UIPasteboard.general.string = content
                withAnimation {
                    showCopiedFeedback = true
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    withAnimation {
                        showCopiedFeedback = false
                    }
                }
            }) {
                Image(systemName: showCopiedFeedback ? "checkmark" : "doc.on.doc")
                    .font(.subheadline)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // Share button with proper presentation
            Button(action: {
                print("📤 [Share] Button tapped")
                shareContent(content)
            }) {
                Image(systemName: "square.and.arrow.up")
                    .font(.subheadline)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // Play button
            Button(action: {
                print("🔊 [Play] Button tapped, isPlaying: \(isPlaying)")
                playContent()
            }) {
                Image(systemName: isPlaying ? "stop.fill" : "play.fill")
                    .font(.subheadline)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .foregroundColor(buttonColor)
        .opacity(0.7)
    }

    private func playContent() {
        if isPlaying {
            SharedTTSEngine.shared.stopPlayback()
            isPlaying = false
        } else {
            guard let voice = VoiceManager.shared.selectedVoice else {
                print("⚠️ No voice selected for TTS playback")
                return
            }

            isPlaying = true
            Task {
                // Ensure TTS is initialized (shows popup on first use)
                let tts = SharedTTSEngine.shared
                let ttsReady = await tts.ensureInitialized()
                guard ttsReady || tts.usingAppleFallback else {
                    await MainActor.run { isPlaying = false }
                    return
                }

                do {
                    _ = try await tts.testVoice(voice: voice, text: content) {
                        // Completion callback
                        Task { @MainActor in
                            isPlaying = false
                        }
                    }
                } catch {
                    print("❌ TTS playback error: \(error)")
                    await MainActor.run {
                        isPlaying = false
                    }
                }
            }
        }
    }

    private func shareContent(_ text: String) {
        print("📤 [Share] Starting share with text length: \(text.count)")

        let av = UIActivityViewController(activityItems: [text], applicationActivities: nil)

        // Find the topmost view controller
        guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene else {
            print("❌ [Share] Failed: No window scene found")
            return
        }

        guard let window = windowScene.windows.first else {
            print("❌ [Share] Failed: No window found in scene")
            return
        }

        guard var topController = window.rootViewController else {
            print("❌ [Share] Failed: No root view controller")
            return
        }

        print("📤 [Share] Found root controller: \(type(of: topController))")

        while let presented = topController.presentedViewController {
            topController = presented
            print("📤 [Share] Traversing to presented: \(type(of: topController))")
        }

        // For iPad, set popover source
        if let popover = av.popoverPresentationController {
            popover.sourceView = window
            popover.sourceRect = CGRect(x: window.bounds.midX, y: window.bounds.midY, width: 0, height: 0)
            popover.permittedArrowDirections = []
            print("📤 [Share] Configured popover for iPad")
        }

        print("📤 [Share] Presenting from: \(type(of: topController))")
        topController.present(av, animated: true) {
            print("✅ [Share] Share sheet presented successfully")
        }
    }

    var buttonColor: Color {
        switch theme {
        case .terminal: return .green
        case .minimal, .editorial: return .secondary
        }
    }
}
