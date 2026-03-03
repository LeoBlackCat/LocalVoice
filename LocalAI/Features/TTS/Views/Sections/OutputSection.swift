//
//  OutputSection.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI


// MARK: - Output Section

struct OutputSection: View {
    let codes: [Int32]

    var body: some View {
        if !codes.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Output Codes")
                        .font(.headline)

                    Spacer()

                    Text("\(codes.count) codes")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    Text(codes.prefix(50).map { String($0) }.joined(separator: ", ") + (codes.count > 50 ? "..." : ""))
                        .font(.system(.caption2, design: .monospaced))
                        .textSelection(.enabled)
                }
                .frame(height: 40)
            }
            .padding()
            .background(Color(.systemGray6))
            .cornerRadius(10)
        }
    }
}
