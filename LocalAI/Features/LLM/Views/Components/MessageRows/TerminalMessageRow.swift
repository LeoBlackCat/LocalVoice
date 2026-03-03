//
//  TerminalMessageRow.swift
//  LocalVoice
//
//  Created by Leo on 1/10/26.
//

import SwiftUI

@available(iOS 26.0, *) 
struct TerminalMessageRow: View {
    let content: String
    let isAssistant: Bool
    let isKaraokeActive: Bool
    let playingWordIndex: Int
    let showActions: Bool
    let actionContent: String
    let sources: [SourceCitation]?
    let onTapSource: (String, Int) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if isAssistant {
                Text(">")
                    .font(.system(.body, design: .monospaced).bold())
                    .foregroundColor(.green)
            } else {
                Spacer(minLength: 20)
            }
            
            VStack(alignment: isAssistant ? .leading : .trailing, spacing: 4) {
                KaraokeText(
                    fullText: content,
                    activeIndex: isAssistant && isKaraokeActive ? playingWordIndex : -1,
                    activeColor: .orange,
                    inactiveColor: isAssistant ? .green : .white,
                    font: .system(.body, design: .monospaced),
                    currentWordColor: .yellow
                )
                
                if let sources = sources, !sources.isEmpty {
                    ThemedSourceCitationsView(sources: sources, onTapSource: onTapSource, theme: .terminal)
                }
                
                if showActions {
                    MessageActionButtons(content: actionContent, theme: .terminal)
                }
            }
            
            if !isAssistant {
                Text("$")
                    .font(.system(.body, design: .monospaced).bold())
                    .foregroundColor(.white)
            } else {
                Spacer(minLength: 20)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
    }
}
