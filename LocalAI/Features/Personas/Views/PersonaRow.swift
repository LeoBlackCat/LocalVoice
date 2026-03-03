//
//  PersonaRow.swift
//  PersonaBuilder Integration
//
//  Row view for displaying a persona in the library list
//

import SwiftUI

@available(iOS 18.0, *)
struct PersonaRow: View {
    let persona: StoredPersona
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                // Icon
                Image(systemName: iconName)
                    .font(.title2)
                    .foregroundStyle(iconColor)
                    .frame(width: 40, height: 40)
                    .background(iconColor.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                VStack(alignment: .leading, spacing: 4) {
                    // Name
                    Text(persona.displayName)
                        .font(.headline)
                        .foregroundStyle(.primary)

                    // Stats
                    Text(statsText)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    // Bio (if available)
                    if let bio = persona.bio, !bio.isEmpty {
                        Text(bio)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .lineLimit(2)
                    }
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Computed Properties

    private var iconName: String {
        switch persona.sourceType {
        case .book:
            return "book.fill"
        case .socialMedia:
            switch persona.sourceFormat {
            case .instagram:
                return "camera.fill"
            case .facebook:
                return "person.2.fill"
            case .whatsapp:
                return "message.fill"
            default:
                return "message.fill"
            }
        }
    }

    private var iconColor: Color {
        switch persona.sourceType {
        case .book:
            return .brown
        case .socialMedia:
            switch persona.sourceFormat {
            case .instagram:
                return .purple
            case .facebook:
                return .blue
            case .whatsapp:
                return .green
            default:
                return .blue
            }
        }
    }

    private var statsText: String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        let messageCount = formatter.string(from: NSNumber(value: persona.messageCount)) ?? "\(persona.messageCount)"

        let formatText = persona.sourceFormat.rawValue.capitalized
        let typeText = persona.sourceType == .book ? "sections" : "messages"

        return "\(messageCount) \(typeText) · \(formatText)"
    }
}

// MARK: - Preview

@available(iOS 18.0, *)
#Preview {
    List {
        PersonaRow(
            persona: StoredPersona(
                id: 1,
                name: "john_doe",
                displayName: "John Doe",
                sourceType: .socialMedia,
                sourceFormat: .instagram,
                sourcePath: "/path/to/instagram",
                messageCount: 1234,
                chunkCount: 56,
                indexedDate: Date(),
                bio: "A friendly person who loves chatting about technology and travel.",
                speakingStyle: "Casual and enthusiastic",
                systemPrompt: nil,
                createdDate: Date()
            ),
            onTap: { print("Tapped John Doe") }
        )

        PersonaRow(
            persona: StoredPersona(
                id: 2,
                name: "meditations",
                displayName: "Meditations by Marcus Aurelius",
                sourceType: .book,
                sourceFormat: .book,
                sourcePath: "/path/to/book.md",
                messageCount: 89,
                chunkCount: 45,
                indexedDate: Date(),
                bio: "Stoic philosopher and Roman Emperor",
                speakingStyle: "Reflective and philosophical",
                systemPrompt: nil,
                createdDate: Date()
            ),
            onTap: { print("Tapped Meditations") }
        )
    }
}
