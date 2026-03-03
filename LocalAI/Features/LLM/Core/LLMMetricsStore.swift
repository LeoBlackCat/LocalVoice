//
//  LLMMetricsStore.swift
//  LLM Performance Metrics Storage
//
//  Stores last generation metrics for display in Developer settings
//

import Foundation
import Observation

@available(iOS 18.0, *)
@MainActor
@Observable
class LLMMetricsStore {
    static let shared = LLMMetricsStore()

    // Last generation metrics
    var lastPromptTokens: Int = 0
    var lastGeneratedTokens: Int = 0
    var lastPromptProcessingTime: TimeInterval = 0
    var lastGenerationTime: TimeInterval = 0
    var lastTotalTime: TimeInterval = 0
    var lastStopReason: String = ""
    var lastModelName: String = ""
    var lastTimestamp: Date?

    // GPU info
    var isMetalEnabled: Bool = false
    var gpuName: String = ""

    // Computed metrics
    var promptTokensPerSecond: Double {
        lastPromptProcessingTime > 0 ? Double(lastPromptTokens) / lastPromptProcessingTime : 0
    }

    var generationTokensPerSecond: Double {
        lastGenerationTime > 0 ? Double(lastGeneratedTokens) / lastGenerationTime : 0
    }

    var hasMetrics: Bool {
        lastTimestamp != nil
    }

    private init() {}

    func update(
        promptTokens: Int,
        generatedTokens: Int,
        promptProcessingTime: TimeInterval,
        generationTime: TimeInterval,
        totalTime: TimeInterval,
        stopReason: String,
        modelName: String,
        metalEnabled: Bool,
        gpuName: String
    ) {
        self.lastPromptTokens = promptTokens
        self.lastGeneratedTokens = generatedTokens
        self.lastPromptProcessingTime = promptProcessingTime
        self.lastGenerationTime = generationTime
        self.lastTotalTime = totalTime
        self.lastStopReason = stopReason
        self.lastModelName = modelName
        self.lastTimestamp = Date()
        self.isMetalEnabled = metalEnabled
        self.gpuName = gpuName
    }

    func clear() {
        lastPromptTokens = 0
        lastGeneratedTokens = 0
        lastPromptProcessingTime = 0
        lastGenerationTime = 0
        lastTotalTime = 0
        lastStopReason = ""
        lastModelName = ""
        lastTimestamp = nil
    }
}
