//
//  MetricsSectionCompact.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI


struct MetricsSectionCompact: View {
    let generationTime: TimeInterval
    let audioLength: TimeInterval
    let streamingAudio: TimeInterval
    let streamingWaiting: TimeInterval
    let streamingTotal: TimeInterval
    let isCustomEngine: Bool
    let latestRatio: Double
    let averageRatio: Double

    var body: some View {
        let warning = isCustomEngine && latestRatio > 0 && latestRatio < 0.7
        HStack(spacing: 20) {
            VStack(spacing: 4) {
                Image(systemName: "clock")
                    .font(.title3)
                    .foregroundColor(.orange)
                Text(String(format: "%.1fs", generationTime))
                    .font(.caption)
                    .fontWeight(.medium)
                Text("Generation")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            Divider()
                .frame(height: 40)

            VStack(spacing: 4) {
                Image(systemName: "waveform")
                    .font(.title3)
                    .foregroundColor(.green)
                if streamingAudio > 0 || streamingWaiting > 0 {
                    Text(String(format: "A:%0.1f W:%0.1f", streamingAudio, streamingWaiting))
                        .font(.caption)
                        .fontWeight(.medium)
                    Text("Streaming")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                } else {
                    Text(String(format: "%.1fs", audioLength))
                        .font(.caption)
                        .fontWeight(.medium)
                    Text("Audio")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }

            Divider()
                .frame(height: 40)

            VStack(spacing: 4) {
                Image(systemName: warning ? "exclamationmark.triangle.fill" : "speedometer")
                    .font(.title3)
                    .foregroundColor(warning ? .red : .blue)
                if isCustomEngine {
                    Text(latestRatio > 0 ? String(format: "L %.2f", latestRatio) : "--")
                        .font(.caption)
                        .fontWeight(.medium)
                    Text(averageRatio > 0 ? String(format: "Avg %.2f", averageRatio) : "Avg --")
                        .font(.caption2)
                        .foregroundColor(warning ? .red : .secondary)
                } else {
                    Text("Apple TTS")
                        .font(.caption)
                        .fontWeight(.medium)
                    Text("Realtime N/A")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }
}
