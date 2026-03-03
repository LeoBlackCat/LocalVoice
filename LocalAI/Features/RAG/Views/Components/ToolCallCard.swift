//
//  ToolCallCard.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI


@available(iOS 18.0, *)
struct ToolCallCard: View {
    let call: ToolCallLog
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Image(systemName: "magnifyingglass.circle.fill")
                            .foregroundColor(.purple)
                            .font(.caption)

                        Text(call.formattedTime)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .monospacedDigit()
                    }

                    Text(call.query)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .lineLimit(isExpanded ? nil : 2)
                }

                Spacer()

                Button {
                    withAnimation {
                        isExpanded.toggle()
                    }
                } label: {
                    Image(systemName: isExpanded ? "chevron.up.circle.fill" : "chevron.down.circle.fill")
                        .foregroundColor(.blue)
                        .font(.title3)
                }
            }

            // Stats row
            HStack(spacing: 16) {
                Label("\(call.topK)", systemImage: "slider.horizontal.3")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Label("\(call.results.count) chunks", systemImage: "doc.text")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Label("\(call.documentCount) docs", systemImage: "folder")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            // Expanded: show documents
            if isExpanded {
                Divider()

                VStack(alignment: .leading, spacing: 8) {
                    Text("Documents Retrieved:")
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundColor(.secondary)

                    ForEach(call.uniqueDocuments, id: \.id) { doc in
                        HStack(spacing: 8) {
                            Image(systemName: "doc.fill")
                                .font(.caption2)
                                .foregroundColor(.blue)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(doc.title ?? doc.filename)
                                    .font(.caption)
                                    .lineLimit(1)

                                if doc.title != nil {
                                    Text(doc.filename)
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                }
                            }

                            Spacer()

                            // Count chunks from this doc
                            let chunkCount = call.results.filter { $0.document.id == doc.id }.count
                            Text("\(chunkCount)")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color(.systemGray5))
                                .cornerRadius(4)
                        }
                        .padding(.vertical, 4)
                    }
                }
                .padding(.top, 4)
            }
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }
}
