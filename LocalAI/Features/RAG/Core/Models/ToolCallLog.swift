//
//  ToolCallLog.swift
//  tts
//
//  Created by Leo on 11/22/25.
//


// MARK: - Tool Call Log Model

struct ToolCallLog: Identifiable {
    let id = UUID()
    let timestamp: Date
    let query: String
    let topK: Int
    let results: [SearchResult]  // Store actual results

    var formattedTime: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: timestamp)
    }

    var documentCount: Int {
        Set(results.map { $0.document.id }).count
    }

    var uniqueDocuments: [StoredDocument] {
        var seen = Set<Int64>()
        var docs: [StoredDocument] = []
        for result in results {
            if !seen.contains(result.document.id) {
                seen.insert(result.document.id)
                docs.append(result.document)
            }
        }
        return docs
    }
}
