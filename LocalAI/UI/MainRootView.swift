import SwiftUI
import NeoBrutalism

// Wrapper to ensure LLM managers are only created once
@available(iOS 26.0, *)
@MainActor
class LLMManagerWrapper<T> {
    let manager: T

    init(create: () -> T) {
        self.manager = create()
    }
}

struct MainRootView: View {
    @State private var selectedTab: AppTab = .chat
    @State private var selectedDrawerDestination: DrawerDestination = .chat
    @State private var isDrawerOpen: Bool = false
    @State private var activeContext: ChatContext = .assistant  // Start with assistant, update when RAG loads
    @State private var shouldInitializeChat: Bool = false
    @State private var layoutMode: LayoutMode = LayoutMode.current
    @State private var hasCheckedDocuments: Bool = false

    // LLM providers - use wrappers to ensure single instance across view reconstructions
    @State private var llmBackend: LLMBackendType = LLMBackendType.current
    @StateObject private var sharedTTS = SharedTTSEngine.shared
    @EnvironmentObject var styleManager: StyleManager

    // Detect device type for adaptive layout
    @Environment(\.horizontalSizeClass) var horizontalSizeClass

    // Use @State wrappers for managers to ensure single instance
    @State private var foundationManagerWrapper = LLMManagerWrapper<FoundationLLMManager>(create: { FoundationLLMManager() })
    // PersonaLLMManager - shared foundation manager injected in .task
    @State private var personaManagerWrapper = LLMManagerWrapper<PersonaLLMManager>(create: { PersonaLLMManager() })
    // LlamaLLMManager - local llama.cpp inference
    @State private var llamaManagerWrapper = LLMManagerWrapper<LlamaLLMManager>(create: { LlamaLLMManager() })

    private var foundationManager: FoundationLLMManager { foundationManagerWrapper.manager }
    private var personaManager: PersonaLLMManager { personaManagerWrapper.manager }
    private var llamaManager: LlamaLLMManager { llamaManagerWrapper.manager }

    // Computed sidebar destinations - conditionally includes .models when llama.cpp is selected
    private var sidebarDestinations: [DrawerDestination] {
        var destinations: [DrawerDestination] = [.chat, .voices, .personas, .documents]
        if llmBackend == .llamaCpp {
            destinations.append(.models)
        }
        destinations.append(.settings)
        return destinations
    }

