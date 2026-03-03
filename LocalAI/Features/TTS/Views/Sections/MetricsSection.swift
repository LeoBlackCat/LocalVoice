//
//  MetricsSection.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI


// MARK: - Metrics Section

struct MetricsSection: View {
    let generationTime: TimeInterval
    let audioLength: TimeInterval
    let codeCount: Int

    var body: some View {
        if codeCount > 0 {
            VStack(alignment: .leading, spacing: 12) {
                Text("Metrics")
                    .font(.headline)

                HStack(spacing: 20) {
                    MetricView(
                        icon: "timer",
                        label: "Generation",
                        value: String(format: "%.1fs", generationTime)
                    )

                    Divider()

                    MetricView(
                        icon: "waveform",
                        label: "Audio",
                        value: String(format: "%.1fs", audioLength)
                    )

                    Divider()

                    MetricView(
                        icon: "number",
                        label: "Codes",
                        value: "\(codeCount)"
                    )
                }
            }
            .padding()
            .background(Color(.systemGray6))
            .cornerRadius(10)
        }
    }
}
