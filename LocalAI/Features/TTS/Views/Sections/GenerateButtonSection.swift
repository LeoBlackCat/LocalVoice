//
//  GenerateButtonSection.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI


// MARK: - Generate Button Section

struct GenerateButtonSection: View {
    let isGenerating: Bool
    let isPlaying: Bool
    let isStreaming: Bool
    let useStreaming: Bool
    let generateAction: () -> Void
    let stopAction: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            // Main generate & play button
            Button(action: generateAction) {
                HStack {
                    if isGenerating {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            .padding(.trailing, 8)
                    }

                    Image(systemName: isGenerating ? "waveform" : "play.fill")
                        .foregroundColor(.white)

                    Text(buttonText)
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(buttonColor)
                .foregroundColor(.white)
                .cornerRadius(10)
            }
            .disabled(isGenerating || isPlaying || isStreaming)

            // Stop button (when playing or streaming)
            if isPlaying || isStreaming {
                Button(action: stopAction) {
                    HStack {
                        Image(systemName: "stop.fill")
                        Text("Stop Playback")
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.red)
                    .foregroundColor(.white)
                    .cornerRadius(10)
                }
            }
        }
    }

    private var buttonText: String {
        if isStreaming {
            return "Streaming..."
        } else if isGenerating {
            return "Generating..."
        } else if isPlaying {
            return "Playing..."
        } else {
            return useStreaming ? "Stream & Play" : "Generate & Play"
        }
    }

    private var buttonColor: Color {
        if isGenerating || isPlaying || isStreaming {
            return Color.gray
        } else {
            return useStreaming ? Color.blue : Color.green
        }
    }
}