    var body: some View {
        Group {
            if layoutMode == .drawer {
                drawerLayout
            } else {
                tabLayout
            }
        }
        .task {
            // Inject the shared LLM managers to prevent duplicate sessions
            personaManager.setFoundationManager(foundationManager)
            personaManager.setLlamaManager(llamaManager)

            // Check document count and update default context
            await updateDefaultContextBasedOnDocuments()
        }
        .onChange(of: llmBackend) { _, newValue in
            UserDefaults.standard.set(newValue.rawValue, forKey: "llm_backend")
            print("🔄 [App] Switched LLM backend to: \(newValue.displayName)")
            // Sync persona manager with new backend
            personaManager.syncBackendWithGlobalSetting()
        }
        .onChange(of: layoutMode) { _, newValue in
            newValue.save()
            print("🔄 [App] Switched layout mode to: \(newValue.displayName)")
        }
        .onChange(of: selectedDrawerDestination) { _, newValue in
            // When navigating to documents view, reset to global context (documents is always global)
            // Don't reset for .chat - it can be either global or persona depending on selection
            if newValue == .documents {
                // Only reset if we're currently in persona mode
                if case .persona = activeContext {
                    activeContext = .global
                    llmBackend = .foundation  // Reset to default backend
                    shouldInitializeChat = true
                    print("🔄 [App] Navigated to Documents, reset from persona to global mode")
                }
            }
        }
        .onChange(of: selectedTab) { _, newValue in
            // Sync tab selection to drawer destination for drawer layout
            switch newValue {
            case .chat: selectedDrawerDestination = .chat
            case .documents: selectedDrawerDestination = .documents
            case .personas: selectedDrawerDestination = .personas
            case .voices: selectedDrawerDestination = .voices
            case .settings: selectedDrawerDestination = .settings
            }

            // Same logic for tab navigation
            if newValue == .documents {
                // Only reset if we're currently in persona mode
                if case .persona = activeContext {
                    activeContext = .global
                    llmBackend = .foundation  // Reset to default backend
                    shouldInitializeChat = true
                    print("🔄 [App] Navigated to Documents (tab), reset from persona to global mode")
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .navigateToTabWithImport)) { notification in
            // Handle cross-tab navigation with import
            if let userInfo = notification.userInfo,
               let tab = userInfo["tab"] as? AppTab,
               let url = userInfo["url"] as? URL {
                print("🔀 [App] Navigating to \(tab) with import URL: \(url.lastPathComponent)")

                // Navigate to the target tab/drawer
                selectedTab = tab

                // Also update drawer destination for drawer layout
                switch tab {
                case .chat: selectedDrawerDestination = .chat
                case .documents: selectedDrawerDestination = .documents
                case .personas: selectedDrawerDestination = .personas
                case .voices: selectedDrawerDestination = .voices
                case .settings: selectedDrawerDestination = .settings
                }

                // Post a delayed notification to trigger import in the target view
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    NotificationCenter.default.post(
                        name: .triggerImportInTab,
                        object: nil,
                        userInfo: ["url": url, "targetTab": tab]
                    )
                }
            }
        }
        // Global TTS initialization overlay - shown when voice features are first accessed
        .overlay {
            if sharedTTS.showingInitPopup {
                TTSInitOverlay(
                    progress: sharedTTS.initializationProgress,
                    status: sharedTTS.initializationStatus
                )
            }
        }
    }

    // MARK: - Drawer Layout (Smart Adaptive)

    @ViewBuilder
    private var drawerLayout: some View {
        if horizontalSizeClass == .regular {
            // iPad fullscreen/landscape → NavigationSplitView with persistent sidebar
            splitViewLayout
        } else {
            // iPhone OR iPad split-screen → Drawer overlay
            overlayDrawerLayout
        }
    }

    // Sidebar layout for iPad
    private var splitViewLayout: some View {
        NavigationSplitView(columnVisibility: .constant(.all)) {
            // Sidebar
            sidebarContent
                .navigationSplitViewColumnWidth(min: 250, ideal: 300, max: 400)
        } detail: {
            // Detail view based on selection
            selectedDetailView
        }
        .nbTheme(styleManager.currentNeoColor.theme)
        .environment(\.layoutMode, $layoutMode)
        .environment(\.isInDrawerMode, true)
    }

    // Overlay drawer layout for iPhone
    private var overlayDrawerLayout: some View {
        NavigationStack {
            DrawerNavigationView(
                selectedDestination: $selectedDrawerDestination,
                isDrawerOpen: $isDrawerOpen,
                destinations: sidebarDestinations,
                chatContent: {
                    chatContentViewForDrawer
                },
                voicesContent: {
                    voicesContentViewForDrawer
                },
                personasContent: {
                    personasContentViewForDrawer
                },
                documentsContent: {
                    documentsContentViewForDrawer
                },
                modelsContent: {
                    modelsContentViewForDrawer
                },
                settingsContent: {
                    settingsContentViewForDrawer
                }
            )
            .environment(\.layoutMode, $layoutMode)
            .environment(\.isInDrawerMode, true)
        }
        .nbTheme(styleManager.currentNeoColor.theme)
    }

    // MARK: - Sidebar Content (for NavigationSplitView)

