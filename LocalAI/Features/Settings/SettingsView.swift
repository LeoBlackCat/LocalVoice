//
//  SettingsView.swift
//  Consolidated Settings Tab
//
//  All app settings in one place
//

import SwiftUI
import FoundationModels
import NeoBrutalism

// MARK: - Setting Categories

enum SettingCategory: String, CaseIterable, Identifiable {
    case appearance = "Appearance"
    case llmBackend = "LLM Backend"
    case about = "About"
    case tts = "Text-to-Speech"
    case aiModels = "AI & Language Models"
    case developer = "Developer"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .appearance: return "paintpalette"
        case .llmBackend: return "cpu"
        case .about: return "info.circle"
        case .tts: return "speaker.wave.3"
        case .aiModels: return "brain.head.profile"
        case .developer: return "ladybug"
        }
    }

    var iconColor: Color {
        switch self {
        case .appearance: return .purple
        case .llmBackend: return .blue
        case .about: return .gray
        case .tts: return .green
        case .aiModels: return .blue
        case .developer: return .red
        }
    }
}

@available(iOS 26.0, *)
struct SettingsView: View {
    @State private var llmManager = FoundationLLMManager()
    @StateObject private var ttsSettings = TTSSettings.shared
    @StateObject private var voiceManager = VoiceManager()
    @Environment(\.llmBackend) var llmBackend
    @EnvironmentObject var styleManager: StyleManager
    @Environment(\.layoutMode) var layoutMode
    @Environment(\.isInDrawerMode) var isInDrawerMode
    @Environment(\.hamburgerAction) var hamburgerAction

    @SceneStorage("settings_selected_category") private var selectedCategoryID: String?
    @State private var selectedCategory: SettingCategory?
    @Environment(\.horizontalSizeClass) var horizontalSizeClass

    // Local state for Metal GPU toggle (synced with UserDefaults)
    @State private var useMetalGPU: Bool = LLMBackendType.useMetalGPU

    // Demo databases sheet
    @State private var showDemoDatabaseSheet = false
    @StateObject private var demoDatabaseManager = DemoDatabaseManager.shared

    private var selectedCategoryBinding: Binding<SettingCategory?> {
        Binding(
            get: { selectedCategory },
            set: { newValue in selectedCategory = newValue }
        )
    }

    private var displayedCategories: [SettingCategory] {
        // These categories are hidden from More Settings (accessed via detail views only)
        let hiddenFromMoreSettings: Set<SettingCategory> = [.about, .tts, .aiModels, .developer]

        // In drawer mode (iPhone + iPad), filter out appearance & llmBackend since they're shown inline
        if isInDrawerMode {
            return SettingCategory.allCases.filter { $0 != .appearance && $0 != .llmBackend && !hiddenFromMoreSettings.contains($0) }
        }
        // In tab mode on iPhone (compact), also filter them out
        if horizontalSizeClass == .compact {
            return SettingCategory.allCases.filter { $0 != .appearance && $0 != .llmBackend && !hiddenFromMoreSettings.contains($0) }
        }
        // In tab mode on iPad (regular), show all categories (except hidden ones)
        return SettingCategory.allCases.filter { !hiddenFromMoreSettings.contains($0) }
    }

    var body: some View {
        Group {
            if isInDrawerMode {
                drawerModeSettings
            } else {
                splitViewSettings
            }
        }
        .sheet(isPresented: $showDemoDatabaseSheet) {
            DemoDatabaseSelectionView(
                manager: demoDatabaseManager,
                onComplete: {
                    showDemoDatabaseSheet = false
                },
                onSkip: {
                    showDemoDatabaseSheet = false
                }
            )
            .environmentObject(styleManager)
        }
    }

    // MARK: - Drawer Mode Settings (Simple List)

    @ViewBuilder
    private var drawerModeSettings: some View {
        if styleManager.isNeo {
            neoBrutalismDrawerSettings
        } else {
            classicDrawerSettings
        }
    }

    private var neoBrutalismDrawerSettings: some View {
        NavigationStack {
            neoSettingsContent
                .navigationTitle("Settings")
                .navigationBarTitleDisplayMode(.large)
                .toolbar {
                    if let hamburgerAction {
                        ToolbarItem(placement: .navigationBarLeading) {
                            NeoHamburgerButton(action: hamburgerAction)
                                .buttonStyle(.glass)
                        }
                    }
                }
                .navigationDestination(for: SettingCategory.self) { category in
                    detailView(for: category)
                }
        }
        .onAppear(perform: setupView)
    }

