//
//  AnimatedMicrophoneView.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI


// MARK: - Animated Microphone

struct AnimatedMicrophoneView: View {
    @State private var opacity: Double = 1.0

    var body: some View {
        Image(systemName: "mic.fill")
            .font(.system(size: 80))
            .foregroundColor(.blue)
            .opacity(opacity)
            .onAppear {
                withAnimation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true)) {
                    opacity = 0.3
                }
            }
    }
}
