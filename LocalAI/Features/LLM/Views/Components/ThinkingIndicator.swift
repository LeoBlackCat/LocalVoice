//
//  ThinkingIndicator.swift
//  LocalVoice
//
//  Created by Leo on 1/10/26.
//
import SwiftUI

@available(iOS 26.0, *) 
struct ThinkingIndicator: View {
    let theme: TTSSettings.VisualTheme
    @EnvironmentObject var styleManager: StyleManager
    
    var body: some View {
        HStack {
            if styleManager.isNeo {
                Text("THINKING...")
                    .font(.caption.weight(.black))
                    .foregroundColor(.primary)
                    .padding(4)
                    .background(styleManager.inputBackground)
                    .border(Color.primary, width: 2)
                    .padding(.horizontal)
                Spacer()
            } else {
                switch theme {
                case .terminal:
                    Text("[ PROCESSING ]")
                        .foregroundColor(.orange)
                        .font(.system(.caption, design: .monospaced))
                        .padding(.horizontal)
                    Spacer()

                case .editorial, .minimal:
                    ProgressView().scaleEffect(0.8)
                    Text("Thinking...")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                }
            }
        }
        .padding(.horizontal)
    }
}
