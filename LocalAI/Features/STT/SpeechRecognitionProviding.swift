//
//  SpeechRecognitionProviding.swift
//  tts
//
//  Provides an abstraction over the concrete speech-recognition manager so
//  VoiceConversationManager can compile on platforms that lack the modern
//  SpeechTranscriber APIs. The real manager is only available on iOS 26+, so
//  older systems use `StubSpeechRecognitionManager`.
//

import Foundation
import AVFoundation
import Combine

@MainActor
protocol SpeechRecognitionProviding: ObservableObject, AnyObject {
    var isInitialized: Bool { get }
    var isListening: Bool { get }

    func initialize(locale: Locale) async throws
    func startListening(
        onVolatile: @escaping (String) -> Void,
        onFinal: @escaping (String) -> Void,
        onUserStoppedTalking: @escaping () -> Void
    ) async throws

    func stopListening() async
    func processAudioBuffer(_ buffer: AVAudioPCMBuffer) throws
    func cleanup() async
}

enum SpeechRecognitionUnavailableError: LocalizedError {
    case unsupportedPlatform

    var errorDescription: String? {
        switch self {
        case .unsupportedPlatform:
            return "Speech recognition is not supported on this iOS version."
        }
    }
}

/// Fallback implementation for devices that cannot use the modern SpeechTranscriber APIs.
@MainActor
final class StubSpeechRecognitionManager: ObservableObject, SpeechRecognitionProviding {
    let objectWillChange = ObservableObjectPublisher()
    var isInitialized: Bool { false }
    var isListening: Bool { false }

    func initialize(locale: Locale = .current) async throws {
        throw SpeechRecognitionUnavailableError.unsupportedPlatform
    }

    func startListening(
        onVolatile: @escaping (String) -> Void,
        onFinal: @escaping (String) -> Void,
        onUserStoppedTalking: @escaping () -> Void
    ) async throws {
        throw SpeechRecognitionUnavailableError.unsupportedPlatform
    }

    func stopListening() async {
        // Nothing to stop
    }

    func processAudioBuffer(_ buffer: AVAudioPCMBuffer) throws {
        // Ignored
    }

    func cleanup() async {
        // Nothing to clean up
    }
}