    private var sidebarContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            if styleManager.isNeo {
                neoBrutalismSidebar
            } else {
                classicSidebar
            }
        }
        .background(
            styleManager.isNeo
                ? styleManager.neoBackground
                : Color(.systemBackground)
        )
    }

    // Classic sidebar
    private var classicSidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack {
                Text("Menu")
                    .font(.title2.bold())
                Spacer()
            }
            .padding()

            Divider()

            // Navigation items
            ForEach(sidebarDestinations, id: \.self) { destination in
                classicSidebarItem(destination)
            }

            Spacer()

            // Style switcher at bottom
            Divider()
            styleToggleView
                .padding()
        }
    }

    // NeoBrutalism sidebar
    private var neoBrutalismSidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack {
                Text("MENU")
                    .font(.title2.weight(.black))
                    .foregroundColor(.primary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(styleManager.neoBackground)
                    .border(Color.primary, width: 2)

                Spacer()
            }
            .padding()

            Rectangle()
                .fill(Color.primary)
                .frame(height: 2)

            // Navigation items (scrollable)
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(sidebarDestinations, id: \.self) { destination in
                        neoBrutalismSidebarItem(destination)
                    }
                }
                .padding()
            }

            // Style switcher at bottom
            Rectangle()
                .fill(Color.primary)
                .frame(height: 2)

            styleToggleView
                .padding()
        }
    }

    private func classicSidebarItem(_ destination: DrawerDestination) -> some View {
        Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                selectedDrawerDestination = destination
            }
        } label: {
            HStack(spacing: 16) {
                Image(systemName: destination.icon)
                    .font(.body)
                    .foregroundColor(selectedDrawerDestination == destination ? .accentColor : .primary)
                    .frame(width: 24)

                Text(destination.displayName)
                    .font(.body)
                    .foregroundColor(selectedDrawerDestination == destination ? .accentColor : .primary)

                Spacer()

                if selectedDrawerDestination == destination {
                    Image(systemName: "checkmark")
                        .font(.body)
                        .foregroundColor(.accentColor)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
            .background(selectedDrawerDestination == destination ? Color.accentColor.opacity(0.1) : Color.clear)
        }
    }

    private func neoBrutalismSidebarItem(_ destination: DrawerDestination) -> some View {
        let isSelected = selectedDrawerDestination == destination

        return Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                selectedDrawerDestination = destination
            }
        } label: {
            HStack(spacing: 12) {
                // Icon with accent background when selected
                Image(systemName: destination.icon)
                    .font(.body.bold())
                    .foregroundColor(isSelected ? styleManager.neoAccentForeground : .primary)
                    .frame(width: 32, height: 32)
                    .background(isSelected
                        ? styleManager.currentNeoColor.theme.main
                        : styleManager.inputBackground)
                    .border(Color.primary, width: 2)

                // Text - inverted when selected
                Text(destination.displayName.uppercased())
                    .font(.body.weight(.black))
                    .foregroundColor(isSelected ? styleManager.neoAccentForeground : .primary)

                Spacer()

                // Checkmark (only when selected)
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.body)
                        .foregroundColor(styleManager.neoAccentForeground)
                }
            }
            .padding(12)
            // Full row accent background when selected
            .background(isSelected
                ? styleManager.currentNeoColor.theme.main
                : Color.clear)
            .border(Color.primary, width: isSelected ? 2 : 0)
        }
    }

    private var styleToggleView: some View {
        HStack(spacing: 0) {
            // Classic button
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                    styleManager.selectedStyle = .classic
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "paintbrush.fill")
                        .font(.caption.bold())
                    Text("CLASSIC")
                        .font(.caption.weight(.black))
                    if styleManager.isClassic {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption.bold())
                    }
                }
                .foregroundColor(styleManager.isClassic ? styleManager.neoAccentForeground : .primary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(styleManager.isClassic ? styleManager.currentNeoColor.theme.main : styleManager.inputBackground)
                .border(Color.primary, width: 2)
            }

            // Neo button
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                    styleManager.selectedStyle = .neoBrutalism
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.grid.2x2.fill")
                        .font(.caption.bold())
                    Text("NEO")
                        .font(.caption.weight(.black))
                    if styleManager.isNeo {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption.bold())
                    }
                }
                .foregroundColor(styleManager.isNeo ? styleManager.neoAccentForeground : .primary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(styleManager.isNeo ? styleManager.currentNeoColor.theme.main : styleManager.inputBackground)
                .border(Color.primary, width: 2)
            }
        }
        .border(Color.primary, width: 2)
    }

    // Detail view selector (for iPad NavigationSplitView - no hamburger needed)
    @ViewBuilder
    private var selectedDetailView: some View {
        switch selectedDrawerDestination {
        case .chat:
            chatContentViewForSidebar
        case .voices:
            voicesContentViewForSidebar
        case .documents:
            documentsContentViewForSidebar
        case .personas:
            personasContentViewForSidebar
        case .models:
            modelsContentViewForSidebar
        case .settings:
            settingsContentViewForSidebar
        }
    }

    // MARK: - Content Views for Sidebar (iPad - NO hamburger)

    @ViewBuilder
    private var chatContentViewForSidebar: some View {
        ChatTabContentWithHamburger(
            llmBackend: llmBackend,
            foundationManager: foundationManager,
            personaManager: personaManager,
            llamaManager: llamaManager,
            activeContext: $activeContext,
            shouldInitializeChat: $shouldInitializeChat,
            onHamburgerTap: nil,  // No hamburger for sidebar mode
            onNavigateToModels: { selectedDrawerDestination = .models },
            onSwitchBackend: { newBackend in llmBackend = newBackend }
        )
        .withNeoBackground()
    }

    @ViewBuilder
    private var voicesContentViewForSidebar: some View {
        if #available(iOS 18.0, *) {
            VoicesTabView(
                ttsEngine: sharedTTS,
                embedInNavigationStack: false,
                onHamburgerTap: nil  // No hamburger for sidebar mode
            )
            .withNeoBackground()
        } else {
            Text("Voices require iOS 18.0+")
        }
    }

    @ViewBuilder
    private var documentsContentViewForSidebar: some View {
        DocumentsTabContentWithHamburger(
            foundationManager: foundationManager,
            selectedAppTab: $selectedTab,
            activeContext: $activeContext,
            shouldInitializeChat: $shouldInitializeChat,
            onHamburgerTap: nil,  // No hamburger for sidebar mode
            onNavigateToChat: { selectedDrawerDestination = .chat }
        )
        .withNeoBackground()
    }

    @ViewBuilder
    private var personasContentViewForSidebar: some View {
        if #available(iOS 26.0, *) {
            PersonaLibraryView(
                activeContext: $activeContext,
                shouldInitializeChat: $shouldInitializeChat,
                onPersonaSelected: {
                    selectedDrawerDestination = .chat
                }
            )
            .withNeoBackground()
        } else {
            Text("Personas require iOS 26.0+")
        }
    }

    @ViewBuilder
    private var settingsContentViewForSidebar: some View {
        SettingsView()
            .environment(\.llmBackend, $llmBackend)
            .environment(\.layoutMode, $layoutMode)
            .environment(\.hamburgerAction, nil)  // No hamburger for sidebar mode
            .withNeoBackground()
    }

    @ViewBuilder
    private var modelsContentViewForSidebar: some View {
        if #available(iOS 18.0, *) {
            ModelDownloadView()
                .environment(\.hamburgerAction, nil)  // No hamburger in sidebar mode
                .withNeoBackground()
        } else {
            Text("Models require iOS 18.0+")
        }
    }

    // MARK: - Tab Layout

    private var tabLayout: some View {
        TabView(selection: $selectedTab) {
            // 1. Chat Tab
            Tab(value: AppTab.chat) {
                if styleManager.isNeo {
                    ZStack {
                        styleManager.neoBackground
                            .ignoresSafeArea()
                        ScrollView {
                            ChatTabContent(
                                llmBackend: llmBackend,
                                foundationManager: foundationManager,
                                personaManager: personaManager,
                                llamaManager: llamaManager,
                                activeContext: $activeContext,
                                shouldInitializeChat: $shouldInitializeChat,
                                onSwitchBackend: { newBackend in llmBackend = newBackend }
                            )
                        }
                    }
                } else {
                    NavigationStack {
                        ChatTabContent(
                            llmBackend: llmBackend,
                            foundationManager: foundationManager,
                            personaManager: personaManager,
                            llamaManager: llamaManager,
                            activeContext: $activeContext,
                            shouldInitializeChat: $shouldInitializeChat,
                            onSwitchBackend: { newBackend in llmBackend = newBackend }
                        )
                    }
                }
            } label: {
                Label("Chat", systemImage: "message.fill")
            }

            // 2. Documents Tab
            Tab(value: AppTab.documents) {
                if styleManager.isNeo {
                    ZStack {
                        styleManager.neoBackground
                            .ignoresSafeArea()
                        DocumentsTabContent(
                            foundationManager: foundationManager,
                            selectedAppTab: $selectedTab,
                            activeContext: $activeContext,
                            shouldInitializeChat: $shouldInitializeChat
                        )
                    }
                } else {
                    NavigationStack {
                        DocumentsTabContent(
                            foundationManager: foundationManager,
                            selectedAppTab: $selectedTab,
                            activeContext: $activeContext,
                            shouldInitializeChat: $shouldInitializeChat
                        )
                    }
                }
            } label: {
                Label("Documents", systemImage: "doc.text.fill")
            }

            // 3. Personas Tab
            Tab(value: AppTab.personas) {
                if #available(iOS 26.0, *) {
                    PersonaLibraryView(
                        activeContext: $activeContext,
                        shouldInitializeChat: $shouldInitializeChat,
                        onPersonaSelected: {
                            selectedTab = .chat
                        }
                    )
                } else {
                    Text("Personas require iOS 26.0+")
                }
            } label: {
                Label("Personas", systemImage: "person.2.fill")
            }

            // 4. Settings Tab
            Tab(value: AppTab.settings) {
                ZStack {
                    if styleManager.isNeo {
                        styleManager.neoBackground
                            .ignoresSafeArea()
                    }
                    SettingsView()
                        .environment(\.llmBackend, $llmBackend)
                        .environment(\.layoutMode, $layoutMode)
                }
            } label: {
                Label("Settings", systemImage: "gearshape.fill")
            }

        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .nbTheme(styleManager.currentNeoColor.theme)
    }

    // MARK: - Shared Content Views

    @ViewBuilder
    private var chatContentView: some View {
        if styleManager.isNeo {
            ZStack {
                styleManager.neoBackground
                    .ignoresSafeArea()
                ScrollView {
                    ChatTabContent(
                        llmBackend: llmBackend,
                        foundationManager: foundationManager,
                        personaManager: personaManager,
                        llamaManager: llamaManager,
                        activeContext: $activeContext,
                        shouldInitializeChat: $shouldInitializeChat,
                        onSwitchBackend: { newBackend in llmBackend = newBackend }
                    )
                }
            }
        } else {
            ChatTabContent(
                llmBackend: llmBackend,
                foundationManager: foundationManager,
                personaManager: personaManager,
                llamaManager: llamaManager,
                activeContext: $activeContext,
                shouldInitializeChat: $shouldInitializeChat,
                onSwitchBackend: { newBackend in llmBackend = newBackend }
            )
        }
    }
    
    @ViewBuilder
    private var chatContentViewForDrawer: some View {
        if styleManager.isNeo {
            ZStack {
                styleManager.neoBackground
                    .ignoresSafeArea()
                ChatTabContentWithHamburger(
                    llmBackend: llmBackend,
                    foundationManager: foundationManager,
                    personaManager: personaManager,
                    llamaManager: llamaManager,
                    activeContext: $activeContext,
                    shouldInitializeChat: $shouldInitializeChat,
                    onHamburgerTap: {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                            isDrawerOpen.toggle()
                        }
                    },
                    onNavigateToModels: { selectedDrawerDestination = .models },
                    onSwitchBackend: { newBackend in llmBackend = newBackend }
                )
            }
        } else {
            ChatTabContentWithHamburger(
                llmBackend: llmBackend,
                foundationManager: foundationManager,
                personaManager: personaManager,
                llamaManager: llamaManager,
                activeContext: $activeContext,
                shouldInitializeChat: $shouldInitializeChat,
                onHamburgerTap: {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                        isDrawerOpen.toggle()
                    }
                },
                onNavigateToModels: { selectedDrawerDestination = .models },
                onSwitchBackend: { newBackend in llmBackend = newBackend }
            )
        }
    }

    @ViewBuilder
    private var voicesContentViewForDrawer: some View {
        if #available(iOS 18.0, *) {
            if styleManager.isNeo {
                ZStack {
                    styleManager.neoBackground
                        .ignoresSafeArea()
                    VoicesTabView(
                        ttsEngine: sharedTTS,
                        embedInNavigationStack: false,
                        onHamburgerTap: {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                isDrawerOpen.toggle()
                            }
                        }
                    )
                }
            } else {
                VoicesTabView(
                    ttsEngine: sharedTTS,
                    embedInNavigationStack: false,
                    onHamburgerTap: {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                            isDrawerOpen.toggle()
                        }
                    }
                )
            }
        } else {
            Text("Voices require iOS 18.0+")
        }
    }

    @ViewBuilder
    private var documentsContentViewForDrawer: some View {
        if styleManager.isNeo {
            ZStack {
                styleManager.neoBackground
                    .ignoresSafeArea()
                DocumentsTabContentWithHamburger(
                    foundationManager: foundationManager,
                    selectedAppTab: $selectedTab,
                    activeContext: $activeContext,
                    shouldInitializeChat: $shouldInitializeChat,
                    onHamburgerTap: {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                            isDrawerOpen.toggle()
                        }
                    },
                    onNavigateToChat: { selectedDrawerDestination = .chat }
                )
            }
        } else {
            DocumentsTabContentWithHamburger(
                foundationManager: foundationManager,
                selectedAppTab: $selectedTab,
                activeContext: $activeContext,
                shouldInitializeChat: $shouldInitializeChat,
                onHamburgerTap: {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                        isDrawerOpen.toggle()
                    }
                },
                onNavigateToChat: { selectedDrawerDestination = .chat }
            )
        }
    }

    @ViewBuilder
    private var documentsContentView: some View {
        if styleManager.isNeo {
            ZStack {
                styleManager.neoBackground
                    .ignoresSafeArea()
                DocumentsTabContent(
                    foundationManager: foundationManager,
                    selectedAppTab: $selectedTab,
                    activeContext: $activeContext,
                    shouldInitializeChat: $shouldInitializeChat
                )
            }
        } else {
            DocumentsTabContent(
                foundationManager: foundationManager,
                selectedAppTab: $selectedTab,
                activeContext: $activeContext,
                shouldInitializeChat: $shouldInitializeChat
            )
        }
    }

    @ViewBuilder
    private var personasContentViewForDrawer: some View {
        if #available(iOS 26.0, *) {
            if styleManager.isNeo {
                ZStack {
                    styleManager.neoBackground
                        .ignoresSafeArea()
                    PersonaLibraryView(
                        activeContext: $activeContext,
                        shouldInitializeChat: $shouldInitializeChat,
                        onHamburgerTap: {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                isDrawerOpen.toggle()
                            }
                        },
                        onPersonaSelected: {
                            selectedDrawerDestination = .chat
                        }
                    )
                }
            } else {
                PersonaLibraryView(
                    activeContext: $activeContext,
                    shouldInitializeChat: $shouldInitializeChat,
                    onHamburgerTap: {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                            isDrawerOpen.toggle()
                        }
                    },
                    onPersonaSelected: {
                        selectedDrawerDestination = .chat
                    }
                )
            }
        } else {
            Text("Personas require iOS 26.0+")
        }
    }

    @ViewBuilder
    private var settingsContentViewForDrawer: some View {
        ZStack {
            if styleManager.isNeo {
                styleManager.neoBackground
                    .ignoresSafeArea()
            }
            SettingsView()
                .environment(\.llmBackend, $llmBackend)
                .environment(\.layoutMode, $layoutMode)
                .environment(\.hamburgerAction, {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                        isDrawerOpen.toggle()
                    }
                })
        }
    }

    @ViewBuilder
    private var modelsContentViewForDrawer: some View {
        if #available(iOS 18.0, *) {
            ZStack {
                if styleManager.isNeo {
                    styleManager.neoBackground
                        .ignoresSafeArea()
                }
                ModelDownloadView()
                    .environment(\.hamburgerAction, {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                            isDrawerOpen.toggle()
                        }
                    })
            }
        } else {
            Text("Models require iOS 18.0+")
        }
    }

    @ViewBuilder
    private var settingsContentView: some View {
        ZStack {
            if styleManager.isNeo {
                styleManager.neoBackground
                    .ignoresSafeArea()
            }
            SettingsView()
                .environment(\.llmBackend, $llmBackend)
                .environment(\.layoutMode, $layoutMode)
        }
    }

    // MARK: - Dynamic Default Context

    /// Update default context based on whether database has documents
    /// - If no documents: use .assistant (plain chat)
    /// - If has documents: use .global (search all documents)
    private func updateDefaultContextBasedOnDocuments() async {
        guard !hasCheckedDocuments else { return }
        hasCheckedDocuments = true

        // Only check if we're still on the default .assistant context
        guard case .assistant = activeContext else { return }

        do {
            if #available(iOS 26.0, *) {
                let stats = try await RAGManager.shared.getStats()
                if stats.documentCount > 0 {
                    print("📚 [App] Found \(stats.documentCount) documents, switching to 'All Documents' mode")
                    activeContext = .global
                    shouldInitializeChat = true
                } else {
                    print("📭 [App] No documents found, staying in 'AI Assistant' mode")
                }
            }
        } catch {
            print("⚠️ [App] Failed to check document count: \(error)")
            // Stay with .assistant on error
        }
    }
}

