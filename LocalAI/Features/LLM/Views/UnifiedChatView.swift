//
//  UnifiedChatView.swift
//  Unified chat interface for LLM providers
//
//  Works with any LLMProviding implementation
//

import SwiftUI
import NeoBrutalism

@available(iOS 26.0, *)
struct UnifiedChatView<Manager>: View where Manager: LLMProvidingWithRAG & Observable {
    var llmManager: Manager
    @Binding var activeContext: ChatContext
    @Binding var shouldInitializeChat: Bool

    @State private var inputText: String = ""
    @State private var isProcessing: Bool = false
    @State private var toastMessage: String?
    @State private var toastDismissTask: Task<Void, Never>?
    @State private var showContextPanel: Bool = false
    @State private var showClearConfirmation: Bool = false
    @StateObject private var voiceConvManager: VoiceConversationManager
    @FocusState private var isInputFocused: Bool
    @EnvironmentObject var styleManager: StyleManager
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @AppStorage("chat_welcome_banner_dismissed") private var chatBannerDismissed: Bool = false

    var onHamburgerTap: (() -> Void)? = nil     // for neobrutalism mode in drawer layout, ui is getting more complicated
    var onNavigateToModels: (() -> Void)? = nil  // for navigating to Models tab from banner
    var onSwitchBackend: ((LLMBackendType) -> Void)? = nil  // for switching LLM backend from banner

    init(llmManager: Manager, activeContext: Binding<ChatContext>, shouldInitializeChat: Binding<Bool>, onHamburgerTap: (() -> Void)? = nil, onNavigateToModels: (() -> Void)? = nil, onSwitchBackend: ((LLMBackendType) -> Void)? = nil) {
        self.llmManager = llmManager
        self._activeContext = activeContext
        self._shouldInitializeChat = shouldInitializeChat
        self.onHamburgerTap = onHamburgerTap
        self.onNavigateToModels = onNavigateToModels
        self.onSwitchBackend = onSwitchBackend

        // Initialize voice conversation manager
        self._voiceConvManager = StateObject(wrappedValue: VoiceConversationManager(
            llmProvider: llmManager
        ))

        print("🆕 [UnifiedChatView] init called with context: \(activeContext.wrappedValue.displayName)")
    }

    var body: some View {
        if styleManager.isNeo {
            neoBrutalismLayout
        } else {
            classicLayout
        }
    }

    // MARK: - NeoBrutalism Layout

