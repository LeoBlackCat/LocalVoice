//
//  LogtailLogger.swift
//  LocalVoice
//
//  Stubbed - no remote logging
//

import Foundation

class LogtailLogger {
    static let shared = LogtailLogger()

    private init() {}

    // MARK: - Stubbed Log Methods (no-op)

    func info(_ message: String, category: String = "app") {
        // No-op
    }

    func debug(_ message: String, category: String = "app") {
        // No-op
    }

    func error(_ message: String, category: String = "app") {
        // No-op
    }

    func warning(_ message: String, category: String = "app") {
        // No-op
    }
}