// Wrapper for Chat - uses unified view for both providers
struct ChatTabContent: View {
    let llmBackend: LLMBackendType
    @Bindable var foundationManager: FoundationLLMManager
    @Bindable var personaManager: PersonaLLMManager
    @Bindable var llamaManager: LlamaLLMManager
    @Binding var activeContext: ChatContext
    @Binding var shouldInitializeChat: Bool

    /// Check if we're in persona mode (selected from Personas tab)
    private var isPersonaMode: Bool {
        if case .persona = activeContext { return true }
        return false
    }

    // Navigation callback for "Go to Models" button
    var onNavigateToModels: (() -> Void)? = nil
    // Callback for switching backend from banner
    var onSwitchBackend: ((LLMBackendType) -> Void)? = nil

    var body: some View {
        Group {
            if isPersonaMode {
                // Persona mode - use PersonaLLMManager (which internally uses selected backend)
                UnifiedChatView(
                    llmManager: personaManager,
                    activeContext: $activeContext,
                    shouldInitializeChat: $shouldInitializeChat,
                    onSwitchBackend: onSwitchBackend
                )
            } else {
                // Regular chat - use selected backend
                switch llmBackend {
                case .foundation:
                    UnifiedChatView(
                        llmManager: foundationManager,
                        activeContext: $activeContext,
                        shouldInitializeChat: $shouldInitializeChat,
                        onSwitchBackend: onSwitchBackend
                    )
                case .llamaCpp:
                    UnifiedChatView(
                        llmManager: llamaManager,
                        activeContext: $activeContext,
                        shouldInitializeChat: $shouldInitializeChat,
                        onNavigateToModels: onNavigateToModels,
                        onSwitchBackend: onSwitchBackend
                    )
                }
            }
        }
    }
}

