//
//  MetaParser.swift
//  PersonaBuilder Integration
//
//  Parser for Instagram and Facebook exports (Meta format)
//  Adapted from: /Users/leo/dev/personal/extractor/persona_builder/Sources/PersonaBuilder/MetaParser.swift
//

import Foundation

@available(iOS 18.0, *)
class MetaParser {

    let platform: SourceFormat
    let baseURL: URL

    init(platform: SourceFormat, baseURL: URL) {
        self.platform = platform
        self.baseURL = baseURL
    }

    // Placeholder names for deleted/blocked accounts
    private static let deletedUserNames = ["Instagram User", "Facebook User"]

    // MARK: - List Colocutors

    /// List all colocutors (conversation participants) sorted by message count
    func listColocutors() throws -> [Colocutor] {
        let messagesURL = baseURL.appendingPathComponent("messages")
        let folders = ["inbox", "archived_threads", "filtered_threads", "message_requests", "e2ee_cutover"]

        var colocutors: [String: ColocutorBuilder] = [:]
        var deletedUsers: [Colocutor] = []
        let ownerName = try detectOwnerName(messagesURL: messagesURL, folders: folders)

        for folder in folders {
            let folderURL = messagesURL.appendingPathComponent(folder)
            guard FileManager.default.fileExists(atPath: folderURL.path) else { continue }

            let conversations = try FileManager.default.contentsOfDirectory(
                at: folderURL,
                includingPropertiesForKeys: nil
            ).filter { $0.hasDirectoryPath }

            for convDir in conversations {
                let messageFiles = try FileManager.default.contentsOfDirectory(at: convDir, includingPropertiesForKeys: nil)
                    .filter { $0.lastPathComponent.hasPrefix("message_") && $0.pathExtension == "json" }

                guard let firstFile = messageFiles.first else { continue }

                let data = try Data(contentsOf: firstFile)
                let messageFile = try JSONDecoder().decode(MetaMessageFile.self, from: data)

                let participants = messageFile.participants
                    .compactMap { fixText($0.name) }
                    .filter { !$0.isEmpty && $0 != ownerName }

                guard !participants.isEmpty else { continue }

                // Check if this is a deleted user conversation
                let hasDeletedUser = participants.contains { Self.deletedUserNames.contains($0) }

                if hasDeletedUser {
                    if let deletedUser = try processDeletedUserConversation(
                        convDir: convDir,
                        messageFiles: messageFiles,
                        ownerName: ownerName
                    ) {
                        deletedUsers.append(deletedUser)
                    }
                    continue
                }

                // Normal user - count messages from each participant
                for file in messageFiles {
                    let fileData = try Data(contentsOf: file)
                    let fileMsgs = try JSONDecoder().decode(MetaMessageFile.self, from: fileData)

                    for msg in fileMsgs.messages {
                        guard let sender = fixText(msg.sender_name),
                              sender != ownerName,
                              participants.contains(sender) else { continue }

                        let builder = colocutors[sender] ?? ColocutorBuilder(
                            name: sender,
                            platform: platform
                        )

                        builder.addConversationPath(convDir.path)
                        builder.messageCount += 1

                        if let ts = msg.timestamp_ms {
                            let date = Date(timeIntervalSince1970: Double(ts) / 1000.0)
                            if builder.firstTimestamp == nil || date < builder.firstTimestamp! {
                                builder.firstTimestamp = date
                            }
                            if builder.lastTimestamp == nil || date > builder.lastTimestamp! {
                                builder.lastTimestamp = date
                            }
                        }

                        colocutors[sender] = builder
                    }
                }
            }
        }

        var allColocutors = colocutors.values.map { $0.build() }
        allColocutors.append(contentsOf: deletedUsers)
        return allColocutors.sorted { $0.messageCount > $1.messageCount }
    }

    // MARK: - Process Deleted User Conversation

