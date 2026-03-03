// App entry point

import SwiftUI
import FoundationModels

@main
struct LocalVoiceApp: App {
    @State private var isInitializing = true
    @StateObject private var styleManager = StyleManager.shared
    // TEMPORARILY DISABLED: Set to true to skip onboarding
    @AppStorage("hasCompletedOnboarding3") private var hasCompletedOnboarding = true

    init() {
        // Increment run count for banner rotation
        FeatureBanner.incrementRunCount()
    }

    var body: some Scene {
        WindowGroup {
            if #available(iOS 18.0, *) {
                // New flow: Loading → Onboarding (first run) → Main app
                if isInitializing {
                    // Show loading screen (TTS init is deferred until user needs voice)
                    FeatureBannerLoadingView(isInitializing: $isInitializing)
                        .environmentObject(styleManager)
                } else if !hasCompletedOnboarding {
                    // Show onboarding for first-time users (after loading)
                    OnboardingView(onComplete: {
                        hasCompletedOnboarding = true
                    })
                    .environmentObject(styleManager)
                } else {
                    MainRootView().environmentObject(styleManager)
                }
            } else {
                // iOS < 18: Skip onboarding, go directly to init
                if isInitializing {
                    FeatureBannerLoadingView(isInitializing: $isInitializing)
                        .environmentObject(styleManager)
                } else {
                    MainRootView().environmentObject(styleManager)
                }
            }
        }
    }
}

// MARK: - Main Tab View (iOS 18+)

enum AppTab: Int {
    case chat = 0
    case documents = 1
    case personas = 2
    case voices = 3
    case settings = 4
}

// MARK: - Cross-Tab Navigation Notifications

extension Notification.Name {
    static let navigateToTabWithImport = Notification.Name("navigateToTabWithImport")
    static let triggerImportInTab = Notification.Name("triggerImportInTab")
}

@available(iOS 18.0, *)
struct MainTabView: View {
    // Tab selection and chat context
    @State private var selectedTab: AppTab = .chat
    @State private var activeContext: ChatContext = .global
    @State private var shouldInitializeChat: Bool = false

    var body: some View {
        if #available(iOS 26.0, *) {
            MainTabView_iOS26(
                selectedTab: $selectedTab,
                activeContext: $activeContext,
                shouldInitializeChat: $shouldInitializeChat
            )
        } else {
            // iOS 18: TTS only
            TabView {
                ContentView()
                    .tabItem {
                        Label("TTS", systemImage: "speaker.wave.3")
                    }

                TTSSettingsView_iOS18()
                    .tabItem {
                        Label("Settings", systemImage: "gearshape.fill")
                    }
            }
        }
    }
}

// iOS 18-25: TTS-only settings
@available(iOS 18.0, *)
struct TTSSettingsView_iOS18: View {
    @StateObject private var ttsSettings = TTSSettings.shared
    @StateObject private var voiceManager = VoiceManager()
    @EnvironmentObject var styleManager: StyleManager

    var body: some View {
        NavigationStack {
            List {
                // UI Style Selection
                Section {
                    Picker("App Style", selection: $styleManager.selectedStyle) {
                        ForEach(AppStyle.allCases) { style in
                            Text(style.rawValue).tag(style)
                        }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("Appearance")
                }

                // App Info Section
                Section {
                    HStack {
                        Text("App Version")
                        Spacer()
                        Text("1.0.0")
                            .foregroundColor(.secondary)
                    }

                    HStack {
                        Text("iOS Version")
                        Spacer()
                        Text(UIDevice.current.systemVersion)
                            .foregroundColor(.secondary)
                    }
                } header: {
                    Text("About")
                }

                // TTS Settings Section
                Section {
                    NavigationLink {
                        TTSSettingsDetailView(ttsSettings: ttsSettings, voiceManager: voiceManager)
                    } label: {
                        HStack {
                            Image(systemName: "speaker.wave.3")
                                .foregroundColor(.green)
                            Text("TTS Configuration")
                        }
                    }
                } header: {
                    Text("Text-to-Speech")
                } footer: {
                    Text("Configure voice, streaming mode, and generation parameters")
                }

                // iOS 26 requirement notice
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: "info.circle")
                                .foregroundColor(.blue)
                            Text("Additional Features")
                                .fontWeight(.semibold)
                        }
                        Text("AI Chat, Document RAG, and LLM features require iOS 26.0 or later")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle("Settings")
            .onAppear {
                voiceManager.loadVoices()
            }
        }
    }
}

// MARK: - Apple Intelligence Status

/// Status of Apple Intelligence availability
@available(iOS 18.0, *)
enum AppleIntelligenceStatus {
    case available
    case deviceNotEligible      // Device doesn't support Apple Intelligence
    case notEnabledOrNotReady   // Disabled in Settings OR model downloading (Apple returns same status)
}

// MARK: - LLM Backend Selection
// Note: "Persona" is a chat MODE (selected via Personas tab), not a backend.
// Personas use whichever backend is selected here (Foundation or llama.cpp).
@available(iOS 18.0, *)
enum LLMBackendType: String, CaseIterable, Codable {
    case foundation = "foundation"
    case llamaCpp = "llama_cpp"

    var displayName: String {
        switch self {
        case .foundation: return "Apple Intelligence"
        case .llamaCpp: return "Local Models"
        }
    }

    /// Check if Apple Intelligence is available on this device
    @available(iOS 26.0, *)
    static var isAppleIntelligenceEligible: Bool {
        let model = SystemLanguageModel.default
        switch model.availability {
        case .available:
            return true
        case .unavailable(let reason):
            switch reason {
            case .deviceNotEligible:
                return false  // Device hardware doesn't support it
            default:
                // Other reasons (notReady, disabled, etc.) mean device IS eligible
                // but AI isn't available for other reasons
                return true
            }
        @unknown default:
            return true
        }
    }

