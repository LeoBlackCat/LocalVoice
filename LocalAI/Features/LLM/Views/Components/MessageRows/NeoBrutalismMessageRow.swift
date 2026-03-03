//
//  NeoBrutalismMessageRow.swift
//  LocalVoice
//
//  Created by Leo on 1/10/26.
//

import SwiftUI
import NeoBrutalism

@available(iOS 26.0, *)
struct NeoBrutalismMessageRow: View {
    let content: String
    let isAssistant: Bool
    let isKaraokeActive: Bool
    let playingWordIndex: Int
    let showActions: Bool
    let actionContent: String
    let sources: [SourceCitation]?
    let onTapSource: (String, Int) -> Void
    var isConsecutiveAssistant: Bool = false
    @EnvironmentObject var styleManager: StyleManager

    var body: some View {
        HStack(alignment: .top) {
            if !isAssistant { Spacer(minLength: 40) }

            VStack(alignment: isAssistant ? .leading : .trailing, spacing: 4) {
                NBFlatCard(type: isAssistant ? .neutral : .default) {
                    VStack(alignment: isAssistant ? .leading : .trailing, spacing: 8) {
                        KaraokeText(
                            fullText: content,
                            activeIndex: isKaraokeActive ? playingWordIndex : -1,
                            // User messages: use accent foreground (black/white based on color lightness)
                            // Assistant messages: primary text
                            activeColor: isAssistant ? .primary : styleManager.neoAccentForeground,
                            inactiveColor: isAssistant ? .primary : styleManager.neoAccentForeground,
                            font: .body,
                            // Use neo accent color for karaoke highlight
                            currentWordColor: styleManager.currentNeoColor.theme.main
                        )
                        .multilineTextAlignment(isAssistant ? .leading : .trailing)
                        .frame(maxWidth: .infinity, alignment: isAssistant ? .leading : .trailing)
                    }
                }

                if let sources = sources, !sources.isEmpty {
                    ThemedSourceCitationsView(sources: sources, onTapSource: onTapSource, theme: .minimal)
                }

                if showActions {
                    MessageActionButtons(content: actionContent, theme: .minimal)
                }
            }
            
            if isAssistant { Spacer(minLength: 40) }
        }
        .padding(.horizontal)
        // Reduce spacing for consecutive assistant messages
        .padding(.top, isConsecutiveAssistant && isAssistant ? -20 : 0)
    }
}
