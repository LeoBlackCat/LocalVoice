//
//  StatusBadge.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI


// MARK: - Status Badge

struct StatusBadge: View {
    let isInitialized: Bool
    let isListening: Bool
    let error: String?

    var body: some View {
        HStack {
            Circle()
                .fill(statusColor)
                .frame(width: 10, height: 10)

            Text(statusText)
                .secondaryCaption()

            Spacer()
        }
        .padding(.horizontal)
    }

    private var statusColor: Color {
        if let _ = error {
            return .red
        } else if isListening {
            return .green
        } else if isInitialized {
            return .blue
        } else {
            return .gray
        }
    }

    private var statusText: String {
        if let error = error {
            return "❌ \(error)"
        } else if isListening {
            return "🎙️ Listening..."
        } else if isInitialized {
            return "✅ Ready"
        } else {
            return "⚠️ Not initialized"
        }
    }
}
