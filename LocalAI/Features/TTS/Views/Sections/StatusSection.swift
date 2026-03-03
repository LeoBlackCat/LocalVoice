//
//  StatusSection.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI
import NeoBrutalism

// MARK: - Status Section

struct StatusSection: View {
    let status: TTSStatus
    @EnvironmentObject var styleManager: StyleManager

    var body: some View {
        if styleManager.isNeo {
            NBFlatCard(type: .default) {
                statusContent
                    .padding(8)
            }
        } else {
            statusContent
                .padding(.horizontal)
        }
    }

    private var statusContent: some View {
        HStack {
            Circle()
                .fill(statusColor)
                .frame(width: 10, height: 10)

            Text(statusText)
                .font(.caption)
                .foregroundColor(styleManager.isNeo ? .black : .secondary)

            Spacer()
        }
    }

    private var statusColor: Color {
        switch status {
        case .idle:
            return .gray
        case .initializing:
            return .orange
        case .ready:
            return .green
        case .generating, .streaming:
            return .blue
        case .error:
            return .red
        }
    }

    private var statusText: String {
        switch status {
        case .idle:
            return "Idle"
        case .initializing:
            return "Initializing..."
        case .ready:
            return "Ready"
        case .generating:
            return "Generating..."
        case .streaming:
            return "Streaming..."
        case .error(let message):
            return "Error: \(message)"
        }
    }
}
