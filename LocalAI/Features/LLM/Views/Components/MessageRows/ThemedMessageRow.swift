//
//  ThemedMessageRow.swift
//  LocalVoice
//
//  Created by Leo on 1/10/26.
//

import SwiftUI

@available(iOS 26.0, *)
struct ThemedMessageRow: View {
    let message: ConversationMessage
    @ObservedObject var voiceConvManager: VoiceConversationManager
    let isLast: Bool
    let showActions: Bool
    let actionContent: String
    let theme: TTSSettings.VisualTheme
    let onTapSource: (String, Int) -> Void
    var isConsecutiveAssistant: Bool = false  // True if previous message was also assistant
    @EnvironmentObject var styleManager: StyleManager
    
    var isAssistant: Bool { message.role == .assistant }
    
    var isKaraokeActive: Bool {
        guard isAssistant, isLast, voiceConvManager.isActive, voiceConvManager.state == .speaking else { return false }
        return true
    }

    var contentText: String {
        if isAssistant && isKaraokeActive && !voiceConvManager.fullAssistantText.isEmpty {
            return voiceConvManager.fullAssistantText
        }
        return message.content
    }

    @ViewBuilder
    var body: some View {
        if message.isError {
            ErrorMessageRow(content: message.content, errorType: message.errorType)
        } else if styleManager.isNeo {
            NeoBrutalismMessageRow(
                content: contentText,
                isAssistant: isAssistant,
                isKaraokeActive: isKaraokeActive,
                playingWordIndex: voiceConvManager.currentPlayingWordIndex,
                showActions: showActions,
                actionContent: actionContent,
                sources: message.sources,
                onTapSource: onTapSource,
                isConsecutiveAssistant: isConsecutiveAssistant
            )
        } else {
            switch theme {
            case .minimal:
                MinimalistMessageRow(
                    content: contentText,
                    isAssistant: isAssistant,
                    isKaraokeActive: isKaraokeActive,
                    playingWordIndex: voiceConvManager.currentPlayingWordIndex,
                    showActions: showActions,
                    actionContent: actionContent,
                    sources: message.sources,
                    onTapSource: onTapSource
                )
            case .editorial:
                EditorialMessageRow(
                    content: contentText,
                    isAssistant: isAssistant,
                    isKaraokeActive: isKaraokeActive,
                    playingWordIndex: voiceConvManager.currentPlayingWordIndex,
                    showActions: showActions,
                    actionContent: actionContent,
                    sources: message.sources,
                    onTapSource: onTapSource,
                    isConsecutiveAssistant: isConsecutiveAssistant
                )
            case .terminal:
                TerminalMessageRow(
                    content: contentText,
                    isAssistant: isAssistant,
                    isKaraokeActive: isKaraokeActive,
                    playingWordIndex: voiceConvManager.currentPlayingWordIndex,
                    showActions: showActions,
                    actionContent: actionContent,
                    sources: message.sources,
                    onTapSource: onTapSource
                )
            }
        }
    }
}
