//
//  DrawerNavigationView.swift
//  Drawer-based navigation layout with hamburger menu
//

import SwiftUI
import NeoBrutalism

public enum DrawerDestination: Hashable {
    case chat
    case voices
    case documents
    case personas
    case models      // Local LLM models (only visible when llama.cpp backend selected)
    case settings

    var displayName: String {
        switch self {
        case .chat:
            return "Chat"
        case .voices:
            return "Voices"
        case .documents:
            return "Documents"
        case .personas:
            return "Personas"
        case .models:
            return "Models"
        case .settings:
            return "Settings"
        }
    }

    var icon: String {
        switch self {
        case .chat:
            return "message.fill"
        case .voices:
            return "waveform.circle.fill"
        case .documents:
            return "doc.text.fill"
        case .personas:
            return "person.2.fill"
        case .models:
            return "square.and.arrow.down"
        case .settings:
            return "gearshape.fill"
        }
    }
}

public struct DrawerNavigationView<ChatContent: View, VoicesContent: View, PersonasContent: View, DocumentsContent: View, ModelsContent: View, SettingsContent: View>: View {
    @Binding var selectedDestination: DrawerDestination
    @Binding private var isDrawerOpen: Bool
    @EnvironmentObject var styleManager: StyleManager

    let destinations: [DrawerDestination]
    let chatContent: () -> ChatContent
    let voicesContent: () -> VoicesContent
    let personasContent: () -> PersonasContent
    let documentsContent: () -> DocumentsContent
    let modelsContent: () -> ModelsContent
    let settingsContent: () -> SettingsContent

    // Public initializer to allow construction outside this file
    public init(
        selectedDestination: Binding<DrawerDestination>,
        isDrawerOpen: Binding<Bool>,
        destinations: [DrawerDestination],
        @ViewBuilder chatContent: @escaping () -> ChatContent,
        @ViewBuilder voicesContent: @escaping () -> VoicesContent,
        @ViewBuilder personasContent: @escaping () -> PersonasContent,
        @ViewBuilder documentsContent: @escaping () -> DocumentsContent,
        @ViewBuilder modelsContent: @escaping () -> ModelsContent,
        @ViewBuilder settingsContent: @escaping () -> SettingsContent
    ) {
        self._selectedDestination = selectedDestination
        self._isDrawerOpen = isDrawerOpen
        self.destinations = destinations
        self.chatContent = chatContent
        self.voicesContent = voicesContent
        self.personasContent = personasContent
        self.documentsContent = documentsContent
        self.modelsContent = modelsContent
        self.settingsContent = settingsContent
    }

