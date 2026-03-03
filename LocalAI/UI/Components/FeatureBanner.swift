//
//  FeatureBanner.swift
//  LocalAI
//
//  Feature banners for loading screens and tab headers
//

import Foundation

struct FeatureBanner: Identifiable {
    let id: String
    let text: String
    let imageName: String
    let showOnTabs: Bool  // false for voice conversations (loading only)

    // AI Prompts Reference (for image generation):
    // Base prompt: "iPhone 17 Pro held in one hand, screen occupies 80% of frame, single hand soft at edge, [background], square format"
    //
    // voice_clone: recording studio lighting blurred in background
    // persona: casual home setting softly blurred, warm light
    // docs: old dictionaries and linguistics textbooks blurred, university library warm lighting
    // voice_conv: AirPods and park greenery blurred in background
    // local_models: airplane window with clouds blurred in background

    static let allBanners: [FeatureBanner] = [
        FeatureBanner(
            id: "voice_clone",
            text: "Clone your voice in minutes. Use it privately on-device — your conversations never leave your phone.",
            imageName: "banner_voice_clone",
            showOnTabs: true
        ),
        FeatureBanner(
            id: "persona",
            text: "Bring old conversations to life. Your chat history stays private on your device.",
            imageName: "banner_persona",
            showOnTabs: true
        ),
        FeatureBanner(
            id: "docs",
            text: "Your private AI assistant. Train it on your documents — they never leave your phone.",
            imageName: "banner_docs",
            showOnTabs: true
        ),
        FeatureBanner(
            id: "voice_conv",
            text: "Talk, don't type. All voice processing happens on-device — truly private conversations.",
            imageName: "banner_voice_conv",
            showOnTabs: false  // Loading screen only
        ),
        FeatureBanner(
            id: "local_models",
            text: "Your AI works anywhere — airplane, subway, off-grid. No connection required after download.",
            imageName: "banner_local_models",
            showOnTabs: true
        ),
    ]

    /// Banner for loading screen - cycles through all banners based on app run count
    static var currentLoadingBanner: FeatureBanner {
        let runCount = UserDefaults.standard.integer(forKey: "appRunCount")
        let index = runCount % allBanners.count
        return allBanners[index]
    }

    /// Banner for tab screens - cycles through tab-eligible banners only (for chat empty state)
    static var currentTabBanner: FeatureBanner {
        let runCount = UserDefaults.standard.integer(forKey: "appRunCount")
        let tabBanners = allBanners.filter { $0.showOnTabs }
        let index = runCount % tabBanners.count
        return tabBanners[index]
    }

    /// Get specific banner by ID (for tab-specific banners)
    static func banner(for id: String) -> FeatureBanner {
        allBanners.first { $0.id == id } ?? allBanners[0]
    }

    // Convenience accessors for each tab
    static var voiceClone: FeatureBanner { banner(for: "voice_clone") }
    static var persona: FeatureBanner { banner(for: "persona") }
    static var docs: FeatureBanner { banner(for: "docs") }
    static var localModels: FeatureBanner { banner(for: "local_models") }

    /// Increment the run count (call on app launch)
    static func incrementRunCount() {
        let runCount = UserDefaults.standard.integer(forKey: "appRunCount")
        UserDefaults.standard.set(runCount + 1, forKey: "appRunCount")
    }

    /// Reset run count (for testing)
    static func resetRunCount() {
        UserDefaults.standard.set(0, forKey: "appRunCount")
    }
}
