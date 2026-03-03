//
//  OnboardingView.swift
//  LocalVoice
//
//  Simple demo database selection dialog
//

import SwiftUI
import NeoBrutalism

/// Simple onboarding view - just asks about demo databases
/// Selection is saved and merged when RAGManager initializes
@available(iOS 18.0, *)
struct OnboardingView: View {
    @EnvironmentObject var styleManager: StyleManager
    @StateObject private var manager = DemoDatabaseManager.shared
    let onComplete: () -> Void

    var body: some View {
        DemoDatabaseSelectionView(
            manager: manager,
            onComplete: {
                manager.saveAndComplete()
                onComplete()
            },
            onSkip: {
                manager.skip()
                onComplete()
            }
        )
        .environmentObject(styleManager)
    }
}

/// Reusable demo database selection view (used in onboarding)
@available(iOS 18.0, *)
struct DemoDatabaseSelectionView: View {
    @ObservedObject var manager: DemoDatabaseManager
    @EnvironmentObject var styleManager: StyleManager
    let onComplete: () -> Void
    let onSkip: () -> Void

    var body: some View {
        NavigationStack {
            ZStack {
                // Background
                backgroundView

                ScrollView {
                    VStack(spacing: 24) {
                        // Header
                        VStack(spacing: 12) {
                            Text(styleManager.isNeo ? "A QUICK QUESTION" : "A quick question")
                                .font(styleManager.isNeo ? .title2.weight(.black) : .title2.weight(.bold))
                                .foregroundColor(.primary)

                            Text("We use RAG (Retrieval Augmented Generation) to chat with documents. Would you like to add these demo databases?")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 8)
                        }
                        .padding(.top, 32)

                        // Category cards
                        VStack(spacing: 16) {
                            ForEach(DocumentCategory.allCases) { category in
                                categoryCard(category: category)
                            }
                        }
                        .padding(.horizontal)

                        // Info
                        infoText
                            .padding(.horizontal)

                        Spacer(minLength: 24)

                        // Buttons
                        VStack(spacing: 12) {
                            if !manager.selectedCategories.isEmpty {
                                addButton
                            }
                            skipButton
                        }
                        .padding(.horizontal, 24)
                        .padding(.bottom, 32)
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    @available(iOS 26.0, *)
    private func startMerge() {
        // Save selection and complete (demo merge removed for initial release)
        manager.completeSelection()
        onComplete()
    }

    // MARK: - Background

    @ViewBuilder
    private var backgroundView: some View {
        if styleManager.isNeo {
            styleManager.neoBackground
                .ignoresSafeArea()
        } else {
            Color(.systemBackground)
                .ignoresSafeArea()
        }
    }

    // MARK: - Category Card

    private func categoryCard(category: DocumentCategory) -> some View {
        let isSelected = manager.selectedCategories.contains(category)

        return Button {
            withAnimation(.spring(response: 0.2, dampingFraction: 0.8)) {
                manager.toggleCategory(category)
            }
        } label: {
            HStack(spacing: 12) {
                // Icon
                Image(systemName: category.icon)
                    .font(.title2)
                    .foregroundColor(iconColor(isSelected: isSelected))
                    .frame(width: 44, height: 44)
                    .background(iconBackground(isSelected: isSelected))
                    .if(styleManager.isNeo) { view in
                        view.border(Color.primary, width: 2)
                    }
                    .if(!styleManager.isNeo) { view in
                        view.cornerRadius(10)
                    }

                // Text
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(styleManager.isNeo ? category.displayName.uppercased() : category.displayName)
                            .font(styleManager.isNeo ? .body.weight(.black) : .body.weight(.semibold))
                            .foregroundColor(textColor(isSelected: isSelected))

                        Text("(\(category.documentCount))")
                            .font(.caption)
                            .foregroundColor(isSelected && styleManager.isNeo ? .black : .secondary)
                    }

                    Text(category.description)
                        .font(.subheadline)
                        .foregroundColor(descriptionColor(isSelected: isSelected))
                }

                Spacer()

                // Checkbox
                checkboxView(isSelected: isSelected)
            }
            .padding(16)
            .frame(minHeight: 80)
            .background(cardBackground(isSelected: isSelected))
            .if(styleManager.isNeo) { view in
                view.border(Color.primary, width: isSelected ? 3 : 2)
            }
            .if(!styleManager.isNeo) { view in
                view
                    .cornerRadius(16)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(isSelected ? Color.blue : Color.clear, lineWidth: 2)
                    )
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Checkbox

    @ViewBuilder
    private func checkboxView(isSelected: Bool) -> some View {
        if styleManager.isNeo {
            ZStack {
                Rectangle()
                    .fill(isSelected ? styleManager.neoBackground : Color.clear)
                    .frame(width: 28, height: 28)
                    .border(isSelected ? styleManager.neoBackground : Color.primary, width: 2)

                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.body.bold())
                        .foregroundColor(styleManager.currentNeoColor.theme.main)
                }
            }
        } else {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .foregroundColor(isSelected ? .blue : .secondary)
        }
    }

    // MARK: - Colors

    private func iconColor(isSelected: Bool) -> Color {
        if styleManager.isNeo {
            // Selected: contrast color on accent background
            // Unselected: accent color (colorful, not monochrome)
            return isSelected ? styleManager.neoAccentForeground : styleManager.currentNeoColor.theme.main
        }
        // Classic: white when selected (on blue bg), blue when not
        return isSelected ? .white : .blue
    }

    private func iconBackground(isSelected: Bool) -> Color {
        if styleManager.isNeo {
            // Selected: accent color background
            // Unselected: input background (subtle)
            return isSelected ? styleManager.currentNeoColor.theme.main : styleManager.inputBackground
        }
        return isSelected ? .blue : Color(.systemGray5)
    }

    private func textColor(isSelected: Bool) -> Color {
        if styleManager.isNeo {
            // Selected: contrast color on accent background
            // Unselected: primary (adapts to light/dark)
            return isSelected ? styleManager.neoAccentForeground : .primary
        }
        return .primary
    }

    private func descriptionColor(isSelected: Bool) -> Color {
        if styleManager.isNeo {
            // Selected: contrast color on accent background
            // Unselected: secondary gray
            return isSelected ? styleManager.neoAccentForeground : .secondary
        }
        return .secondary
    }

    private func cardBackground(isSelected: Bool) -> Color {
        if styleManager.isNeo {
            // Selected: accent color
            // Unselected: input background
            return isSelected ? styleManager.currentNeoColor.theme.main : styleManager.inputBackground
        }
        return isSelected ? Color.blue.opacity(0.1) : Color(.secondarySystemBackground)
    }

    // MARK: - Info Text

    private var infoText: some View {
        HStack {
            Image(systemName: "info.circle")
                .foregroundColor(.secondary)

            Text("You can always add these later from Settings")
                .font(.caption)
                .foregroundColor(.secondary)

            Spacer()
        }
        .padding(12)
        .background(styleManager.inputBackground)
        .if(styleManager.isNeo) { view in
            view.border(Color.primary, width: 1)
        }
        .if(!styleManager.isNeo) { view in
            view.cornerRadius(8)
        }
    }

    // MARK: - Buttons

    private var addButton: some View {
        let totalDocs = manager.selectedCategories.reduce(0) { $0 + $1.documentCount }

        return Button {
            handleAdd()
        } label: {
            HStack {
                Image(systemName: "plus.circle.fill")
                    .font(.body.weight(.semibold))
                Text(styleManager.isNeo ? "ADD \(totalDocs) DOCUMENTS" : "Add \(totalDocs) Documents")
                    .font(styleManager.isNeo ? .body.weight(.black) : .body.weight(.semibold))
            }
            .foregroundColor(styleManager.isNeo ? styleManager.neoAccentForeground : .white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(styleManager.isNeo ? styleManager.currentNeoColor.theme.main : .blue)
            .if(styleManager.isNeo) { view in
                view.border(Color.primary, width: 2)
            }
            .if(!styleManager.isNeo) { view in
                view.cornerRadius(12)
            }
        }
    }

    private func handleAdd() {
        if #available(iOS 26.0, *) {
            startMerge()
        } else {
            onComplete()
        }
    }

    private var skipButton: some View {
        Button {
            onSkip()
        } label: {
            Text(styleManager.isNeo ? "NO THANKS" : "No Thanks")
                .font(styleManager.isNeo ? .body.weight(.black) : .body.weight(.medium))
                .foregroundColor(.primary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(styleManager.inputBackground)
                .if(styleManager.isNeo) { view in
                    view.border(Color.primary, width: 2)
                }
                .if(!styleManager.isNeo) { view in
                    view.cornerRadius(12)
                }
        }
    }
}

// MARK: - Preview

@available(iOS 18.0, *)
#Preview {
    OnboardingView(onComplete: {})
        .environmentObject(StyleManager.shared)
}
