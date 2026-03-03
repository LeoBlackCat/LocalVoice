//
//  WhatsAppParser.swift
//  PersonaBuilder Integration
//
//  Parser for WhatsApp .txt exports
//  Adapted from: /Users/leo/dev/personal/extractor/persona_builder/Sources/PersonaBuilder/WhatsAppParser.swift
//

import Foundation

@available(iOS 18.0, *)
class WhatsAppParser {

    let fileURL: URL

    init(fileURL: URL) {
        self.fileURL = fileURL
    }

    // MARK: - List Participants

    /// List all participants in the chat for user selection
    func listParticipants() throws -> [Colocutor] {
        let content = try String(contentsOf: fileURL, encoding: .utf8)
        let lines = content.components(separatedBy: .newlines)

        var participants: [String: ParticipantBuilder] = [:]

        let pattern = #"\[(\d{1,2}/\d{1,2}/\d{2,4}),\s*(\d{1,2}:\d{2}(?::\d{2})?(?:\s*[AP]M)?)\]\s*([^:]+):\s*(.+)"#
        let regex = try NSRegularExpression(pattern: pattern, options: [])

        for line in lines {
            let range = NSRange(line.startIndex..., in: line)
            guard let match = regex.firstMatch(in: line, options: [], range: range) else { continue }

            guard let dateRange = Range(match.range(at: 1), in: line),
                  let timeRange = Range(match.range(at: 2), in: line),
                  let senderRange = Range(match.range(at: 3), in: line) else { continue }

            let dateStr = String(line[dateRange])
            let timeStr = String(line[timeRange])
            let sender = String(line[senderRange]).trimmingCharacters(in: .whitespaces)

            // Skip system messages
            if sender.isEmpty || sender.contains("Messages and calls are end-to-end encrypted") {
                continue
            }

            let timestamp = parseTimestamp(date: dateStr, time: timeStr)

            let builder = participants[sender] ?? ParticipantBuilder(name: sender, filePath: fileURL.path)
            builder.messageCount += 1

            if let ts = timestamp {
                if builder.firstTimestamp == nil || ts < builder.firstTimestamp! {
                    builder.firstTimestamp = ts
                }
                if builder.lastTimestamp == nil || ts > builder.lastTimestamp! {
                    builder.lastTimestamp = ts
                }
            }

            participants[sender] = builder
        }

        return participants.values
            .map { $0.build() }
            .sorted { $0.messageCount > $1.messageCount }
    }

    // MARK: - Extract Messages for Selected Participant

    /// Extract all messages from a specific participant
    func extractMessages(for colocutor: Colocutor) throws -> [RawMessage] {
        let content = try String(contentsOf: fileURL, encoding: .utf8)
        let lines = content.components(separatedBy: .newlines)

        var messages: [RawMessage] = []

        let pattern = #"\[(\d{1,2}/\d{1,2}/\d{2,4}),\s*(\d{1,2}:\d{2}(?::\d{2})?(?:\s*[AP]M)?)\]\s*([^:]+):\s*(.+)"#
        let regex = try NSRegularExpression(pattern: pattern, options: [])

        for line in lines {
            let range = NSRange(line.startIndex..., in: line)
            guard let match = regex.firstMatch(in: line, options: [], range: range) else { continue }

            guard let dateRange = Range(match.range(at: 1), in: line),
                  let timeRange = Range(match.range(at: 2), in: line),
                  let senderRange = Range(match.range(at: 3), in: line),
                  let contentRange = Range(match.range(at: 4), in: line) else { continue }

            let dateStr = String(line[dateRange])
            let timeStr = String(line[timeRange])
            let sender = String(line[senderRange]).trimmingCharacters(in: .whitespaces)
            let messageContent = String(line[contentRange]).trimmingCharacters(in: .whitespaces)

            // Only include messages from the selected colocutor
            guard sender == colocutor.name else { continue }

            // Skip media placeholders and system messages
            if messageContent == "<Media omitted>" ||
               messageContent.hasPrefix("This message was deleted") ||
               messageContent.isEmpty {
                continue
            }

            guard let timestamp = parseTimestamp(date: dateStr, time: timeStr) else { continue }

            messages.append(RawMessage(
                sender: sender,
                content: messageContent,
                timestamp: timestamp,
                timestampMs: Int64(timestamp.timeIntervalSince1970 * 1000)
            ))
        }

        return messages
    }

    // MARK: - Extract All Messages (Legacy)

