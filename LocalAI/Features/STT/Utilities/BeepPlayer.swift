//
//  BeepPlayer.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import Foundation
import Combine

// MARK: - Beep Player (Wrapper for BeepGenerator)

/// Async wrapper for BeepGenerator
@MainActor
class BeepPlayer: ObservableObject {

    private let generator = BeepGenerator()

    // MARK: - Public Methods

    /// Play ready beep (blocking - waits for beep to finish)
    func playReadyBeep() async {
        await playBeep(.ready)
    }

    /// Play processing beep
    func playProcessingBeep() async {
        await playBeep(.processing)
    }

    // MARK: - Private Implementation

    /// Play a specific beep type (async wrapper)
    private func playBeep(_ type: BeepGenerator.BeepType) async {
        await withCheckedContinuation { continuation in
            generator.playBeep(type) {
                continuation.resume()
            }
        }
    }
}