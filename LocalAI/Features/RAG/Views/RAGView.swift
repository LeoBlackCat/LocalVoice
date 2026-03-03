//
//  RAGView.swift
//  RAG (Retrieval-Augmented Generation) Tab
//

import SwiftUI
import UniformTypeIdentifiers
import AVFoundation
import NeoBrutalism

// Removed RAGTab enum - no longer needed since we only have one view now

@available(iOS 26.0, *)
struct RAGView: View {
    let llmManager: FoundationLLMManager  // Shared LLM manager for summarization
    @Binding var selectedAppTab: AppTab  // For tab switching
    @Binding var activeContext: ChatContext  // Current chat context
    @Binding var shouldInitializeChat: Bool  // Trigger chat initialization
    var onHamburgerTap: (() -> Void)? = nil  // Optional hamburger action
    var onNavigateToChat: (() -> Void)? = nil  // Direct callback for drawer navigation

    @EnvironmentObject var styleManager: StyleManager

    // State for toolbar add button
    @State private var showFolderPicker = false

    // Use shared RAG manager
    private var ragManager: RAGManager { RAGManager.shared }

    var body: some View {
        if styleManager.isNeo {
            neoBrutalismLayout
        } else {
            classicLayout
        }
    }

    // MARK: - NeoBrutalism Layout

    private var neoBrutalismLayout: some View {
        NavigationStack {
            DocumentLibraryView(
                ragManager: ragManager,
                llmManager: llmManager,
                selectedAppTab: $selectedAppTab,
                activeContext: $activeContext,
                shouldInitializeChat: $shouldInitializeChat,
                showFolderPickerFromToolbar: $showFolderPicker,
                onNavigateToChat: onNavigateToChat
            )
            .navigationTitle("Documents")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                if let onHamburgerTap {
                    ToolbarItem(placement: .navigationBarLeading) {
                        NeoHamburgerButton(action: onHamburgerTap)
                            .buttonStyle(.glass)
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showFolderPicker = true
                    } label: {
                        Image(systemName: "plus")
                            .neoToolbarStyle()
                    }
                    .buttonStyle(.glass)
                }
            }
        }
    }

    // MARK: - Classic Layout

    private var classicLayout: some View {
        NavigationStack {
            DocumentLibraryView(
                ragManager: ragManager,
                llmManager: llmManager,
                selectedAppTab: $selectedAppTab,
                activeContext: $activeContext,
                shouldInitializeChat: $shouldInitializeChat,
                showFolderPickerFromToolbar: $showFolderPicker,
                onNavigateToChat: onNavigateToChat
            )
            .navigationTitle("Documents")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showFolderPicker = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .buttonStyle(.glass)
                }
            }
            // No hamburger here - DrawerNavigationView provides it in classic mode
        }
    }

}

// MARK: - iOS 17 Fallback

struct RAGView_iOS17: View {
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 60))
                .foregroundColor(.orange)

            Text("Documents require iOS 18.0+")
                .font(.title3)
                .fontWeight(.semibold)

            Text("This feature uses FoundationModels which is only available on iOS 18 and later")
                .multilineTextAlignment(.center)
                .foregroundColor(.secondary)
                .padding(.horizontal, 40)
        }
    }
}

// MARK: - Preview

#Preview {
    if #available(iOS 26.0, *) {
        struct PreviewWrapper: View {
            @State private var selectedTab: AppTab = .chat
            @State private var activeContext: ChatContext = .global
            @State private var shouldInitializeChat: Bool = false

            var body: some View {
                RAGView(
                    llmManager: FoundationLLMManager(),
                    selectedAppTab: $selectedTab,
                    activeContext: $activeContext,
                    shouldInitializeChat: $shouldInitializeChat
                )
            }
        }
        return PreviewWrapper()
    } else {
        return RAGView_iOS17()
    }
}

// MARK: - Color Extension

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }

        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue:  Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

// MARK: - URL Identifiable Extension (for share sheet)

extension URL: @retroactive Identifiable {
    public var id: String { self.absoluteString }
}
