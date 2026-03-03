import Foundation

/// Logger for API requests and responses
public class Logger: @unchecked Sendable {
    private static let callCounterLock = NSLock()
    private nonisolated(unsafe) static var _callCounter = 0

    private static var callCounter: Int {
        get {
            callCounterLock.lock()
            defer { callCounterLock.unlock() }
            return _callCounter
        }
        set {
            callCounterLock.lock()
            defer { callCounterLock.unlock() }
            _callCounter = newValue
        }
    }

    private let logDir: URL
    private let model: String

    public init(model: String, logDirectory: URL? = nil) {
        self.model = model

        if let logDir = logDirectory {
            self.logDir = logDir
        } else {
            let baseDir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            self.logDir = baseDir.appendingPathComponent("log")
        }

        try? FileManager.default.createDirectory(at: logDir, withIntermediateDirectories: true)
    }

    public func log(request: String, response: String, error: String? = nil) {
        Logger.callCounter += 1
        let timestamp = formatTimestamp(Date())
        let counter = String(format: "%03d", Logger.callCounter)

        let requestFile = logDir.appendingPathComponent("\(timestamp)_\(counter)_\(model)_request.txt")
        let responseFile = logDir.appendingPathComponent("\(timestamp)_\(counter)_\(model)_response.txt")

        try? request.write(to: requestFile, atomically: true, encoding: .utf8)
        try? response.write(to: responseFile, atomically: true, encoding: .utf8)

        if let error = error {
            let errorFile = logDir.appendingPathComponent("\(timestamp)_\(counter)_\(model)_error.txt")
            try? error.write(to: errorFile, atomically: true, encoding: .utf8)
        }
    }

    private func formatTimestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        return formatter.string(from: date)
    }
}
