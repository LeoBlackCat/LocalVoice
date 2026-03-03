//
//  MinimalistMessageRow.swift
//  LocalVoice
//
//  Created by Leo on 1/10/26.
//

import SwiftUI

@available(iOS 26.0, *) 
struct MinimalistMessageRow: View {
    let content: String
    let isAssistant: Bool
    let isKaraokeActive: Bool
    let playingWordIndex: Int
    let showActions: Bool
    let actionContent: String
    let sources: [SourceCitation]?
    let onTapSource: (String, Int) -> Void

    var body: some View {
        HStack(alignment: .top) {
            if !isAssistant { Spacer(minLength: 40) }
            
            VStack(alignment: isAssistant ? .leading : .trailing, spacing: 4) {
                KaraokeText(
                    fullText: content,
                    activeIndex: isAssistant && isKaraokeActive ? playingWordIndex : -1,
                    activeColor: .primary,
                    inactiveColor: .primary,
                    font: .body,
                    currentWordColor: .blue
                )
                
                if let sources = sources, !sources.isEmpty {
                    ThemedSourceCitationsView(sources: sources, onTapSource: onTapSource, theme: .minimal)
                }
                
                if showActions {
                    MessageActionButtons(content: actionContent, theme: .minimal)
                }
            }
            .padding(.horizontal)
            
            if isAssistant { Spacer(minLength: 40) }
        }
        .multilineTextAlignment(isAssistant ? .leading : .trailing)
    }
}
