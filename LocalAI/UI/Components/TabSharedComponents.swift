//
//  TabSharedComponents.swift
//  Shared UI components for consistent styling across tabs
//
//  Used by: Models, Documents, Personas, Voices tabs
//

import SwiftUI
import NeoBrutalism

// MARK: - Hero Banner

/// Dismissible info banner at the top of tabs
/// Persists dismiss state via AppStorage
/// Optionally shows a feature banner image (80x80px)
struct TabHeroBanner: View {
    let title: String
    let description: String
    let storageKey: String
    var imageName: String? = nil

    @AppStorage private var isDismissed: Bool
    @EnvironmentObject var styleManager: StyleManager

    init(title: String, description: String, storageKey: String, imageName: String? = nil) {
        self.title = title
        self.description = description
        self.storageKey = storageKey
        self.imageName = imageName
        self._isDismissed = AppStorage(wrappedValue: false, storageKey)
    }

    /// Convenience initializer using a specific feature banner
    init(storageKey: String, banner: FeatureBanner) {
        self.title = ""  // No title, just description
        self.description = banner.text
        self.storageKey = storageKey
        self.imageName = banner.imageName
        self._isDismissed = AppStorage(wrappedValue: false, storageKey)
    }

    var body: some View {
        if !isDismissed {
            HStack(alignment: .center, spacing: 12) {
                // Optional feature banner image
                if let imageName = imageName {
                    Image(imageName)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 80, height: 80)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                VStack(alignment: .leading, spacing: 8) {
                    if !title.isEmpty {
                        Text(title)
                            .font(.title)
                            .fontWeight(.heavy)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Text(description)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()

                Button {
                    withAnimation {
                        isDismissed = true
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title2)
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .background(styleManager.heroBannerBackground)
            .styledContainer(cornerRadius: 18)
        }
    }
}

// MARK: - Section Header

/// Consistent section header for both styles
struct TabSectionHeader: View {
    let title: String
    var count: Int? = nil
    var icon: String? = nil

    @EnvironmentObject var styleManager: StyleManager

    var body: some View {
        HStack(spacing: 8) {
            if let icon = icon {
                Image(systemName: icon)
                    .font(styleManager.isNeo ? .caption.weight(.black) : .body)
            }

            Text(displayTitle)
                .font(styleManager.isNeo ? .caption.weight(.black) : .title3.weight(.semibold))
                .foregroundColor(styleManager.primaryTextColor)
        }
    }

    private var displayTitle: String {
        var text = styleManager.styledText(title)
        if let count = count {
            text += " (\(count))"
        }
        return text
    }
}

// MARK: - Card Container

/// Wrapper for consistent card styling
struct TabCardContainer<Content: View>: View {
    @ViewBuilder let content: () -> Content

    @EnvironmentObject var styleManager: StyleManager

    var body: some View {
        content()
            .padding()
            .background(styleManager.inputBackground)
            .styledContainer()
    }
}

// MARK: - Collapsible Card Section

/// A card that can be expanded/collapsed, for hierarchical content
struct TabCollapsibleCard<Header: View, Content: View>: View {
    let isExpanded: Bool
    let onToggle: () -> Void
    @ViewBuilder let header: () -> Header
    @ViewBuilder let content: () -> Content

    @EnvironmentObject var styleManager: StyleManager

    var body: some View {
        VStack(spacing: 0) {
            // Header (always visible, tappable)
            Button(action: onToggle) {
                HStack {
                    header()
                    Spacer()
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundColor(styleManager.isNeo ? .black : .secondary)
                }
                .padding()
                .background(styleManager.inputBackground)
            }
            .buttonStyle(.plain)

            // Content (visible when expanded)
            if isExpanded {
                if styleManager.isNeo {
                    Divider()
                        .background(Color.black)
                }

                content()
                    .padding()
                    .background(styleManager.inputBackground)
            }
        }
        .styledContainer()
    }
}

// MARK: - Empty State View

/// Consistent empty state for lists
struct TabEmptyState: View {
    let icon: String
    let title: String
    let description: String
    var actionLabel: String? = nil
    var action: (() -> Void)? = nil

    @EnvironmentObject var styleManager: StyleManager

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 48))
                .foregroundColor(styleManager.isNeo ? .primary : .secondary)

            Text(title)
                .font(styleManager.isNeo ? .headline.weight(.black) : .headline)

            Text(description)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            if let actionLabel = actionLabel, let action = action {
                Button(action: action) {
                    Text(styleManager.styledText(actionLabel))
                        .fontWeight(.semibold)
                }
                .styledButton()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}

// MARK: - Preview

#Preview("Hero Banner") {
    VStack(spacing: 20) {
        // Voice cloning banner
        TabHeroBanner(storageKey: "preview_voice", banner: .voiceClone)

        // Documents banner
        TabHeroBanner(storageKey: "preview_docs", banner: .docs)

        TabSectionHeader(title: "Custom Voices", count: 5)

        TabCardContainer {
            Text("Card content here")
        }
    }
    .padding()
    .environmentObject(StyleManager.shared)
}