    private func processDeletedUserConversation(
        convDir: URL,
        messageFiles: [URL],
        ownerName: String
    ) throws -> Colocutor? {
        var messageCount = 0
        var firstTimestamp: Date?
        var lastTimestamp: Date?
        var firstMessagePreview: String?

        var allMessages: [(content: String, timestamp: Date)] = []

        for file in messageFiles {
            let data = try Data(contentsOf: file)
            let messageFile = try JSONDecoder().decode(MetaMessageFile.self, from: data)

            for msg in messageFile.messages {
                guard let sender = fixText(msg.sender_name),
                      Self.deletedUserNames.contains(sender),
                      let timestampMs = msg.timestamp_ms else { continue }

                let timestamp = Date(timeIntervalSince1970: Double(timestampMs) / 1000.0)
                let content = fixText(msg.content) ?? ""

                messageCount += 1
                allMessages.append((content: content, timestamp: timestamp))

                if firstTimestamp == nil || timestamp < firstTimestamp! {
                    firstTimestamp = timestamp
                }
                if lastTimestamp == nil || timestamp > lastTimestamp! {
                    lastTimestamp = timestamp
                }
            }
        }

        guard messageCount > 0 else { return nil }

        allMessages.sort { $0.timestamp < $1.timestamp }

        for msg in allMessages {
            let content = msg.content.trimmingCharacters(in: .whitespacesAndNewlines)
            if !content.isEmpty && !content.hasPrefix("Reacted ") && !content.hasPrefix("Liked ") {
                let preview = content.prefix(30)
                firstMessagePreview = String(preview) + (content.count > 30 ? "..." : "")
                break
            }
        }

        let yearFormatter = DateFormatter()
        yearFormatter.dateFormat = "yyyy"

        var displayName = "[Deleted]"
        if let first = firstTimestamp, let last = lastTimestamp {
            let startYear = yearFormatter.string(from: first)
            let endYear = yearFormatter.string(from: last)
            if startYear == endYear {
                displayName += " \(startYear)"
            } else {
                displayName += " \(startYear)-\(endYear)"
            }
        }
        if let preview = firstMessagePreview {
            displayName += ": \"\(preview)\""
        }

        return Colocutor(
            name: displayName,
            messageCount: messageCount,
            firstTimestamp: firstTimestamp,
            lastTimestamp: lastTimestamp,
            platform: platform,
            conversationPath: convDir.path,
            isDeletedUser: true  // This is a deleted user
        )
    }

    // MARK: - Extract Messages for Selected Colocutor

    /// Extract all messages from a specific colocutor (from all their conversations)
    func extractMessages(for colocutor: Colocutor, ownerName: String) throws -> [RawMessage] {
        let convPaths = colocutor.conversationPath.components(separatedBy: "|||")
        let isDeletedUser = colocutor.isDeletedUser

        var messages: [RawMessage] = []

        for convPath in convPaths {
            let convDir = URL(fileURLWithPath: convPath)

            guard FileManager.default.fileExists(atPath: convDir.path) else { continue }

            let messageFiles = try FileManager.default.contentsOfDirectory(at: convDir, includingPropertiesForKeys: nil)
                .filter { $0.lastPathComponent.hasPrefix("message_") && $0.pathExtension == "json" }

            for file in messageFiles {
                let data = try Data(contentsOf: file)
                let messageFile = try JSONDecoder().decode(MetaMessageFile.self, from: data)

                for msg in messageFile.messages {
                    guard let sender = fixText(msg.sender_name),
                          let content = fixText(msg.content),
                          !content.isEmpty,
                          let timestampMs = msg.timestamp_ms else { continue }

                    let senderMatches: Bool
                    if isDeletedUser {
                        senderMatches = Self.deletedUserNames.contains(sender)
                    } else {
                        senderMatches = sender == colocutor.name
                    }

                    guard senderMatches else { continue }

                    if content.hasPrefix("Reacted ") || content.hasPrefix("You sent ") || content.hasPrefix("Liked ") {
                        continue
                    }

                    let timestamp = Date(timeIntervalSince1970: Double(timestampMs) / 1000.0)

                    messages.append(RawMessage(
                        sender: sender,
                        content: content,
                        timestamp: timestamp,
                        timestampMs: timestampMs
                    ))
                }
            }
        }

        return messages.sorted { $0.timestampMs < $1.timestampMs }
    }

    // MARK: - Extract All Messages (Legacy)

