// DebugConfig.swift
// Global debug logging configuration

import Foundation

/// Debug logging configuration
/// Set enableVerboseLogs = false to reduce console spam
struct DebugConfig {
    /// Enable verbose INFO-level logs (token generation, chunk processing, etc.)
    /// Set to false for production or to reduce console spam
    static var enableVerboseLogs = false

    /// Enable critical logs only (errors, warnings, key milestones)
    static var enableCriticalLogs = true
}

/// Helper logging functions
func logVerbose(_ message: String) {
    if DebugConfig.enableVerboseLogs {
        print(message)
    }
}

func logCritical(_ message: String) {
    if DebugConfig.enableCriticalLogs {
        print(message)
    }
}