// Wrapper for Documents with hamburger support
struct DocumentsTabContentWithHamburger: View {
    @Bindable var foundationManager: FoundationLLMManager
    @Binding var selectedAppTab: AppTab
    @Binding var activeContext: ChatContext
    @Binding var shouldInitializeChat: Bool
    var onHamburgerTap: (() -> Void)? = nil
    var onNavigateToChat: (() -> Void)? = nil

    var body: some View {
        if #available(iOS 26.0, *) {
            // RAGView uses FoundationLLMManager for document summarization
            RAGView(
                llmManager: foundationManager,
                selectedAppTab: $selectedAppTab,
                activeContext: $activeContext,
                shouldInitializeChat: $shouldInitializeChat,
                onHamburgerTap: onHamburgerTap,
                onNavigateToChat: onNavigateToChat
            )
        } else {
            Text("Documents require iOS 26.0+")
        }
    }
}

// Wrapper for RAG/Documents
struct DocumentsTabContent: View {
    @Bindable var foundationManager: FoundationLLMManager
    @Binding var selectedAppTab: AppTab
    @Binding var activeContext: ChatContext
    @Binding var shouldInitializeChat: Bool

    var body: some View {
        if #available(iOS 26.0, *) {
            // RAGView uses FoundationLLMManager for document summarization
            RAGView(
                llmManager: foundationManager,
                selectedAppTab: $selectedAppTab,
                activeContext: $activeContext,
                shouldInitializeChat: $shouldInitializeChat
            )
        } else {
            Text("Documents require iOS 26.0+")
        }
    }
}

