//
//  ListeningIndicator.swift
//  LocalVoice
//
//  Created by Leo on 1/10/26.
//

import SwiftUI
import NeoBrutalism

@available(iOS 26.0, *)
struct ListeningIndicator: View {
    let text: String
    let theme: TTSSettings.VisualTheme
    @EnvironmentObject var styleManager: StyleManager
    
    var body: some View {
        HStack {
            Spacer()
            
            if styleManager.isNeo {
                // Use bold for status messages like "Listening...", regular for speech results
                let isStatusMessage = text.hasSuffix("...")
                Text(text)
                    .font(isStatusMessage ? .body.weight(.black) : .body)
                    .foregroundColor(styleManager.neoAccentForeground)
                    .padding(8)
                    .border(Color.primary, width: 2)
                    .background(styleManager.currentNeoColor.theme.main)
                    .padding(.horizontal)
            } else {
                switch theme {
                case .terminal:
                    HStack(spacing: 8) {
                        Text(">")
                            .foregroundColor(.green)
                            .font(.system(.body, design: .monospaced))
                        Text(text)
                            .foregroundColor(.green)
                            .font(.system(.body, design: .monospaced))
                        Rectangle()
                            .fill(Color.green)
                            .frame(width: 8, height: 16)
                            .opacity(0.8)
                    }

                case .editorial:
                    Text(text)
                        .font(.system(.body, design: .serif).italic())
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.trailing)
                        .padding(.horizontal)

                case .minimal:
                    Text(text)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.trailing)
                        .padding(.horizontal)
                }
            }
        }
    }
}
