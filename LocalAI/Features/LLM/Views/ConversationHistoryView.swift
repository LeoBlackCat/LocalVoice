//
//  ConversationHistoryView.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI
import NeoBrutalism

// MARK: - Conversation History View

@available(iOS 26.0, *)
struct ConversationHistoryView: View {
    let messages: [ConversationMessage]
    let isProcessing: Bool
    @ObservedObject var voiceConvManager: VoiceConversationManager
    @ObservedObject var ttsSettings = TTSSettings.shared
    @EnvironmentObject var styleManager: StyleManager
    @State private var selectedPDF: (path: String, page: Int)?

    var body: some View {
        // Conversation Content
        Group {
            if styleManager.isNeo {
                 // Direct content for Neo-Brutalism (parent handles scroll)
                 contentStack(proxy: nil)
                     .background(styleManager.neoBackground)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        contentStack(proxy: proxy)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .background(themeBackground)
                }
            }
        }
        .sheet(item: Binding(
            get: { selectedPDF.map { PDFViewerItem(path: $0.path, page: $0.page) } },
            set: { selectedPDF = $0.map { ($0.path, $0.page) } }
        )) { item in
            PDFViewerFromCitationSheet(pdfPath: item.path, initialPage: item.page)
        }
    }
    
    private var themeBackground: some View {
        Group {
            switch ttsSettings.visualTheme {
            case .terminal:
                Color.black
            case .editorial, .minimal:
                Color(uiColor: .systemBackground)
            }
        }
        .ignoresSafeArea()
    }
    
    @ViewBuilder
    private func contentStack(proxy: ScrollViewProxy?) -> some View {
        LazyVStack(spacing: styleManager.isNeo ? 32 : 24) {
            if !messages.isEmpty {
                ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
                    if message.role != .system {
                        let isLastMessage = index == messages.count - 1
                        let isNextUser = index + 1 < messages.count && messages[index + 1].role == .user
                        let showActions = message.role == .assistant && (isLastMessage || isNextUser)
                        
                        // Gather content for the whole assistant block if showing actions
                        let actionContent = showActions ? getAssistantGroupContent(endingAt: index) : ""

                        // Check if this is a consecutive assistant message (skip system messages)
                        let previousNonSystemIndex = (0..<index).reversed().first { messages[$0].role != .system }
                        let isConsecutiveAssistant = message.role == .assistant &&
                            previousNonSystemIndex != nil &&
                            messages[previousNonSystemIndex!].role == .assistant

                        ThemedMessageRow(
                            message: message,
                            voiceConvManager: voiceConvManager,
                            isLast: isLastMessage,
                            showActions: showActions,
                            actionContent: actionContent,
                            theme: ttsSettings.visualTheme,
                            onTapSource: { path, page in
                                selectedPDF = (path, page)
                            },
                            isConsecutiveAssistant: isConsecutiveAssistant
                        )
                        .id(message.id)
                    }
                }
            }

            // Active Listening State
            if voiceConvManager.isActive && voiceConvManager.state == .listening &&
               (!messages.isEmpty || !voiceConvManager.volatileTranscript.isEmpty || !voiceConvManager.finalizedTranscript.isEmpty) {
                ListeningIndicator(
                    text: determineListeningText(),
                    theme: ttsSettings.visualTheme
                )
                .id("volatile-transcript")
            }

            // Thinking State
            if isProcessing || voiceConvManager.state == .thinking {
                ThinkingIndicator(theme: ttsSettings.visualTheme)
            }

            Color.clear
                .frame(height: 1)
                .id("conversation-bottom")
        }
        .padding(.vertical)
        .padding(.horizontal, ttsSettings.visualTheme == .terminal ? 8 : 16)
        .onTapGesture {
            hideKeyboard()
        }
        .onChange(of: messages.count) { _ in
            if let proxy = proxy { withAnimation { scrollToLatest(in: proxy) } }
        }
        .onChange(of: voiceConvManager.volatileTranscript) { _, newValue in
            guard !newValue.isEmpty, let proxy = proxy else { return }
            withAnimation { proxy.scrollTo("volatile-transcript", anchor: .bottom) }
        }
        .onChange(of: voiceConvManager.fullAssistantText) { _ in
            if let proxy = proxy { withAnimation { scrollToLatest(in: proxy) } }
        }
        .onChange(of: voiceConvManager.state) { _, newState in
            if newState == .listening, let proxy = proxy {
                withAnimation { proxy.scrollTo("volatile-transcript", anchor: .bottom) }
            }
        }
    }
    
    struct PDFViewerItem: Identifiable {
        let id = UUID()
        let path: String
        let page: Int
    }
    
    private var emptyStateFont: Font {
        if styleManager.isNeo {
            return .system(.title, weight: .black)
        }
        switch ttsSettings.visualTheme {
        case .editorial: return .system(.title, design: .serif)
        case .terminal: return .system(.title, design: .monospaced)
        case .minimal: return .title
        }
    }

    private var emptyStateColor: Color {
        if styleManager.isNeo {
            return .primary
        }
        switch ttsSettings.visualTheme {
        case .terminal: return .green
        case .minimal, .editorial: return .secondary
        }
    }

    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                       to: nil, from: nil, for: nil)
    }

    private func determineListeningText() -> String {
        var combined = ""
        if !voiceConvManager.finalizedTranscript.isEmpty {
            combined = voiceConvManager.finalizedTranscript
        }
        if !voiceConvManager.volatileTranscript.isEmpty {
            if !combined.isEmpty { combined += " " }
            combined += voiceConvManager.volatileTranscript
        }
        return combined.isEmpty ? "Listening..." : combined
    }
    
    private func getAssistantGroupContent(endingAt index: Int) -> String {
        var contentParts: [String] = []
        var currentIndex = index
        
        while currentIndex >= 0 {
            let msg = messages[currentIndex]
            if msg.role == .assistant {
                contentParts.append(msg.content)
            } else {
                break
            }
            currentIndex -= 1
        }
        
        return contentParts.reversed().joined(separator: "\n\n")
    }
    
    private func scrollToLatest(in proxy: ScrollViewProxy) {
        proxy.scrollTo("conversation-bottom", anchor: .bottom)
    }
}
