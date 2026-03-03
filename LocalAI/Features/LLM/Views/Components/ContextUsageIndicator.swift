//
//  ContextUsageIndicator.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI


// MARK: - Context Usage Indicator

@available(iOS 18.0, *)
struct ContextUsageIndicator: View {
    let estimatedTokens: Int
    let maxTokens: Int
    let usagePercent: Double
    let isCompacting: Bool

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 8) {
                Text("Context Usage")
                    .font(.caption2)
                    .fontWeight(.medium)
                    .foregroundColor(.secondary)

                Spacer()

                if isCompacting {
                    HStack(spacing: 4) {
                        ProgressView()
                            .scaleEffect(0.7)
                        Text("Compacting...")
                            .font(.caption2)
                            .foregroundColor(.orange)
                    }
                } else {
                    Text("\(estimatedTokens.formatted()) / \(maxTokens.formatted())")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .monospacedDigit()
                }
            }

            // Visual bar (like Claude Code)
            HStack(spacing: 1) {
                ForEach(0..<20, id: \.self) { index in
                    Rectangle()
                        .fill(blockColor(for: index))
                        .frame(height: 4)
                }
            }
            .cornerRadius(2)

            // Percentage
            HStack {
                Text("\(Int(usagePercent * 100))%")
                    .font(.caption2)
                    .foregroundColor(percentColor)
                    .fontWeight(.semibold)
                    .monospacedDigit()

                Spacer()

                if usagePercent >= 0.8 {
                    Text("⚠️ Auto-compacting soon")
                        .font(.caption2)
                        .foregroundColor(.orange)
                }
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(Color(.systemGray6).opacity(0.5))
    }

    private func blockColor(for index: Int) -> Color {
        let blockThreshold = Double(index) / 20.0

        if blockThreshold < usagePercent {
            // Filled block
            if usagePercent >= 0.9 {
                return .red
            } else if usagePercent >= 0.8 {
                return .orange
            } else if usagePercent >= 0.6 {
                return .blue
            } else {
                return .green
            }
        } else {
            // Empty block
            return Color(.systemGray4).opacity(0.3)
        }
    }

    private var percentColor: Color {
        if usagePercent >= 0.9 {
            return .red
        } else if usagePercent >= 0.8 {
            return .orange
        } else if usagePercent >= 0.6 {
            return .blue
        } else {
            return .green
        }
    }
}
