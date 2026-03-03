//
//  EditorialMessageRow.swift
//  LocalVoice
//
//  Created by Leo on 1/10/26.
//

import SwiftUI

@available(iOS 26.0, *)
struct EditorialMessageRow: View {
    let content: String
    let isAssistant: Bool
    let isKaraokeActive: Bool
    let playingWordIndex: Int
    let showActions: Bool
    let actionContent: String
    let sources: [SourceCitation]?
    let onTapSource: (String, Int) -> Void
    var isConsecutiveAssistant: Bool = false

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            if isAssistant {
                // Accent Line
                Rectangle()
                    .fill(Color.primary)
                    .frame(width: 2)
                    .padding(.vertical, 4)
            } else {
                Spacer(minLength: 40)
            }
            
            VStack(alignment: isAssistant ? .leading : .trailing, spacing: 8) {
                // Only show label for first message in a group
                if isAssistant && !isConsecutiveAssistant {
                    Text("ASSISTANT")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1.5)
                        .foregroundColor(.secondary)
                }
                
                KaraokeText(
                    fullText: content,
                    activeIndex: isAssistant && isKaraokeActive ? playingWordIndex : -1,
                    activeColor: .primary,
                    inactiveColor: isAssistant ? .primary : .secondary,
                    font: isAssistant ? .system(.title3, design: .serif) : .body,
                    currentWordColor: .accentColor
                )
                .lineSpacing(6)
                
                if let sources = sources, !sources.isEmpty {
                    ThemedSourceCitationsView(sources: sources, onTapSource: onTapSource, theme: .editorial)
                }
                
                if showActions {
                    MessageActionButtons(content: actionContent, theme: .editorial)
                }
            }
            
            if !isAssistant {
                // User Avatar placeholder or accent
                Circle()
                    .fill(Color.secondary.opacity(0.2))
                    .frame(width: 4, height: 4)
                    .padding(.top, 10)
            } else {
                Spacer(minLength: 40)
            }
        }
        .padding(.horizontal, 24)
        .multilineTextAlignment(isAssistant ? .leading : .trailing)
    }
}
