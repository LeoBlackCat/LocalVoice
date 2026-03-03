//
//  VoiceInputAreaView.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI
import NeoBrutalism


/// Voice input area with voice/send button switching
@available(iOS 26.0, *)
struct VoiceInputAreaView: View {
    @Binding var inputText: String
    let isProcessing: Bool
    let isAvailable: Bool
    @ObservedObject var voiceConvManager: VoiceConversationManager
    let sendAction: () -> Void
    let voiceAction: () -> Void
    @EnvironmentObject var styleManager: StyleManager

    var isInputFocused: FocusState<Bool>.Binding

    var body: some View {
        VStack(spacing: 0) {
            // TODO: we don't need any divider
//            if styleManager.isNeo {
//                Rectangle()
//                    .fill(Color.black)
//                    .frame(height: 2)
//            } else {
//                Divider()
//            }

            HStack(alignment: .bottom, spacing: 12) {
                // Text input
                TextField("Type a message...", text: $inputText, axis: .vertical)
                    .textFieldStyle(.plain)
                    .padding(10)
                    .background(inputBackground)
                    .cornerRadius(styleManager.isNeo ? 0 : 20)
                    .overlay(
                        styleManager.isNeo ?
                        Rectangle().stroke(Color.primary, lineWidth: 2) : nil
                    )
                    .lineLimit(1...5)
                    .focused(isInputFocused)
                    .disabled(!isAvailable || isProcessing || voiceConvManager.isActive)
                    .onSubmit {
                        if !inputText.isEmpty && !isProcessing && !voiceConvManager.isActive {
                            sendAction()
                        }
                    }
                    .onChange(of: inputText) { _, newValue in
                        // If user starts typing during voice mode, stop voice mode
                        if voiceConvManager.isActive && !newValue.isEmpty {
                            voiceAction()  // Stop voice mode
                        }
                    }

                // Send or Voice button with text
                Button(action: buttonAction) {
                    HStack(spacing: 6) {
                        // Show loading indicator during thinking, otherwise show icon
                        if voiceConvManager.isActive && voiceConvManager.state == .thinking {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: styleManager.isNeo ? .black : buttonColor))
                                .scaleEffect(0.8)
                        } else {
                            Image(systemName: buttonIcon)
                                .font(.system(size: 20))
                                .foregroundColor(neoButtonTextColor)
                        }
                        Text(buttonText)
                            .font(styleManager.isNeo ? .body.bold() : .body)
                            .fontWeight(styleManager.isNeo ? .black : .medium)
                            .foregroundColor(neoButtonTextColor)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(neoButtonBackground)
                    .cornerRadius(styleManager.isNeo ? 0 : 20)
                    .overlay(
                        styleManager.isNeo ?
                        Rectangle().stroke(Color.primary, lineWidth: 2) : nil
                    )
                }
                .disabled(!buttonEnabled)
            }
            .padding(.horizontal, styleManager.isNeo ? nil : classicHorizontalPadding)
            .padding(.vertical, 8)
        }
        .background(containerBackground)
    }

    private var classicHorizontalPadding: CGFloat {
#if os(macOS)
        return 4
#else
        return 2
#endif
    }

    private var inputBackground: Color {
        if styleManager.isNeo {
            return styleManager.inputBackground
        }
        return Color(.systemGray6)
    }

    private var containerBackground: Color {
        if styleManager.isNeo {
            return styleManager.neoBackground
        }
        return Color(.systemBackground)
    }

    private var neoButtonBackground: Color {
        if styleManager.isNeo {
            if !buttonEnabled { return .gray }
            if voiceConvManager.isActive { return .red } // Active voice always red/alert
            return styleManager.currentNeoColor.theme.main // Accent color for send button
        }
        return buttonBackgroundColor.opacity(0.1)
    }

    private var neoButtonTextColor: Color {
        if styleManager.isNeo {
            // When voice active (red bg) use white, otherwise use accent foreground
            if voiceConvManager.isActive { return .white }
            return styleManager.neoAccentForeground
        }
        return buttonTextColor
    }

    private var buttonText: String {
        if voiceConvManager.isActive {
            // Voice mode is active - show current state
            switch voiceConvManager.state {
            case .idle: return "Voice"
            case .listening: return "End"
            case .thinking: return "Stop"
            case .speaking: return "End"
            }
        } else if !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            // Text mode - show send
            return "Send"
        } else {
            // Empty input - show voice
            return "Voice"
        }
    }

    private var buttonIcon: String {
        if !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !voiceConvManager.isActive {
            // Text mode - show send button
            return "arrow.up.circle.fill"
        } else {
            // Voice mode - always use mic icon
            return "mic.fill"
        }
    }

    private var buttonIconColor: Color {
        if !buttonEnabled {
            return .gray
        }

        if voiceConvManager.isActive {
            return .red  // Red mic when active (listening, speaking)
        } else if !inputText.isEmpty {
            return .blue  // Blue send icon
        } else {
            return .blue  // Blue mic when idle
        }
    }

    private var buttonTextColor: Color {
        if !buttonEnabled {
            return .gray
        }

        if voiceConvManager.isActive {
            return .red
        } else {
            return .blue
        }
    }

    private var buttonBackgroundColor: Color {
        if !buttonEnabled {
            return .gray
        }

        if voiceConvManager.isActive {
            return .red
        } else {
            return .blue
        }
    }

    private var buttonColor: Color {
        // For ProgressView tint color
        return .red
    }

    private var buttonEnabled: Bool {
        if voiceConvManager.isActive {
            return true  // Can always stop voice conversation
        } else if !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return isAvailable && !isProcessing  // Can send text
        } else {
            return isAvailable && !isProcessing  // Can start voice
        }
    }

    private func buttonAction() {
        if voiceConvManager.isActive {
            // Stop voice conversation
            voiceAction()
        } else if !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            // Send text message
            sendAction()
        } else {
            // Start voice conversation
            voiceAction()
        }
    }
}

