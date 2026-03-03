//
//  ContextUsageRingView.swift
//  LocalVoice
//
//  Created by Leo on 1/10/26.
//

import SwiftUI


@available(iOS 26.0, *)
struct ContextUsageRingView: View {
    let usagePercent: Double
    let isCompacting: Bool

    private var progress: Double {
        min(max(usagePercent, 0.0), 1.0)
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.gray.opacity(0.2), lineWidth: 4)

            Circle()
                .trim(from: 0, to: progress)
                .stroke(
                    isCompacting ? Color.orange : Color.blue,
                    style: StrokeStyle(lineWidth: 4, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.3), value: progress)

            if isCompacting {
                ProgressView()
                    .scaleEffect(0.6)
            } else {
                Text("\(Int(usagePercent * 100))")
                    .font(.caption2)
                    .fontWeight(.semibold)
                    .foregroundColor(.primary)
            }
        }
        .frame(width: 36, height: 36)
    }
}