    /// Extract all messages from the export (returns messages from the persona, not the owner)
    /// Legacy method - prefer listColocutors() + extractMessages(for:ownerName:) for user selection
    func extractAllPersonaMessages() throws -> ([RawMessage], String) {
        let messagesURL = baseURL.appendingPathComponent("messages")
        let folders = ["inbox", "archived_threads", "filtered_threads", "message_requests", "e2ee_cutover"]

        // Detect owner name
        let ownerName = try detectOwnerName(messagesURL: messagesURL, folders: folders)
        print("📝 [MetaParser] Detected owner: \(ownerName)")

        var allMessages: [RawMessage] = []

        // Scan all conversation folders
        for folder in folders {
            let folderURL = messagesURL.appendingPathComponent(folder)
            guard FileManager.default.fileExists(atPath: folderURL.path) else { continue }

            let conversations = try FileManager.default.contentsOfDirectory(
                at: folderURL,
                includingPropertiesForKeys: nil
            ).filter { $0.hasDirectoryPath }

            print("   Scanning \(folder): \(conversations.count) conversations")

            for convDir in conversations {
                let messageFiles = try FileManager.default.contentsOfDirectory(at: convDir, includingPropertiesForKeys: nil)
                    .filter { $0.lastPathComponent.hasPrefix("message_") && $0.pathExtension == "json" }

                // Parse all message files in this conversation
                for file in messageFiles {
                    let data = try Data(contentsOf: file)
                    let messageFile = try JSONDecoder().decode(MetaMessageFile.self, from: data)

                    // Get participants (excluding owner)
                    let participants = messageFile.participants
                        .compactMap { fixText($0.name) }
                        .filter { !$0.isEmpty && $0 != ownerName }

                    guard !participants.isEmpty else { continue }

                    // Extract messages from participants (not owner)
                    for msg in messageFile.messages {
                        guard let sender = fixText(msg.sender_name),
                              sender != ownerName,
                              let content = fixText(msg.content),
                              !content.isEmpty,
                              let timestampMs = msg.timestamp_ms else { continue }

                        // Skip reactions and system messages
                        if content.hasPrefix("Reacted ") || content.hasPrefix("You sent ") || content.hasPrefix("Liked ") {
                            continue
                        }

                        let timestamp = Date(timeIntervalSince1970: Double(timestampMs) / 1000.0)

                        allMessages.append(RawMessage(
                            sender: sender,
                            content: content,
                            timestamp: timestamp,
                            timestampMs: timestampMs
                        ))
                    }
                }
            }
        }

        // Sort by timestamp ascending
        allMessages.sort { $0.timestampMs < $1.timestampMs }

        print("✅ [MetaParser] Extracted \(allMessages.count) messages from \(platform.displayName)")

        // Determine persona name (most common sender that's not owner)
        var senderCounts: [String: Int] = [:]
        for msg in allMessages {
            senderCounts[msg.sender, default: 0] += 1
        }

        let personaName = senderCounts.max(by: { $0.value < $1.value })?.key ?? "Unknown"

        return (allMessages, personaName)
    }

    // MARK: - Owner Detection

    private func detectOwnerName(messagesURL: URL, folders: [String]) throws -> String {
        var nameCounts: [String: Int] = [:]

        for folder in folders {
            let folderURL = messagesURL.appendingPathComponent(folder)
            guard FileManager.default.fileExists(atPath: folderURL.path) else { continue }

            let conversations = try FileManager.default.contentsOfDirectory(
                at: folderURL,
                includingPropertiesForKeys: nil
            ).filter { $0.hasDirectoryPath }.prefix(50)  // Sample first 50

            for convDir in conversations {
                let firstFile = convDir.appendingPathComponent("message_1.json")
                guard FileManager.default.fileExists(atPath: firstFile.path) else { continue }

                let data = try Data(contentsOf: firstFile)
                let messageFile = try JSONDecoder().decode(MetaMessageFile.self, from: data)

                for participant in messageFile.participants {
                    if let name = fixText(participant.name), !name.isEmpty {
                        nameCounts[name, default: 0] += 1
                    }
                }
            }
        }

        // Owner appears in most conversations
        guard let (owner, _) = nameCounts.max(by: { $0.value < $1.value }) else {
            throw ParserError.cannotDetectOwner
        }

        return owner
    }

    // MARK: - Text Fixing (Meta's UTF-8 double-encoding)

    /// Fix Meta's double-encoding bug: UTF-8 stored as Latin-1
    /// This is the KEY fix for emoji and non-ASCII characters
    private func fixText(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else { return nil }

        // Fix Meta's double-encoding: UTF-8 stored as Latin-1
        if let latin1Data = value.data(using: .isoLatin1),
           let fixed = String(data: latin1Data, encoding: .utf8) {
            return fixed
        }

        return value
    }

    enum ParserError: LocalizedError {
        case cannotDetectOwner

        var errorDescription: String? {
            switch self {
            case .cannotDetectOwner: return "Cannot detect owner name from conversations. The export may be corrupted or empty."
            }
        }
    }
}

// MARK: - Helper

@available(iOS 18.0, *)
private class ColocutorBuilder {
    let name: String
    let platform: SourceFormat
    var conversationPaths: Set<String> = []
    var messageCount: Int = 0
    var firstTimestamp: Date?
    var lastTimestamp: Date?

    init(name: String, platform: SourceFormat) {
        self.name = name
        self.platform = platform
    }

    func addConversationPath(_ path: String) {
        conversationPaths.insert(path)
    }

    func build() -> Colocutor {
        let allPaths = conversationPaths.sorted().joined(separator: "|||")

        return Colocutor(
            name: name,
            messageCount: messageCount,
            firstTimestamp: firstTimestamp,
            lastTimestamp: lastTimestamp,
            platform: platform,
            conversationPath: allPaths,
            isDeletedUser: false  // Regular named user
        )
    }
}