// Wrapper for Chat with hamburger support
struct ChatTabContentWithHamburger: View {
    let llmBackend: LLMBackendType
    @Bindable var foundationManager: FoundationLLMManager
    @Bindable var personaManager: PersonaLLMManager
    @Bindable var llamaManager: LlamaLLMManager
    @Binding var activeContext: ChatContext
    @Binding var shouldInitializeChat: Bool
    var onHamburgerTap: (() -> Void)? = nil
    var onNavigateToModels: (() -> Void)? = nil
    var onSwitchBackend: ((LLMBackendType) -> Void)? = nil

    /// Check if we're in persona mode (selected from Personas tab)
    private var isPersonaMode: Bool {
        if case .persona = activeContext { return true }
        return false
    }

    var body: some View {
        Group {
            if isPersonaMode {
                // Persona mode - use PersonaLLMManager (which internally uses selected backend)
                UnifiedChatView(
                    llmManager: personaManager,
                    activeContext: $activeContext,
                    shouldInitializeChat: $shouldInitializeChat,
                    onHamburgerTap: onHamburgerTap,
                    onSwitchBackend: onSwitchBackend
                )
            } else {
                // Regular chat - use selected backend
                switch llmBackend {
                case .foundation:
                    UnifiedChatView(
                        llmManager: foundationManager,
                        activeContext: $activeContext,
                        shouldInitializeChat: $shouldInitializeChat,
                        onHamburgerTap: onHamburgerTap,
                        onSwitchBackend: onSwitchBackend
                    )
                case .llamaCpp:
                    UnifiedChatView(
                        llmManager: llamaManager,
                        activeContext: $activeContext,
                        shouldInitializeChat: $shouldInitializeChat,
                        onHamburgerTap: onHamburgerTap,
                        onNavigateToModels: onNavigateToModels,
                        onSwitchBackend: onSwitchBackend
                    )
                }
            }
        }
    }
}

// MARK: - TTS Initialization Overlay

/// Full-screen overlay shown when TTS is initializing (first voice feature access)
struct TTSInitOverlay: View {
    let progress: Double
    let status: String

    var body: some View {
        ZStack {
            // Full-screen semi-transparent background
            Color.black.opacity(0.6)
                .ignoresSafeArea()

            // Centered card
            VStack(spacing: 20) {
                Image(systemName: "waveform.circle")
                    .font(.system(size: 50))
                    .foregroundColor(.blue)

                Text("Initializing Voice")
                    .font(.headline)

                Text(status)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)

                ProgressView(value: progress, total: 1.0)
                    .frame(width: 180)

                Text("This only happens once per session")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(32)
            .background(Color(UIColor.systemBackground))
            .cornerRadius(16)
            .shadow(radius: 10)
        }
        .transition(.opacity)
        .animation(.easeInOut(duration: 0.2), value: progress > 0)
    }
}
