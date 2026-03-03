//
//  ThemedSourceCitationsView.swift
//  LocalVoice
//
//  Created by Leo on 1/10/26.
//

import SwiftUI
import NeoBrutalism

@available(iOS 26.0, *) 
struct ThemedSourceCitationsView: View {
    let sources: [SourceCitation]
    let onTapSource: (String, Int) -> Void
    let theme: TTSSettings.VisualTheme
    @EnvironmentObject var styleManager: StyleManager
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()
                .background(dividerColor)
            
            Text("Sources")
                .font(.caption2.bold())
                .foregroundColor(headerColor)
                .textCase(.uppercase)
            
            ForEach(sources) { source in
                Button {
                    onTapSource(source.filePath, Int(source.pageStart ?? 1))
                } label: {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "doc.text.fill")
                            .font(.caption2)
                        
                        VStack(alignment: .leading, spacing: 2) {
                            Text(source.documentName)
                                .font(.caption)
                                .lineLimit(1)
                            
                            Text(source.pageDisplay)
                                .font(.caption2)
                                .opacity(0.8)
                        }
                    }
                    .foregroundColor(linkColor)
                    .padding(8)
                    .background(linkBackground)
                    .cornerRadius(8)
                }
            }
        }
        .padding(.top, 8)
    }
    
    var dividerColor: Color {
        if styleManager.isNeo { return styleManager.currentNeoColor.theme.main }
        switch theme {
        case .terminal: return .green.opacity(0.3)
        case .minimal, .editorial: return .secondary.opacity(0.2)
        }
    }

    var headerColor: Color {
        if styleManager.isNeo { return styleManager.currentNeoColor.theme.main  }
        switch theme {
        case .terminal: return .green
        case .minimal, .editorial: return .secondary
        }
    }

    var linkColor: Color {
        if styleManager.isNeo { return styleManager.neoAccentForeground }  // Contrast text on accent background
        switch theme {
        case .terminal: return .black
        case .minimal, .editorial: return .primary
        }
    }

    var linkBackground: Color {
        if styleManager.isNeo { return styleManager.currentNeoColor.theme.main }
        switch theme {
        case .terminal: return .green
        case .minimal, .editorial: return .secondary.opacity(0.1)
        }
    }
}