    private var neoBrutalismLayout: some View {
        VStack(spacing: 0) {
            // Header fixed at top
            neoBrutalismHeader

            // Scrollable content with auto-scroll
            ScrollViewReader { proxy in
                ScrollView {
                    mainContent

                    // Bottom anchor for auto-scrolling
                    Color.clear
                        .frame(height: 1)
                        .id("neo-conversation-bottom")
                }
                .onChange(of: llmManager.conversationHistory.count) { _, _ in
                    withAnimation {
                        proxy.scrollTo("neo-conversation-bottom", anchor: .bottom)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Input fixed at bottom
            VoiceInputAreaView(
                inputText: $inputText,
                isProcessing: isProcessing,
                isAvailable: llmManager.isAvailable,
                voiceConvManager: voiceConvManager,
                sendAction: sendMessage,
                voiceAction: toggleVoiceConversation,
                isInputFocused: $isInputFocused
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .top) {
            if let toastMessage {
                ContextResetToast(message: toastMessage)
                    .padding(.top, 12)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .animation(.spring(response: 0.35, dampingFraction: 0.9), value: toastMessage)
            }
        }
        .onAppear(perform: setupView)
        .onChange(of: shouldInitializeChat, initial: false) { _, newValue in
            handleChatInitialization(newValue)
        }
        .onChange(of: activeContext) { oldContext, newContext in
            // Reset chat when context changes (e.g., switching from one document to another)
            print("💬 [UnifiedChatView] Context changed from \(oldContext.displayName) to \(newContext.displayName), resetting chat")
            llmManager.initializeSessionWithRAG(
                ragManager: RAGManager.shared,
                context: newContext
            )
        }
        .onChange(of: isProcessing) { oldValue, newValue in
            // Auto-focus input after assistant response (iPad only)
            if oldValue == true && newValue == false && horizontalSizeClass == .regular {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    isInputFocused = true
                }
            }
        }
        .onChange(of: inputText) { _, newValue in
            // Dismiss chat banner forever once user starts typing
            if !newValue.isEmpty && !chatBannerDismissed {
                chatBannerDismissed = true
            }
        }
        .onChange(of: voiceConvManager.isActive) { _, isActive in
            // Dismiss chat banner forever once user uses voice
            if isActive && !chatBannerDismissed {
                chatBannerDismissed = true
            }
        }
        .onDisappear(perform: cleanup)
        .nbDialog(isPresented: $showClearConfirmation) {
            neoClearConfirmationContent
        }
    }

    // MARK: - Classic Layout

    private var classicLayout: some View {
        VStack(spacing: 0) {
            mainContent
            Divider()
            VoiceInputAreaView(
                inputText: $inputText,
                isProcessing: isProcessing,
                isAvailable: llmManager.isAvailable,
                voiceConvManager: voiceConvManager,
                sendAction: sendMessage,
                voiceAction: toggleVoiceConversation,
                isInputFocused: $isInputFocused
            )
        }
        .toolbar {
            // Only show clear button on iPad (no hamburger)
            if onHamburgerTap == nil {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        showClearConfirmation = true
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.glass)
                    .disabled(!llmManager.isAvailable || isProcessing || llmManager.conversationHistory.isEmpty)
                }
            }

            ToolbarItem(placement: .principal) {
                VStack(spacing: 2) {
                    Text("Chat with \(activeContext.displayName)")
                        .font(.headline)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)

                    // Show provider badge
                    if let providerName = providerDisplayName {
                        Text(providerName)
                            .font(.caption2)
                            .foregroundColor(providerColor)
                    }
                }
            }

            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    showContextPanel = true
                } label: {
                    Image(systemName: "info.circle")
                }
                .buttonStyle(.glass)
                .popover(isPresented: $showContextPanel, arrowEdge: .top) {
                    classicContextPanelContent
                        .frame(width: 260)
                        .presentationDetents([.fraction(0.35)])
                        .presentationDragIndicator(.visible)
                }
            }
        }
        .alert("Clear Chat", isPresented: $showClearConfirmation) {
            Button("Cancel", role: .cancel) { }
            Button("Clear", role: .destructive) {
                clearChat()
            }
        } message: {
            Text("This will delete all messages in this conversation. This action cannot be undone.")
        }
        .overlay {
            if let toastMessage {
                VStack {
                    ContextResetToast(message: toastMessage)
                        .padding(.top, 12)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .animation(.spring(response: 0.35, dampingFraction: 0.9), value: toastMessage)
                    Spacer()
                }
            }
        }
        .onAppear(perform: setupView)
        .onChange(of: shouldInitializeChat, initial: false) { _, newValue in
            handleChatInitialization(newValue)
        }
        .onChange(of: activeContext) { oldContext, newContext in
            // Reset chat when context changes (e.g., switching from one document to another)
            print("💬 [UnifiedChatView] Context changed from \(oldContext.displayName) to \(newContext.displayName), resetting chat")
            llmManager.initializeSessionWithRAG(
                ragManager: RAGManager.shared,
                context: newContext
            )
        }
        .onChange(of: isProcessing) { oldValue, newValue in
            // Auto-focus input after assistant response (iPad only)
            if oldValue == true && newValue == false && horizontalSizeClass == .regular {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    isInputFocused = true
                }
            }
        }
        .onChange(of: inputText) { _, newValue in
            // Dismiss chat banner forever once user starts typing
            if !newValue.isEmpty && !chatBannerDismissed {
                chatBannerDismissed = true
            }
        }
        .onChange(of: voiceConvManager.isActive) { _, isActive in
            // Dismiss chat banner forever once user uses voice
            if isActive && !chatBannerDismissed {
                chatBannerDismissed = true
            }
        }
        .onDisappear(perform: cleanup)
    }

    // MARK: - Shared Content

    /// Determine backend type from the manager type for proper error messages
    private var detectedBackendType: LLMBackendType {
        if llmManager is LlamaLLMManager {
            return .llamaCpp
        } else {
            // Foundation or PersonaLLMManager (which uses Foundation internally by default)
            return .foundation
        }
    }

    private var mainContent: some View {
        VStack(spacing: 0) {
            // Availability banner
            if !llmManager.isAvailable {
                UnavailableBanner(
                    errorMessage: llmManager.errorMessage,
                    backendType: detectedBackendType,
                    onGoToModels: onNavigateToModels,
                    onDownloadRecommended: detectedBackendType == .llamaCpp ? {} : nil,  // Non-nil enables download button
                    onSwitchToLocalModels: detectedBackendType == .foundation ? {
                        // Switch to Local Models backend and navigate to Models tab
                        print("🔀 [UnifiedChatView] onSwitchToLocalModels called, switching to llamaCpp")
                        onSwitchBackend?(.llamaCpp)
                        onNavigateToModels?()
                    } : nil,
                    onStatusBecameAvailable: detectedBackendType == .foundation ? {
                        // Re-check availability when Apple Intelligence becomes ready
                        llmManager.checkAvailability()
                    } : nil
                )
            }

            // Empty state: show feature banner only on first use, hide forever once user interacts
            if !chatBannerDismissed && llmManager.conversationHistory.isEmpty && llmManager.isAvailable {
                chatEmptyStateBanner
            }

            // Conversation history
            ConversationHistoryView(
                messages: llmManager.conversationHistory,
                isProcessing: isProcessing,
                voiceConvManager: voiceConvManager
            )

            // Spacer for NeoBrutalism mode
            if styleManager.isNeo {
                Spacer(minLength: 100)
            }
        }
    }

    /// Empty state banner shown before first message - uses voice_conv banner (chat-specific)
    private var chatEmptyStateBanner: some View {
        let banner = FeatureBanner.banner(for: "voice_conv")
        return VStack(spacing: 20) {
            Spacer()

            // Voice conversation banner image
            Image(banner.imageName)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(maxWidth: 200, maxHeight: 200)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .shadow(color: .black.opacity(0.1), radius: 8, x: 0, y: 4)

            // Voice conversation text
            Text(banner.text)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var neoBrutalismHeader: some View {
        HStack(alignment: .center) {
            // Hamburger (smartphone) or Reset Button (iPad)
            if let onHamburgerTap {
                // Smartphone - show hamburger only (reset is in context panel)
                // .glass style works in custom headers (not toolbars)
                NeoHamburgerButton(action: onHamburgerTap)
                    .buttonStyle(.glass)
            } else {
                // iPad - show clear button
                Button {
                    showClearConfirmation = true
                } label: {
                    Image(systemName: "trash")
                        .neoToolbarStyle()
                }
                .buttonStyle(.glass)
                .disabled(!llmManager.isAvailable || isProcessing || llmManager.conversationHistory.isEmpty)
                .opacity((!llmManager.isAvailable || isProcessing || llmManager.conversationHistory.isEmpty) ? 0.5 : 1.0)
            }

            Spacer()

            Text(activeContext.displayName.uppercased())
                .font(.headline.weight(.black))
                .padding(.horizontal)
                .padding(.vertical, 4)
                .background(Color.primary)
                .foregroundColor(styleManager.neoBackground)

            Spacer()

            // Context Info Button (replaces usage ring)
            Button {
                showContextPanel = true
            } label: {
                Image(systemName: "info.circle")
                    .neoToolbarStyle()
            }
            .buttonStyle(.glass)
            .popover(isPresented: $showContextPanel, arrowEdge: .top) {
                neoContextPanelContent
                    .frame(width: 280)
                    .background(styleManager.neoBackground)
                    .presentationDetents([.fraction(0.35)])
                    .presentationDragIndicator(.visible)
                    .presentationBackground(styleManager.neoBackground)
            }
        }
        .padding()
        .background(styleManager.inputBackground)
        .overlay(Rectangle().frame(height: 2).foregroundColor(.primary), alignment: .bottom)
    }

    // MARK: - Provider Detection

    private var providerDisplayName: String? {
        if llmManager is FoundationLLMManager {
            return "Apple Intelligence"
        } else if llmManager is PersonaLLMManager {
            return "Persona"
        }
        // TODO: Add LlamaLLMManager detection when created
        return nil
    }

    private var providerColor: Color {
        if llmManager is PersonaLLMManager {
            return .green
        }
        return .blue
    }

    // MARK: - Actions

    private func sendMessage() {
        guard !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }

        let message = inputText
        inputText = ""
        isProcessing = true
        hideKeyboard()

        Task {
            do {
                let (text, sources) = try await llmManager.respond(to: message)

                // Split into paragraphs and add each as a separate message
                let paragraphs = splitIntoParagraphs(text)

                for (index, paragraph) in paragraphs.enumerated() {
                    // Attach sources only to the last paragraph
                    let src = (index == paragraphs.count - 1) ? sources : nil
                    try llmManager.appendAssistantMessage(paragraph, sources: src)

                    // Small delay between bubbles for visual effect
                    if index < paragraphs.count - 1 {
                        try? await Task.sleep(for: .milliseconds(200))
                    }
                }
            } catch {
                print("❌ [UnifiedChatView] Error: \(error)")
            }
            await MainActor.run {
                isProcessing = false
            }
        }
    }

    /// Split text into paragraphs, filtering empty ones
    private func splitIntoParagraphs(_ text: String) -> [String] {
        let allowed = CharacterSet.alphanumerics
        return text.components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0.unicodeScalars.contains { allowed.contains($0) } }
    }

    private func toggleVoiceConversation() {
        Task {
            if voiceConvManager.isActive {
                await voiceConvManager.stopVoiceConversation()
            } else {
                hideKeyboard()
                await voiceConvManager.startVoiceConversation()
            }
        }
    }

    private func setupView() {
        print("🔧 [UnifiedChatView] setupView called, context: \(activeContext.displayName), historyCount: \(llmManager.conversationHistory.count), shouldInit: \(shouldInitializeChat)")

        // Initialize when explicitly requested OR when conversation is empty
        if llmManager.isAvailable && (shouldInitializeChat || llmManager.conversationHistory.isEmpty) {
            print("💬 [UnifiedChatView] Initializing session from setupView")
            llmManager.initializeSessionWithRAG(
                ragManager: RAGManager.shared,
                context: activeContext
            )
            shouldInitializeChat = false
        }

        // Auto-focus input field when chat tab appears (both iPhone and iPad)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            isInputFocused = true
        }

        // Setup voice conversation callbacks
        voiceConvManager.onUserMessageFinalized = { message in
            print("📝 [UnifiedChatView] User voice message finalized: \"\(message)\"")
            // Grammar coach: check what was just said, show the fix if there is one.
            Task { @MainActor in
                if let correction = await GrammarCoach.shared.check(message) {
                    self.showToast("Grammar: \(correction.corrected)")
                }
            }
        }

        voiceConvManager.onAssistantResponseComplete = { _ in
            // Log if needed
        }

        voiceConvManager.onError = { error in
            print("❌ [UnifiedChatView] Voice conversation error: \(error)")
        }

        // Setup context reset callback - use Task to avoid mutability issues
        Task { @MainActor in
            llmManager.onContextReset = { message in
                Task { @MainActor in
                    self.showToast(message)
                }
            }
        }
    }

    private func handleChatInitialization(_ newValue: Bool) {
        print("🔄 [UnifiedChatView] handleChatInitialization called, newValue: \(newValue)")
        if newValue {
            print("💬 [UnifiedChatView] Initializing chat with context: \(activeContext.displayName)")
            llmManager.initializeSessionWithRAG(
                ragManager: RAGManager.shared,
                context: activeContext
            )
            shouldInitializeChat = false
        }
    }

    private func cleanup() {
        hideKeyboard()

        Task {
            await voiceConvManager.stopVoiceConversation()
        }

        toastDismissTask?.cancel()
        toastDismissTask = nil
        toastMessage = nil

        // Clear context reset callback - use Task to avoid mutability issues
        Task { @MainActor in
            llmManager.onContextReset = nil
        }
    }

    private func showToast(_ message: String) {
        toastDismissTask?.cancel()
        toastMessage = message

        toastDismissTask = Task {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                toastMessage = nil
            }
        }
    }

    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                       to: nil, from: nil, for: nil)
    }

    private func clearChat() {
        llmManager.resetConversation()
        showContextPanel = false
    }

    // MARK: - Context Panel Content

    private var contextTypeBadge: String {
        switch activeContext {
        case .assistant: return "AI"
        case .global: return "DOCUMENTS"
        case .document: return "DOCUMENT"
        case .folder: return "FOLDER"
        case .persona: return "PERSONA"
        }
    }

    private var contextDetails: (title: String, subtitle: String?) {
        switch activeContext {
        case .assistant:
            return ("AI Assistant", "General conversation")
        case .global:
            return ("All Documents", "Search across all indexed content")
        case .document(_, let title, let summary):
            return (title ?? "Document", summary)
        case .folder(_, let name, let summary):
            return (name, summary)
        case .persona(_, let name, let bio):
            return (name, bio)
        }
    }

    private var estimatedTokens: Int {
        Int(llmManager.contextUsagePercent * 4096) // Approximate based on context window
    }

    @ViewBuilder
    private var neoContextPanelContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Context Type Badge
            Text(contextTypeBadge)
                .font(.caption.weight(.black))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(styleManager.currentNeoColor.theme.main)
                .foregroundColor(styleManager.neoAccentForeground)
                .border(Color.primary, width: 1)

            // Context Details
            VStack(alignment: .leading, spacing: 4) {
                Text(contextDetails.title)
                    .font(.body.weight(.bold))
                if let subtitle = contextDetails.subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                }
            }

            // Context Usage
            VStack(alignment: .leading, spacing: 8) {
                // Progress bar
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Rectangle()
                            .fill(Color.gray.opacity(0.2))
                            .frame(height: 10)

                        Rectangle()
                            .fill(usageColor)
                            .frame(width: geometry.size.width * llmManager.contextUsagePercent, height: 10)
                    }
                    .border(Color.primary, width: 1)
                }
                .frame(height: 10)

                HStack {
                    Text("\(Int(llmManager.contextUsagePercent * 100))%")
                        .font(.caption.weight(.bold))
                    Spacer()
                    Text("~\(estimatedTokens) tokens")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            // Clear button
            Button {
                showContextPanel = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    showClearConfirmation = true
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "trash")
                        .font(.caption)
                    Text("CLEAR CHAT")
                        .font(.caption.weight(.black))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            .buttonStyle(.neoBrutalism(variant: .reverse))
            .disabled(!llmManager.isAvailable || llmManager.conversationHistory.isEmpty)
            .opacity((!llmManager.isAvailable || llmManager.conversationHistory.isEmpty) ? 0.5 : 1.0)

            // Compress button (only show when enough messages)
            if llmManager.conversationHistory.count >= 5 {
                Button {
                    Task {
                        try? await llmManager.compactContext()
                    }
                    showContextPanel = false
                } label: {
                    HStack(spacing: 6) {
                        if llmManager.isCompacting {
                            ProgressView()
                                .scaleEffect(0.7)
                        } else {
                            Image(systemName: "arrow.trianglehead.2.clockwise")
                                .font(.caption)
                        }
                        Text(llmManager.isCompacting ? "COMPRESSING..." : "COMPRESS CHAT")
                            .font(.caption.weight(.black))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
                .buttonStyle(.neoBrutalism(type: .neutral))
                .disabled(llmManager.isCompacting)
                .opacity(llmManager.isCompacting ? 0.7 : 1.0)
            }
        }
        .padding(16)
    }

    private var usageColor: Color {
        let percent = llmManager.contextUsagePercent
        if percent < 0.6 { return .green }
        if percent < 0.8 { return .blue }
        if percent < 0.9 { return .orange }
        return .red
    }

    @ViewBuilder
    private var classicContextPanelContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Context Type Badge
            Text(contextTypeBadge)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(usageColor.opacity(0.2))
                .foregroundColor(usageColor)
                .clipShape(Capsule())

            // Context Details
            VStack(alignment: .leading, spacing: 4) {
                Text(contextDetails.title)
                    .font(.body.weight(.semibold))
                if let subtitle = contextDetails.subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                }
            }

            // Context Usage
            VStack(alignment: .leading, spacing: 6) {
                ProgressView(value: llmManager.contextUsagePercent)
                    .tint(usageColor)

                HStack {
                    Text("\(Int(llmManager.contextUsagePercent * 100))%")
                        .font(.caption.weight(.medium))
                    Spacer()
                    Text("~\(estimatedTokens) tokens")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            // Clear button
            Button {
                showContextPanel = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    showClearConfirmation = true
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "trash")
                        .font(.subheadline)
                    Text("Clear Chat")
                        .font(.subheadline)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(.red)
            .controlSize(.large)
            .disabled(!llmManager.isAvailable || llmManager.conversationHistory.isEmpty)

            // Compress button (only show when enough messages)
            if llmManager.conversationHistory.count >= 5 {
                Button {
                    Task {
                        try? await llmManager.compactContext()
                    }
                    showContextPanel = false
                } label: {
                    HStack(spacing: 6) {
                        if llmManager.isCompacting {
                            ProgressView()
                                .scaleEffect(0.7)
                        } else {
                            Image(systemName: "arrow.trianglehead.2.clockwise")
                                .font(.subheadline)
                        }
                        Text(llmManager.isCompacting ? "Compressing..." : "Compress Chat")
                            .font(.subheadline)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(.orange)
                .controlSize(.large)
                .disabled(llmManager.isCompacting)
            }
        }
        .padding(16)
    }

    @ViewBuilder
    private var neoClearConfirmationContent: some View {
        VStack(spacing: 0) {
            NBDialogHeader {
                NBDialogTitle("Clear Chat")
                NBDialogDescription("This will delete all messages in this conversation. This action cannot be undone.")
            }
            NBDialogFooter {
                Button("Cancel") {
                    showClearConfirmation = false
                }
                .buttonStyle(.neoBrutalism(type: .neutral))

                Button("Clear") {
                    clearChat()
                    showClearConfirmation = false
                }
                .buttonStyle(.neoBrutalism(variant: .reverse))
            }
        }
    }
}