    /// Reason why Apple Intelligence is unavailable (for UI display)
    @available(iOS 26.0, *)
    static var appleIntelligenceUnavailableReason: String? {
        let model = SystemLanguageModel.default
        switch model.availability {
        case .available:
            return nil
        case .unavailable(let reason):
            switch reason {
            case .deviceNotEligible:
                return "Your device is not eligible for Apple Intelligence"
            case .modelNotReady:
                return "Apple Intelligence is downloading or not ready"
            case .appleIntelligenceNotEnabled:
                return "Apple Intelligence is disabled in Settings"
            @unknown default:
                return "Apple Intelligence is not available"
            }
        @unknown default:
            return nil
        }
    }

    /// The specific unavailability status (enum case for UI logic)
    @available(iOS 26.0, *)
    static var appleIntelligenceStatus: AppleIntelligenceStatus {
        let model = SystemLanguageModel.default
        switch model.availability {
        case .available:
            return .available
        case .unavailable(let reason):
            switch reason {
            case .deviceNotEligible:
                return .deviceNotEligible
            case .appleIntelligenceNotEnabled, .modelNotReady:
                // Apple returns .modelNotReady even when disabled in Settings
                return .notEnabledOrNotReady
            @unknown default:
                return .available
            }
        @unknown default:
            return .available
        }
    }

    static var current: LLMBackendType {
        if let rawValue = UserDefaults.standard.string(forKey: "llm_backend"),
           let backend = LLMBackendType(rawValue: rawValue) {
            // If user selected Foundation but device isn't eligible, fall back to llamaCpp
            if #available(iOS 26.0, *) {
                if backend == .foundation && !isAppleIntelligenceEligible {
                    return .llamaCpp
                }
            }
            return backend
        }
        // Default: Apple Intelligence if eligible, otherwise Local Models
        if #available(iOS 26.0, *) {
            return isAppleIntelligenceEligible ? .foundation : .llamaCpp
        }
        return .llamaCpp
    }

    // MARK: - Metal GPU Setting for Local Models

    private static let metalGPUKey = "llm_use_metal_gpu"

    /// Whether to use Metal GPU acceleration for local models (llama.cpp)
    /// Defaults to true
    static var useMetalGPU: Bool {
        get {
            // Default to true if not set
            if UserDefaults.standard.object(forKey: metalGPUKey) == nil {
                return true
            }
            return UserDefaults.standard.bool(forKey: metalGPUKey)
        }
        set {
            UserDefaults.standard.set(newValue, forKey: metalGPUKey)
        }
    }
}

@available(iOS 26.0, *)
struct MainTabView_iOS26: View {
    @Binding var selectedTab: AppTab
    @Binding var activeContext: ChatContext
    @Binding var shouldInitializeChat: Bool

    @State private var llmBackend: LLMBackendType = LLMBackendType.current
    @State private var foundationManager = FoundationLLMManager()
    @StateObject private var sharedTTS = SharedTTSEngine.shared

    init(selectedTab: Binding<AppTab>, activeContext: Binding<ChatContext>, shouldInitializeChat: Binding<Bool>) {
        self._selectedTab = selectedTab
        self._activeContext = activeContext
        self._shouldInitializeChat = shouldInitializeChat
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            // Chat Tab - AI conversation (backend-specific)
            NavigationStack {
                Group {
                    switch llmBackend {
                    case .foundation:
                        UnifiedChatView(
                            llmManager: foundationManager,
                            activeContext: $activeContext,
                            shouldInitializeChat: $shouldInitializeChat,
                            onSwitchBackend: { newBackend in
                                llmBackend = newBackend
                            }
                        )
                    case .llamaCpp:
                        // TODO: Will use LlamaLLMManager once created
                        Text("Local Models backend - download a model in Settings first")
                            .foregroundColor(.secondary)
                    }
                }
            }
            .tabItem {
                Label("Chat", systemImage: "message.fill")
            }
            .tag(AppTab.chat)

            // Documents Tab - Document library with RAG (backend-specific)
            NavigationStack {
                Group {
                    switch llmBackend {
                    case .foundation:
                        RAGView(
                            llmManager: foundationManager,
                            selectedAppTab: $selectedTab,
                            activeContext: $activeContext,
                            shouldInitializeChat: $shouldInitializeChat
                        )
                    case .llamaCpp:
                        // RAGView uses FoundationLLMManager for document summarization
                        RAGView(
                            llmManager: foundationManager,
                            selectedAppTab: $selectedTab,
                            activeContext: $activeContext,
                            shouldInitializeChat: $shouldInitializeChat
                        )
                    }
                }
            }
            .tabItem {
                Label("Documents", systemImage: "doc.text.fill")
            }
            .tag(AppTab.documents)

            // Settings Tab - All app settings
            SettingsView()
                .environment(\.llmBackend, $llmBackend)
                .tabItem {
                    Label("Settings", systemImage: "gearshape.fill")
                }
                .tag(AppTab.settings)
        }
        .onChange(of: llmBackend) { _, newBackend in
            // Save to UserDefaults when backend changes
            UserDefaults.standard.set(newBackend.rawValue, forKey: "llm_backend")
            print("🔄 [App] Switched LLM backend to: \(newBackend.displayName)")
        }
    }
}

// Environment key for LLM backend selection
@available(iOS 26.0, *)
struct LLMBackendKey: EnvironmentKey {
    static let defaultValue: Binding<LLMBackendType> = .constant(.foundation)
}

@available(iOS 26.0, *)
extension EnvironmentValues {
    var llmBackend: Binding<LLMBackendType> {
        get { self[LLMBackendKey.self] }
        set { self[LLMBackendKey.self] = newValue }
    }
}
