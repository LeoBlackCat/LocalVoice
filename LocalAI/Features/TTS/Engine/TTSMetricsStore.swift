//
//  TTSMetricsStore.swift
//  TTS Performance Metrics Storage
//
//  Stores per-voice generation metrics for display in Developer settings
//

import Foundation
import Observation

@available(iOS 18.0, *)
@MainActor
@Observable
class TTSMetricsStore {
    static let shared = TTSMetricsStore()

    struct VoiceMetric: Identifiable {
        let id = UUID()
        let voiceName: String
        let displayName: String
        let codesGenerated: Int
        let generationTime: TimeInterval
        let timestamp: Date

        var codesPerSecond: Double {
            generationTime > 0 ? Double(codesGenerated) / generationTime : 0
        }
    }

    struct VoiceStats: Identifiable {
        var id: String { voiceName }
        let voiceName: String
        let displayName: String
        let avgCodesPerSecond: Double
        let avgGenerationTime: TimeInterval
        let avgCodesGenerated: Double
        let totalGenerations: Int
    }

    private(set) var metrics: [VoiceMetric] = []

    var hasMetrics: Bool {
        !metrics.isEmpty
    }

    private init() {}

    func record(voiceName: String, displayName: String, codes: Int, time: TimeInterval) {
        let metric = VoiceMetric(
            voiceName: voiceName,
            displayName: displayName,
            codesGenerated: codes,
            generationTime: time,
            timestamp: Date()
        )
        metrics.append(metric)
    }

    /// Get aggregated stats per voice, sorted by average codes/sec (fastest first)
    var voiceStats: [VoiceStats] {
        let grouped = Dictionary(grouping: metrics, by: { $0.voiceName })

        return grouped.map { voiceName, voiceMetrics in
            let totalCodes = voiceMetrics.reduce(0) { $0 + $1.codesGenerated }
            let totalTime = voiceMetrics.reduce(0.0) { $0 + $1.generationTime }
            let count = voiceMetrics.count
            let displayName = voiceMetrics.first?.displayName ?? voiceName

            return VoiceStats(
                voiceName: voiceName,
                displayName: displayName,
                avgCodesPerSecond: totalTime > 0 ? Double(totalCodes) / totalTime : 0,
                avgGenerationTime: count > 0 ? totalTime / Double(count) : 0,
                avgCodesGenerated: count > 0 ? Double(totalCodes) / Double(count) : 0,
                totalGenerations: count
            )
        }
        .sorted { $0.avgCodesPerSecond > $1.avgCodesPerSecond }  // Fastest first
    }

    func clear() {
        metrics.removeAll()
    }
}