    public var body: some View {
        ZStack(alignment: .leading) {
            // Main content area
            mainContentView
                .overlay(alignment: .topLeading) {
                    // Dimming overlay when drawer is open
                    if isDrawerOpen {
                        Color.black.opacity(0.3)
                            .ignoresSafeArea()
                            .onTapGesture {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                    isDrawerOpen = false
                                }
                            }
                            .transition(.opacity)
                    }
                }

            // Drawer
            if isDrawerOpen {
                drawerView
                    .transition(.move(edge: .leading))
            }
        }
    }

    // MARK: - Main Content

    @ViewBuilder
    private var mainContentView: some View {
        Group {
            switch selectedDestination {
            case .chat:
                chatContent()
            case .voices:
                voicesContent()
            case .documents:
                documentsContent()
            case .personas:
                personasContent()
            case .models:
                modelsContent()
            case .settings:
                settingsContent()
            }
        }
        .toolbar {
            // toolbar only in classic mode
            if styleManager.isClassic {
                ToolbarItem(placement: .navigationBarLeading) {
                    hamburgerButton
                }
            }
        }
    }

    private var hamburgerButton: some View {
        Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                isDrawerOpen.toggle()
            }
        } label: {
            if styleManager.isNeo {
                Image(systemName: "line.3.horizontal")
                    .neoToolbarStyle()
            } else {
                Image(systemName: "line.3.horizontal")
                    .font(.body)
            }
        }
        .buttonStyle(.glass)
    }

    // MARK: - Drawer

    private var drawerView: some View {
        HStack(spacing: 0) {
            // Drawer content
            VStack(alignment: .leading, spacing: 0) {
                if styleManager.isNeo {
                    neoBrutalismDrawerContent
                } else {
                    classicDrawerContent
                }
            }
            .frame(width: 280)
            .background(
                styleManager.isNeo
                    ? styleManager.neoBackground
                    : Color(.systemBackground)
            )
            .if(styleManager.isNeo) { view in
                view.overlay(Rectangle().frame(width: 2).foregroundColor(.primary), alignment: .trailing)
            }

            Spacer(minLength: 0)
        }
    }

    // MARK: - Classic Drawer Content

    private var classicDrawerContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack {
                Text("Menu")
                    .font(.title2.bold())
                Spacer()
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                        isDrawerOpen = false
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.body)
                        .foregroundColor(.secondary)
                }
            }
            .padding()

            Divider()

            // Navigation items (scrollable)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(destinations, id: \.self) { destination in
                        classicDrawerItem(destination)
                    }
                }
            }

            // Style switcher at bottom
            Divider()
            styleToggle
                .padding()
        }
    }

    private func classicDrawerItem(_ destination: DrawerDestination) -> some View {
        Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                selectedDestination = destination
                isDrawerOpen = false
            }
        } label: {
            HStack(spacing: 16) {
                Image(systemName: destination.icon)
                    .font(.body)
                    .foregroundColor(selectedDestination == destination ? .accentColor : .primary)
                    .frame(width: 24)

                Text(destination.displayName)
                    .font(.body)
                    .foregroundColor(selectedDestination == destination ? .accentColor : .primary)

                Spacer()

                if selectedDestination == destination {
                    Image(systemName: "checkmark")
                        .font(.body)
                        .foregroundColor(.accentColor)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
            .background(selectedDestination == destination ? Color.accentColor.opacity(0.1) : Color.clear)
        }
    }

    // MARK: - NeoBrutalism Drawer Content

    private var neoBrutalismDrawerContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack {
                Text("MENU")
                    .font(.title2.weight(.black))
                    .foregroundColor(.primary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(styleManager.neoBackground)
                    .border(Color.primary, width: 2)

                Spacer()

                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                        isDrawerOpen = false
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.body.bold())
                        .foregroundColor(.primary)
                        .padding(8)
                        .background(styleManager.inputBackground)
                        .border(Color.primary, width: 2)
                }
            }
            .padding()

            Rectangle()
                .fill(Color.primary)
                .frame(height: 2)

            // Navigation items (scrollable)
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(destinations, id: \.self) { destination in
                        neoBrutalismDrawerItem(destination)
                    }
                }
                .padding()
            }

            // Style switcher at bottom
            Rectangle()
                .fill(Color.primary)
                .frame(height: 2)

            styleToggle
                .padding()
        }
    }

    private func neoBrutalismDrawerItem(_ destination: DrawerDestination) -> some View {
        let isSelected = selectedDestination == destination

        return Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                selectedDestination = destination
                isDrawerOpen = false
            }
        } label: {
            HStack(spacing: 12) {
                // Icon with accent background when selected
                Image(systemName: destination.icon)
                    .font(.body.bold())
                    .foregroundColor(isSelected ? styleManager.neoAccentForeground : .primary)
                    .frame(width: 32, height: 32)
                    .background(isSelected
                        ? styleManager.currentNeoColor.theme.main
                        : styleManager.inputBackground)
                    .border(Color.primary, width: 2)

                // Text - inverted when selected
                Text(destination.displayName.uppercased())
                    .font(.body.weight(.black))
                    .foregroundColor(isSelected ? styleManager.neoAccentForeground : .primary)

                Spacer()

                // Checkmark (only when selected)
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.body)
                        .foregroundColor(styleManager.neoAccentForeground)
                }
            }
            .padding(12)
            // Full row accent background when selected
            .background(isSelected
                ? styleManager.currentNeoColor.theme.main
                : Color.clear)
            .border(Color.primary, width: isSelected ? 2 : 0)
        }
    }

    // MARK: - Style Toggle

    private var styleToggle: some View {
        HStack(spacing: 0) {
            // Classic button
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                    styleManager.selectedStyle = .classic
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "paintbrush.fill")
                        .font(.caption.bold())
                    Text("CLASSIC")
                        .font(.caption.weight(.black))
                    if styleManager.isClassic {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption.bold())
                    }
                }
                .foregroundColor(styleManager.isClassic ? styleManager.neoAccentForeground : .primary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(styleManager.isClassic ? styleManager.currentNeoColor.theme.main : styleManager.inputBackground)
                .border(Color.primary, width: 2)
            }

            // Neo button
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                    styleManager.selectedStyle = .neoBrutalism
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.grid.2x2.fill")
                        .font(.caption.bold())
                    Text("NEO")
                        .font(.caption.weight(.black))
                    if styleManager.isNeo {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption.bold())
                    }
                }
                .foregroundColor(styleManager.isNeo ? styleManager.neoAccentForeground : .primary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(styleManager.isNeo ? styleManager.currentNeoColor.theme.main : styleManager.inputBackground)
                .border(Color.primary, width: 2)
            }
        }
        .border(Color.primary, width: 2)
    }
}
