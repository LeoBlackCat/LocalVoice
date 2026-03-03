//
//  ChatContextIndicator.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI


// MARK: - Chat Context Indicator

@available(iOS 18.0, *)
struct ChatContextIndicator: View {
    let context: ChatContext

    var body: some View {
        HStack(spacing: 8) {
            // Icon
            Image(systemName: contextIcon)
                .foregroundColor(contextColor)
                .font(.caption)

            // Context name
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(contextLabel)
                        .font(.caption2)
                        .foregroundColor(.secondary)

                    if context.isScoped {
                        Text("(scoped)")
                            .font(.caption2)
                            .foregroundColor(.orange)
                    }
                }

                Text(context.displayName)
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundColor(.primary)
                    .lineLimit(1)
            }

            Spacer()
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(contextBackground)
    }

    private var contextIcon: String {
        switch context {
        case .assistant:
            return "sparkles"
        case .global:
            return "doc.text.magnifyingglass"
        case .document:
            return "doc.fill"
        case .folder:
            return "folder.fill"
        case .persona:
            return "person.fill"
        }
    }

    private var contextLabel: String {
        switch context {
        case .assistant:
            return "AI"
        case .global:
            return "Searching"
        case .document:
            return "Document"
        case .folder:
            return "Folder"
        case .persona:
            return "Persona"
        }
    }

    private var contextColor: Color {
        switch context {
        case .assistant:
            return .blue
        case .global:
            return .blue
        case .document:
            return .green
        case .folder:
            return .orange
        case .persona:
            return .purple
        }
    }

    private var contextBackground: Color {
        switch context {
        case .assistant:
            return Color.blue.opacity(0.05)
        case .global:
            return Color.blue.opacity(0.05)
        case .document:
            return Color.green.opacity(0.05)
        case .folder:
            return Color.orange.opacity(0.05)
        case .persona:
            return Color.purple.opacity(0.05)
        }
    }
}