    /// Extract all messages from the WhatsApp export (returns all participants' messages)
    /// Legacy method - prefer listParticipants() + extractMessages(for:) for user selection
    func extractAllMessages() throws -> ([RawMessage], String) {
        let content = try String(contentsOf: fileURL, encoding: .utf8)
        let lines = content.components(separatedBy: .newlines)

        var messages: [RawMessage] = []
        var senderCounts: [String: Int] = [:]

        // WhatsApp format: [MM/DD/YY, HH:MM:SS AM/PM] Sender: Message
        // or: [DD/MM/YY, HH:MM:SS] Sender: Message
        let pattern = #"\[(\d{1,2}/\d{1,2}/\d{2,4}),\s*(\d{1,2}:\d{2}(?::\d{2})?(?:\s*[AP]M)?)\]\s*([^:]+):\s*(.+)"#
        let regex = try NSRegularExpression(pattern: pattern, options: [])

        print("📝 [WhatsAppParser] Parsing \(lines.count) lines...")

        for line in lines {
            let range = NSRange(line.startIndex..., in: line)
            guard let match = regex.firstMatch(in: line, options: [], range: range) else { continue }

            guard let dateRange = Range(match.range(at: 1), in: line),
                  let timeRange = Range(match.range(at: 2), in: line),
                  let senderRange = Range(match.range(at: 3), in: line),
                  let contentRange = Range(match.range(at: 4), in: line) else { continue }

            let dateStr = String(line[dateRange])
            let timeStr = String(line[timeRange])
            let sender = String(line[senderRange]).trimmingCharacters(in: .whitespaces)
            let messageContent = String(line[contentRange]).trimmingCharacters(in: .whitespaces)

            // Skip system messages
            if sender.isEmpty || sender.contains("Messages and calls are end-to-end encrypted") {
                continue
            }

            // Skip media placeholders and system messages
            if messageContent == "<Media omitted>" ||
               messageContent.hasPrefix("This message was deleted") ||
               messageContent.isEmpty {
                continue
            }

            guard let timestamp = parseTimestamp(date: dateStr, time: timeStr) else { continue }

            messages.append(RawMessage(
                sender: sender,
                content: messageContent,
                timestamp: timestamp,
                timestampMs: Int64(timestamp.timeIntervalSince1970 * 1000)
            ))

            senderCounts[sender, default: 0] += 1
        }

        print("✅ [WhatsAppParser] Extracted \(messages.count) messages")

        // Determine persona name (most common sender)
        let personaName = senderCounts.max(by: { $0.value < $1.value })?.key ?? "Unknown"

        // Filter to only messages from persona (not other participants)
        let personaMessages = messages.filter { $0.sender == personaName }

        print("   Persona: \(personaName) (\(personaMessages.count) messages)")

        return (personaMessages, personaName)
    }

    // MARK: - Timestamp Parsing

    private func parseTimestamp(date: String, time: String) -> Date? {
        let formatters: [DateFormatter] = [
            createFormatter("M/d/yy, h:mm:ss a"),
            createFormatter("M/d/yy, h:mm a"),
            createFormatter("M/d/yy, HH:mm:ss"),
            createFormatter("M/d/yy, HH:mm"),
            createFormatter("d/M/yy, h:mm:ss a"),
            createFormatter("d/M/yy, h:mm a"),
            createFormatter("d/M/yy, HH:mm:ss"),
            createFormatter("d/M/yy, HH:mm"),
            createFormatter("MM/dd/yyyy, h:mm:ss a"),
            createFormatter("MM/dd/yyyy, h:mm a"),
        ]

        let combined = "\(date), \(time)"

        for formatter in formatters {
            if let date = formatter.date(from: combined) {
                return date
            }
        }

        return nil
    }

    private func createFormatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.dateFormat = format
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter
    }
}

// MARK: - Helper

@available(iOS 18.0, *)
private class ParticipantBuilder {
    let name: String
    let filePath: String
    var messageCount: Int = 0
    var firstTimestamp: Date?
    var lastTimestamp: Date?

    init(name: String, filePath: String) {
        self.name = name
        self.filePath = filePath
    }

    func build() -> Colocutor {
        Colocutor(
            name: name,
            messageCount: messageCount,
            firstTimestamp: firstTimestamp,
            lastTimestamp: lastTimestamp,
            platform: .whatsapp,
            conversationPath: filePath,
            isDeletedUser: false  // WhatsApp names are always visible
        )
    }
}
