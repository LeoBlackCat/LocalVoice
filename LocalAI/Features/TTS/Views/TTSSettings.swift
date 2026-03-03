//
//  TTSSettings.swift
//  LocalVoice - Shared TTS Settings
//
//  Centralized TTS configuration accessible from Settings tab and TTS tab
//

import Foundation
import Combine
import AVFoundation

class TTSSettings: ObservableObject {
    // Engine enum kept for API compatibility (always .apple)
    enum Engine: String, CaseIterable, Identifiable {
        case custom  // Unused, kept for compatibility
        case apple

        var id: String { rawValue }
        var displayName: String {
            switch self {
            case .custom: return "Custom"
            case .apple: return "Apple TTS"
            }
        }
    }

    static let shared = TTSSettings()

    // Voice selection
    @Published var selectedVoiceId: String {
        didSet {
            UserDefaults.standard.set(selectedVoiceId, forKey: "tts_selectedVoiceId")
        }
    }

    // Streaming mode
    @Published var useStreamingMode: Bool {
        didSet {
            UserDefaults.standard.set(useStreamingMode, forKey: "tts_useStreamingMode")
        }
    }

    // Generation parameters
    @Published var temperature: Float {
        didSet {
            UserDefaults.standard.set(temperature, forKey: "tts_temperature")
        }
    }

    @Published var topK: Int32 {
        didSet {
            UserDefaults.standard.set(topK, forKey: "tts_topK")
        }
    }

    @Published var topP: Float {
        didSet {
            UserDefaults.standard.set(topP, forKey: "tts_topP")
        }
    }

    @Published var useRandomSeed: Bool {
        didSet {
            UserDefaults.standard.set(useRandomSeed, forKey: "tts_useRandomSeed")
        }
    }

    @Published var engine: Engine {
        didSet {
            UserDefaults.standard.set(engine.rawValue, forKey: "tts_engine")
        }
    }

    @Published var selectedAppleVoiceId: String {
        didSet {
            UserDefaults.standard.set(selectedAppleVoiceId, forKey: "tts_selectedAppleVoiceId")
        }
    }
    
    @Published var enableKaraoke: Bool {
        didSet {
            UserDefaults.standard.set(enableKaraoke, forKey: "tts_enableKaraoke")
        }
    }
    
    @Published var realtimeRatioAverage: Double {
        didSet {
            UserDefaults.standard.set(realtimeRatioAverage, forKey: "tts_realtimeRatioAverage")
        }
    }
    
    @Published var realtimeRatioSampleCount: Int {
        didSet {
            UserDefaults.standard.set(realtimeRatioSampleCount, forKey: "tts_realtimeRatioSampleCount")
        }
    }
    
    // UI Theme
    enum VisualTheme: String, CaseIterable, Identifiable {
        case minimal
        case editorial
        case terminal

        var id: String { rawValue }
        var displayName: String {
            switch self {
            case .minimal: return "Minimalist"
            case .editorial: return "Editorial"
            case .terminal: return "Terminal"
            }
        }
    }
    
    @Published var visualTheme: VisualTheme {
        didSet {
            UserDefaults.standard.set(visualTheme.rawValue, forKey: "tts_visualTheme")
        }
    }

    private init() {
        // Load from UserDefaults
        self.selectedVoiceId = UserDefaults.standard.string(forKey: "tts_selectedVoiceId") ?? ""
        self.useStreamingMode = UserDefaults.standard.object(forKey: "tts_useStreamingMode") as? Bool ?? true
        self.temperature = UserDefaults.standard.object(forKey: "tts_temperature") as? Float ?? 0.8
        self.topK = UserDefaults.standard.object(forKey: "tts_topK") as? Int32 ?? 50
        self.topP = UserDefaults.standard.object(forKey: "tts_topP") as? Float ?? 0.95
        self.useRandomSeed = UserDefaults.standard.bool(forKey: "tts_useRandomSeed")
        self.engine = .apple  // Always use Apple TTS

        // Smart Apple voice selection (only on first run)
        if let savedVoiceId = UserDefaults.standard.string(forKey: "tts_selectedAppleVoiceId") {
            self.selectedAppleVoiceId = savedVoiceId
        } else {
            let bestVoice = Self.selectBestAppleVoice()
            self.selectedAppleVoiceId = bestVoice
            UserDefaults.standard.set(bestVoice, forKey: "tts_selectedAppleVoiceId")
            print("🎙️ First run: Selected best Apple voice: \(bestVoice)")
        }

        self.enableKaraoke = UserDefaults.standard.object(forKey: "tts_enableKaraoke") as? Bool ?? true

        let loadedRatio = UserDefaults.standard.double(forKey: "tts_realtimeRatioAverage")
        self.realtimeRatioAverage = loadedRatio == 0 ? 1.0 : loadedRatio
        self.realtimeRatioSampleCount = UserDefaults.standard.integer(forKey: "tts_realtimeRatioSampleCount")
        
        let themeRaw = UserDefaults.standard.string(forKey: "tts_visualTheme")
        // If the stored theme was removed (neoBrutalism, monochrome, neon), fallback to editorial
        if let raw = themeRaw, ["neoBrutalism", "monochrome", "neon"].contains(raw) {
            self.visualTheme = .editorial
        } else {
            self.visualTheme = VisualTheme(rawValue: themeRaw ?? "editorial") ?? .editorial
        }
    }

    func reset() {
        selectedVoiceId = ""
        useStreamingMode = true
        temperature = 1.0
        topK = 50
        topP = 0.95
        useRandomSeed = false
        engine = .apple
        selectedAppleVoiceId = Self.selectBestAppleVoice()
        enableKaraoke = true
        realtimeRatioAverage = 1.0
        realtimeRatioSampleCount = 0
        visualTheme = .editorial
    }

    /// Selects the best available Apple voice with priority:
    /// 1. Enhanced voices with "Enhanced" in name (premium voices)
    /// 2. Any other enhanced quality voices
    /// 3. Samantha (fallback)
    private static func selectBestAppleVoice() -> String {
        let allVoices = AVSpeechSynthesisVoice.speechVoices()

        // Priority 1: Enhanced voices with "Enhanced" in the name (case-insensitive)
        let premiumEnhanced = allVoices.filter {
            $0.quality == .enhanced && $0.name.lowercased().contains("enhanced")
        }

        print("🔍 Found \(premiumEnhanced.count) premium enhanced voices:")
        for voice in premiumEnhanced {
            print("   - \(voice.name) (\(voice.language))")
        }

        if let voice = premiumEnhanced.randomElement() {
            print("🎙️ Selected premium enhanced voice: \(voice.name)")
            return voice.identifier
        }

        // Priority 2: Any other enhanced voices
        let anyEnhanced = allVoices.filter { $0.quality == .enhanced }

        print("🔍 Found \(anyEnhanced.count) enhanced voices total")

        if let voice = anyEnhanced.randomElement() {
            print("🎙️ Selected enhanced voice: \(voice.name)")
            return voice.identifier
        }

        // Priority 3: Fallback to Samantha
        print("🎙️ No enhanced voices found, using Samantha")
        return "com.apple.voice.compact.en-US.Samantha"
    }

    func updateRealtimeRatioBenchmark(with ratio: Double) {
        guard ratio.isFinite, ratio > 0 else { return }
        let previousCount = realtimeRatioSampleCount
        let newCount = previousCount + 1
        let weightedSum = realtimeRatioAverage * Double(previousCount) + ratio
        realtimeRatioAverage = weightedSum / Double(newCount)
        realtimeRatioSampleCount = newCount
    }
}