    // MARK: - Neobrutalism Settings Content

    private var neoSettingsContent: some View {
        ScrollView {
            VStack(spacing: 16) {
                // App Style Section
                neoAppStyleSection

                // LLM Backend Section
                neoLLMBackendSection

                // Metal GPU Toggle (when Local Models selected)
                if llmBackend.wrappedValue == .llamaCpp {
                    neoLocalModelsSection
                }

                // Navigation Categories
                neoNavigationSection
            }
            .padding()
        }
        .background(styleManager.heroBannerBackground)
    }

    private var neoAppStyleSection: some View {
        VStack(spacing: 16) {
            NBCard(type: .neutral) {
                Text("App Style")
                    .font(.headline.weight(.bold))
            } main: {
                VStack(spacing: 0) {
                    ForEach(Array(AppStyle.allCases.enumerated()), id: \.element) { index, style in
                        Button {
                            withAnimation {
                                styleManager.selectedStyle = style
                            }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(style.rawValue)
                                        .font(.body.weight(.semibold))
                                    Text(style == .classic ? "Standard iOS design" : "Bold, colorful design")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                if styleManager.selectedStyle == style {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundColor(styleManager.currentNeoColor.theme.main)
                                }
                            }
                            .padding(.vertical, 8)
                        }
                        .buttonStyle(.plain)

                        // Add divider between items (not after last)
                        if index < AppStyle.allCases.count - 1 {
                            Divider()
                        }
                    }
                }
            } footer: {
                Text("Choose between Classic iOS style and Neo-Brutalism.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            // Theme Color selector (only for neobrutalism)
            if styleManager.isNeo {
                NBCard(type: .neutral) {
                    Text("Theme Color")
                        .font(.headline.weight(.bold))
                } main: {
                    NeoBrutalismColorPicker()
                }
            }
        }
    }

    private var neoLLMBackendSection: some View {
        NBCard(type: .neutral) {
            Text("LLM Backend")
                .font(.headline.weight(.bold))
        } main: {
            VStack(spacing: 0) {
                let backends = LLMBackendType.allCases
                ForEach(Array(backends.enumerated()), id: \.element) { index, backend in
                    let isDisabled = backend == .foundation && !LLMBackendType.isAppleIntelligenceEligible

                    Button {
                        guard !isDisabled else { return }
                        withAnimation {
                            llmBackend.wrappedValue = backend
                        }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(backend.displayName)
                                        .font(.body.weight(.semibold))
                                    if isDisabled {
                                        Text("Not Eligible")
                                            .font(.caption2)
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color.gray)
                                            .clipShape(Capsule())
                                    }
                                }
                                Text(backendDescription(for: backend))
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            if llmBackend.wrappedValue == backend {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(styleManager.currentNeoColor.theme.main)
                            }
                        }
                        .padding(.vertical, 8)
                        .opacity(isDisabled ? 0.5 : 1.0)
                    }
                    .buttonStyle(.plain)
                    .disabled(isDisabled)

                    // Add divider between items (not after last)
                    if index < backends.count - 1 {
                        Divider()
                    }
                }
            }
        } footer: {
            Group {
                if !LLMBackendType.isAppleIntelligenceEligible {
                    Text("Your device doesn't support Apple Intelligence. Use Local Models instead.")
                } else {
                    Text("Choose between Apple Intelligence (default) or Local Models (advanced).")
                }
            }
            .font(.caption)
            .foregroundColor(.secondary)
        }
    }

    private var neoLocalModelsSection: some View {
        NBCard(type: .neutral) {
            Text("Local Models Options")
                .font(.headline.weight(.bold))
        } main: {
            HStack {
                Text("Use Metal GPU")
                    .font(.body)
                Spacer()
                Toggle("", isOn: $useMetalGPU)
                    .toggleStyle(.neoBrutalismSwitch)
                    .labelsHidden()
                    .onChange(of: useMetalGPU) { _, newValue in
                        LLMBackendType.useMetalGPU = newValue
                    }
            }
        } footer: {
            Text("Metal GPU may improve performance. Disable to use CPU only.")
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }

    private var neoNavigationSection: some View {
        NBCard(type: .neutral) {
            Text("More Settings")
                .font(.headline.weight(.bold))
        } main: {
            VStack(spacing: 8) {
                // About navigation link
                NavigationLink(value: SettingCategory.about) {
                    HStack {
                        Image(systemName: SettingCategory.about.icon)
                            .foregroundColor(SettingCategory.about.iconColor)
                            .frame(width: 24)
                        Text(SettingCategory.about.rawValue)
                            .font(.body.weight(.medium))
                            .foregroundColor(.primary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.bold))
                            .foregroundColor(.primary)
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 12)
                    .background(styleManager.inputBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.primary, lineWidth: 2)
                    )
                }
                .buttonStyle(.plain)

                // TEMPORARILY DISABLED: Demo Databases button
                // demoDatabasesNavigationRow

                ForEach(displayedCategories) { category in
                    NavigationLink(value: category) {
                        HStack {
                            Image(systemName: category.icon)
                                .foregroundColor(category.iconColor)
                                .frame(width: 24)
                            Text(category.rawValue)
                                .font(.body.weight(.medium))
                                .foregroundColor(.primary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                                .foregroundColor(.primary)
                        }
                        .padding(.vertical, 8)
                        .padding(.horizontal, 12)
                        .background(styleManager.inputBackground)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Color.primary, lineWidth: 2)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var demoDatabasesNavigationRow: some View {
        Button {
            demoDatabaseManager.reset()
            showDemoDatabaseSheet = true
        } label: {
            HStack {
                Image(systemName: "doc.on.doc")
                    .foregroundColor(styleManager.currentNeoColor.theme.main)
                    .frame(width: 24)
                Text("Demo Databases")
                    .font(.body.weight(.medium))
                    .foregroundColor(.primary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundColor(.primary)
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            .background(styleManager.inputBackground)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.primary, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Shared Settings List Content

    private var settingsListContent: some View {
        List {
            appearanceSection
            llmBackendSection
            if llmBackend.wrappedValue == .llamaCpp {
                localModelsOptionsSection
            }

            // About section
            Section {
                NavigationLink(value: SettingCategory.about) {
                    Label {
                        Text(SettingCategory.about.rawValue)
                    } icon: {
                        Image(systemName: SettingCategory.about.icon)
                            .foregroundColor(SettingCategory.about.iconColor)
                    }
                }
            }

            // TEMPORARILY DISABLED: Demo Databases
            // Section {
            //     demoDatabasesListRow
            // }

            ForEach(displayedCategories) { category in
                NavigationLink(value: category) {
                    Label {
                        Text(category.rawValue)
                    } icon: {
                        Image(systemName: category.icon)
                            .foregroundColor(category.iconColor)
                    }
                }
            }
        }
    }

    // TEMPORARILY DISABLED
    private var demoDatabasesListRow: some View {
        Button {
            demoDatabaseManager.reset()
            showDemoDatabaseSheet = true
        } label: {
            Label {
                Text("Demo Databases")
                    .foregroundColor(.primary)
            } icon: {
                Image(systemName: "doc.on.doc")
                    .foregroundColor(.blue)
            }
        }
    }

    private var classicDrawerSettings: some View {
        NavigationStack {
            List {
                // Always show appearance & backend sections inline in drawer mode (iPhone + iPad)
                appearanceSection
                llmBackendSection
                if llmBackend.wrappedValue == .llamaCpp {
                    localModelsOptionsSection
                }

                // About section
                Section {
                    NavigationLink(value: SettingCategory.about) {
                        Label {
                            Text(SettingCategory.about.rawValue)
                        } icon: {
                            Image(systemName: SettingCategory.about.icon)
                                .foregroundColor(SettingCategory.about.iconColor)
                        }
                    }
                }

                // TEMPORARILY DISABLED: Demo Databases
                // Section {
                //     demoDatabasesListRow
                // }

                ForEach(displayedCategories) { category in
                    NavigationLink(value: category) {
                        Label {
                            Text(category.rawValue)
                        } icon: {
                            Image(systemName: category.icon)
                                .foregroundColor(category.iconColor)
                        }
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationDestination(for: SettingCategory.self) { category in
                detailView(for: category)
            }
        }
        .onAppear(perform: setupView)
    }

    // MARK: - Split View Settings (iPad)

    private var splitViewSettings: some View {
        NavigationSplitView {
            // Sidebar
            List(selection: selectedCategoryBinding) {
                if horizontalSizeClass == .compact {
                    appearanceSection
                    llmBackendSection
                    if llmBackend.wrappedValue == .llamaCpp {
                        localModelsOptionsSection
                    }
                }

                ForEach(displayedCategories) { category in
                    NavigationLink(value: category) {
                        Label {
                            Text(category.rawValue)
                        } icon: {
                            Image(systemName: category.icon)
                                .foregroundColor(category.iconColor)
                        }
                    }
                }
            }
            .navigationTitle("Settings")
        } detail: {
            // Detail view
            if let selectedCategory {
                detailView(for: selectedCategory)
            } else {
                Text("Select a category")
                    .foregroundColor(.secondary)
            }
        }
        .navigationSplitViewStyle(.balanced)
        .onChange(of: selectedCategory) { newValue in
            selectedCategoryID = newValue?.rawValue
        }
        .onAppear(perform: setupView)
        .onChange(of: horizontalSizeClass) { newSize in
            if newSize == .regular {
                if selectedCategory == nil {
                    selectedCategory = .appearance
                }
            } else if selectedCategory == .appearance {
                selectedCategory = nil
            }
        }
    }

    // MARK: - Setup

    private func setupView() {
        if selectedCategory == nil {
            if let selectedCategoryID,
               let restoredCategory = SettingCategory(rawValue: selectedCategoryID) {
                selectedCategory = restoredCategory
            }
        }

        // Only set default selection on iPad (regular horizontal size) and not in drawer mode
        if !isInDrawerMode && horizontalSizeClass == .regular {
            if selectedCategory == nil {
                selectedCategory = .appearance
            }
        } else if selectedCategory == .appearance && !isInDrawerMode {
            selectedCategory = nil
        }

        voiceManager.loadVoices()
    }

    @ViewBuilder
    private func detailView(for category: SettingCategory) -> some View {
        List {
            switch category {
            case .appearance:
                appearanceSection
            case .llmBackend:
                llmBackendSection
                if llmBackend.wrappedValue == .llamaCpp {
                    localModelsOptionsSection
                }
            case .about:
                aboutSection
            case .tts:
                ttsSection
            case .aiModels:
                aiModelsSection
            case .developer:
                developerSection
            }
        }
        .navigationTitle(category.rawValue)
        .navigationBarTitleDisplayMode(.large)
    }

    // MARK: - Section Views

    @ViewBuilder
    private var appearanceSection: some View {
        Group {
            Section {
                // App Style selector (like Engine selector)
                ForEach(AppStyle.allCases) { style in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(style.rawValue)
                                .font(.body)
                            Text(style == .classic ? "Standard iOS design" : "Bold, colorful design")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        if styleManager.selectedStyle == style {
                            Image(systemName: "checkmark")
                                .foregroundColor(.blue)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation {
                            styleManager.selectedStyle = style
                        }
                    }
                }
            } header: {
                Text("App Style")
            } footer: {
                Text("Choose between Classic iOS style and Neo-Brutalism.")
            }

            // Layout Mode selector - HIDDEN (drawer mode is default)
            // Uncomment this section to allow switching between tabs and drawer
            /*
            if let layoutMode {
                Section {
                    ForEach(LayoutMode.allCases, id: \.self) { mode in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(mode.displayName)
                                    .font(.body)
                                Text(mode == .tabs ? "Traditional tab bar navigation" : "Hamburger menu with drawer")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            if layoutMode.wrappedValue == mode {
                                Image(systemName: "checkmark")
                                    .foregroundColor(.blue)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            withAnimation {
                                layoutMode.wrappedValue = mode
                            }
                        }
                    }
                } header: {
                    Text("Navigation Layout")
                } footer: {
                    Text("Choose how you navigate between Chat, Documents, and Settings.")
                }
            }
            */

            // Theme/Color selector (conditional based on style)
            if styleManager.isNeo {
                Section {
                    NeoBrutalismColorPicker()
                } header: {
                    Text("Theme Color")
                }
            } else {
                Section {
                    ForEach(TTSSettings.VisualTheme.allCases) { theme in
                        HStack {
                            Text(theme.displayName)
                            Spacer()
                            if ttsSettings.visualTheme == theme {
                                Image(systemName: "checkmark")
                                    .foregroundColor(.blue)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            withAnimation {
                                ttsSettings.visualTheme = theme
                            }
                        }
                    }
                } header: {
                    Text("Visual Theme")
                } footer: {
                    Text("Choose the visual style for chat messages.")
                }
            }
        }
    }

    private var llmBackendSection: some View {
        Section {
            ForEach(LLMBackendType.allCases, id: \.self) { backend in
                let isDisabled = backend == .foundation && !LLMBackendType.isAppleIntelligenceEligible

                HStack {
                    VStack(alignment: .leading) {
                        HStack(spacing: 6) {
                            Text(backend.displayName)
                                .font(.body)
                            if isDisabled {
                                Text("Not Eligible")
                                    .font(.caption2)
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.gray)
                                    .clipShape(Capsule())
                            }
                        }
                        Text(backendDescription(for: backend))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    if llmBackend.wrappedValue == backend {
                        Image(systemName: "checkmark")
                            .foregroundColor(.blue)
                    }
                }
                .contentShape(Rectangle())
                .opacity(isDisabled ? 0.5 : 1.0)
                .onTapGesture {
                    guard !isDisabled else { return }
                    withAnimation {
                        llmBackend.wrappedValue = backend
                    }
                }
            }
        } header: {
            Text("LLM Backend")
        } footer: {
            if !LLMBackendType.isAppleIntelligenceEligible {
                Text("Your device doesn't support Apple Intelligence. Use Local Models instead.")
            } else {
                Text("Choose between Apple Intelligence (default) or Local Models (advanced)")
            }
        }
    }

    private var localModelsOptionsSection: some View {
        Section {
            Toggle("Use Metal GPU", isOn: Binding(
                get: { LLMBackendType.useMetalGPU },
                set: { LLMBackendType.useMetalGPU = $0 }
            ))
        } header: {
            Text("Local Models Options")
        } footer: {
            Text("Metal GPU acceleration may improve performance on newer devices. Disable if you experience issues or want to compare CPU vs GPU performance. Requires reloading the model.")
        }
    }

    private func backendDescription(for backend: LLMBackendType) -> String {
        switch backend {
        case .foundation:
            if !LLMBackendType.isAppleIntelligenceEligible {
                return "Requires iPhone 15 Pro or later"
            }
            return "On-device, private, uses Apple Intelligence"
        case .llamaCpp:
            return "Download models in the Models tab"
        }
    }

    private var aboutSection: some View {
        Group {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Privacy Policy for Local Voice")
                        .font(.headline)

                    Text("Local Voice processes your text, documents, and AI on-device. Your content never leaves your device.")
                        .font(.body)

                    Text("Custom voice creation: audio samples are securely sent to our server for one-time processing and immediately deleted.")
                        .font(.body)
                        .foregroundColor(.secondary)

                    Text("Diagnostics: anonymous crash reports and performance data may be collected to improve the app. No personal information is included.")
                        .font(.body)
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 4)
            }

            Section {
                Link(destination: URL(string: "mailto:leonid.ivanov@gmail.com")!) {
                    HStack {
                        Text("Contact")
                        Spacer()
                        Text("leonid.ivanov@gmail.com")
                            .foregroundColor(.blue)
                    }
                }
            }

            Section {
                Text("© 2025-2026 Leonid Ivanov, Nets Technologies FZCO, Ajman, the UAE")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }

            Section {
                HStack {
                    Text("App Version")
                    Spacer()
                    Text(appVersion)
                        .foregroundColor(.secondary)
                }

                HStack {
                    Text("Build Number")
                    Spacer()
                    Text(buildNumber)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown"
    }

    private var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown"
    }

    private var ttsSection: some View {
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
        } footer: {
            Text("Configure voice, streaming mode, and generation parameters")
        }
    }

    private var aiModelsSection: some View {
        Section {
            NavigationLink {
                LLMSettingsDetailView(llmManager: llmManager)
            } label: {
                HStack {
                    Image(systemName: "brain.head.profile")
                        .foregroundColor(.blue)
                    Text("Apple Intelligence")
                    Spacer()
                    if llmManager.isAvailable {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                            .font(.caption)
                    } else {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.red)
                            .font(.caption)
                    }
                }
            }

            // TODO: Add Local Models (llama.cpp) settings link when ModelDownloadView is created
        } footer: {
            Text("Configure LLM settings. Local Models can be downloaded when that backend is selected.")
        }
    }

    private var developerSection: some View {
        Section {
            NavigationLink {
                DebugOptionsView()
            } label: {
                HStack {
                    Image(systemName: "ladybug")
                        .foregroundColor(.red)
                    Text("Debug Options")
                }
            }
        }
    }
}
// MARK: - Preview

#Preview {
    if #available(iOS 26.0, *) {
        SettingsView()
    } else {
        Text("Settings require iOS 18.0+")
    }
}
