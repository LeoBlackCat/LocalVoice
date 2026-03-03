//
//  FeatureBannerLoadingView.swift
//  LocalAI
//
//  Unified loading screen with feature banner for both neo and classic modes
//

import SwiftUI

struct FeatureBannerLoadingView: View {
    @Binding var isInitializing: Bool
    @State private var initStatus: String = "Loading..."
    @State private var initProgress: Double = 0.0

    private let banner = FeatureBanner.currentLoadingBanner

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                Spacer()

                // Banner image - ~80% of available space
                bannerImage(in: geometry)

                Spacer()
                    .frame(height: 20)

                // Banner text
                bannerText

                Spacer()

                // Progress indicator at bottom
                progressSection

                Spacer()
                    .frame(height: 40)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(UIColor.systemBackground))
        }
        .task {
            await performInitialization()
        }
    }

    // MARK: - Banner Image

    @ViewBuilder
    private func bannerImage(in geometry: GeometryProxy) -> some View {
        let imageSize = min(geometry.size.width, geometry.size.height) * 0.8

        Image(banner.imageName)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(maxWidth: imageSize, maxHeight: imageSize)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.1), radius: 10, x: 0, y: 5)
    }

    // MARK: - Banner Text

    private var bannerText: some View {
        Text(banner.text)
            .font(.body)
            .multilineTextAlignment(.center)
            .foregroundColor(.secondary)
            .padding(.horizontal, 32)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Progress Section

    private var progressSection: some View {
        VStack(spacing: 16) {
            // Progress bar only
            ProgressView(value: initProgress, total: 1.0)
                .progressViewStyle(LinearProgressViewStyle(tint: .blue))
                .frame(width: 200)
        }
    }

    // MARK: - Initialization

    private func performInitialization() async {
        // Small delay to ensure animations start rendering
        try? await Task.sleep(nanoseconds: 100_000_000) // 100ms

        // TTS initialization is deferred until user needs voice features
        // This makes startup much faster

        initProgress = 0.3

        // Initialize document database (iOS 26+ only)
        if #available(iOS 26.0, *) {
            initStatus = "Initializing..."

            await Task.yield()

            do {
                try await Task.detached(priority: .userInitiated) {
                    try await RAGManager.shared.initialize()
                }.value
            } catch {
                print("[Loading] RAG init failed: \(error.localizedDescription)")
            }
        }

        await Task.yield()
        initProgress = 1.0

        // Brief pause to show completion
        initStatus = "Ready!"
        try? await Task.sleep(nanoseconds: 100_000_000) // 100ms

        isInitializing = false
    }
}

#Preview {
    @Previewable @State var isInitializing = true
    FeatureBannerLoadingView(isInitializing: $isInitializing)
}
