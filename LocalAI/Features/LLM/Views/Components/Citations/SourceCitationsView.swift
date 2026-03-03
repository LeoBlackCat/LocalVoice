//
//  SourceCitationsView.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI


// MARK: - Source Citations View

@available(iOS 26.0, *)
struct SourceCitationsView: View {
    let sources: [SourceCitation]
    let onTapSource: (String, Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.caption2)
                    .foregroundColor(.blue)
                Text("Sources")
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundColor(.blue)
            }

            ForEach(sources) { source in
                Button(action: {
                    if let page = source.pageStart {
                        onTapSource(source.filePath, Int(page))
                    }
                }) {
                    HStack(spacing: 8) {
                        Image(systemName: "doc.fill")
                            .font(.caption2)
                            .foregroundColor(.blue)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(source.documentName)
                                .font(.caption)
                                .fontWeight(.medium)
                                .foregroundColor(.primary)
                                .lineLimit(1)

                            Text(source.pageDisplay)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }

                        Spacer()

                        Image(systemName: "arrow.up.right.circle.fill")
                            .font(.caption)
                            .foregroundColor(.blue.opacity(0.6))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(Color.blue.opacity(0.08))
                    .cornerRadius(10)
                }
                .disabled(source.pageStart == nil)
            }
        }
        .padding(.horizontal, 4)
    }
}
