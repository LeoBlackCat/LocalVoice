//
//  ParticipantSelectionView.swift
//  PersonaBuilder Integration
//
//  Selection sheet for choosing which chat participant to build a persona for
//

import SwiftUI
import NeoBrutalism

@available(iOS 18.0, *)
struct ParticipantSelectionView: View {
    let participants: [Colocutor]
    let onSelect: (Colocutor) -> Void
    let onCancel: () -> Void
    @EnvironmentObject var styleManager: StyleManager

    // Name prompt for deleted users
    @State private var showingNamePrompt = false
    @State private var pendingParticipant: Colocutor?
    @State private var customName: String = ""

    var body: some View {
        NavigationStack {
            Group {
                if styleManager.isNeo {
                    neoBrutalismContent
                        .sheet(isPresented: $showingNamePrompt) {
                            namePromptSheetContent
                        }
                } else {
                    classicContent
                        .alert("Name This Person", isPresented: $showingNamePrompt) {
                            namePromptAlert
                        } message: {
                            Text("This conversation's participant was deleted. Enter a name for this persona.")
                        }
                }
            }
            .navigationTitle("Select Person")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { onCancel() }
                }
            }
        }
    }

    // MARK: - Name Prompt (for deleted users)

    private func handleParticipantSelection(_ participant: Colocutor) {
        if participant.name.hasPrefix("[Deleted]") {
            // Show name prompt for deleted users
            pendingParticipant = participant
            customName = ""
            showingNamePrompt = true
        } else {
            // Direct selection for named users
            onSelect(participant)
        }
    }

    private func confirmNameAndSelect() {
        guard let participant = pendingParticipant else { return }

        let finalName = customName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !finalName.isEmpty else { return }

        // Create a new Colocutor with the custom name, preserving the deleted flag
        let renamedParticipant = Colocutor(
            name: finalName,
            messageCount: participant.messageCount,
            firstTimestamp: participant.firstTimestamp,
            lastTimestamp: participant.lastTimestamp,
            platform: participant.platform,
            conversationPath: participant.conversationPath,
            isDeletedUser: participant.isDeletedUser  // Preserve for message matching
        )

        showingNamePrompt = false
        onSelect(renamedParticipant)
    }

    @ViewBuilder
    private var namePromptAlert: some View {
        TextField("Person's name", text: $customName)
        Button("Cancel", role: .cancel) {
            showingNamePrompt = false
            pendingParticipant = nil
        }
        Button("Continue") {
            confirmNameAndSelect()
        }
        .disabled(customName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    private var namePromptSheetContent: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("This conversation's participant was deleted. Enter a name for this persona.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)

                TextField("Person's name", text: $customName)
                    .padding(12)
                    .background(styleManager.inputBackground)
                    .border(Color.black, width: 2)
                    .textInputAutocapitalization(.words)

                Spacer()
            }
            .padding()
            .background(styleManager.currentNeoColor.theme.background)
            .navigationTitle("Name This Person")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        showingNamePrompt = false
                        pendingParticipant = nil
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Continue") {
                        confirmNameAndSelect()
                    }
                    .fontWeight(.bold)
                    .disabled(customName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .presentationDetents([.height(220)])
    }

    // MARK: - Classic Style

    private var classicContent: some View {
        List(participants) { participant in
            Button { handleParticipantSelection(participant) } label: {
                participantRow(participant)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - NeoBrutalism Style

    private var neoBrutalismContent: some View {
        ScrollView {
            VStack(spacing: 12) {
                ForEach(participants) { participant in
                    Button { handleParticipantSelection(participant) } label: {
                        participantRow(participant)
                            .padding()
                            .background(styleManager.neoBackground)
                            .border(Color.black, width: 2)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
        }
        .background(styleManager.currentNeoColor.theme.background)
    }

    // MARK: - Participant Row

    private func participantRow(_ participant: Colocutor) -> some View {
        HStack(spacing: 12) {
            // Icon based on platform
            Image(systemName: iconName(for: participant.platform))
                .font(.title2)
                .foregroundStyle(iconColor(for: participant.platform))
                .frame(width: 40, height: 40)
                .background(iconColor(for: participant.platform).opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 4) {
                // Name
                Text(participant.name)
                    .font(styleManager.isNeo ? .headline.weight(.black) : .headline)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                // Date range
                if let dateRange = participant.dateRange {
                    Text(dateRange)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            // Message count badge
            Text("\(participant.messageCount)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(iconColor(for: participant.platform))
                .clipShape(Capsule())
        }
        .contentShape(Rectangle())
    }

    // MARK: - Helpers

    private func iconName(for platform: SourceFormat) -> String {
        switch platform {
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

    private func iconColor(for platform: SourceFormat) -> Color {
        switch platform {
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

// MARK: - Preview

@available(iOS 18.0, *)
#Preview {
    ParticipantSelectionView(
        participants: [
            Colocutor(
                name: "Alice Johnson",
                messageCount: 1234,
                firstTimestamp: Date().addingTimeInterval(-86400 * 365),
                lastTimestamp: Date(),
                platform: .whatsapp,
                conversationPath: "/path",
                isDeletedUser: false
            ),
            Colocutor(
                name: "Bob Smith",
                messageCount: 567,
                firstTimestamp: Date().addingTimeInterval(-86400 * 180),
                lastTimestamp: Date().addingTimeInterval(-86400 * 30),
                platform: .whatsapp,
                conversationPath: "/path",
                isDeletedUser: false
            ),
            Colocutor(
                name: "[Deleted] 2019-2021: \"Hey, how are you do...\"",
                messageCount: 89,
                firstTimestamp: Date().addingTimeInterval(-86400 * 730),
                lastTimestamp: Date().addingTimeInterval(-86400 * 365),
                platform: .instagram,
                conversationPath: "/path",
                isDeletedUser: true
            )
        ],
        onSelect: { print("Selected: \($0.name)") },
        onCancel: { print("Cancelled") }
    )
    .environmentObject(StyleManager.shared)
}
