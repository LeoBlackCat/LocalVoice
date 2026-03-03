//
//  UnavailableBanner.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI
import UIKit


// MARK: - Unavailable Banner

@available(iOS 18.0, *)
struct UnavailableBanner: View {
    let errorMessage: String?
    var backendType: LLMBackendType = .foundation

    // Actions
    var onGoToModels: (() -> Void)? = nil
    var onDownloadRecommended: (() -> Void)? = nil
    var onSwitchToLocalModels: (() -> Void)? = nil

    // State for auto-refresh (only for .notEnabledOrNotReady)
    @State private var aiStatus: AppleIntelligenceStatus = .notEnabledOrNotReady
    @State private var previousStatus: AppleIntelligenceStatus = .notEnabledOrNotReady
    @State private var refreshTimer: Timer?
    @State private var showDownloadConfirmation = false

    // Callback to reinitialize LLM when status becomes available
    var onStatusBecameAvailable: (() -> Void)? = nil

    // Observe ModelDownloadManager directly for reactive updates
    private var downloadManager: ModelDownloadManager { ModelDownloadManager.shared }
    private var recommendedModel: DownloadableModel { DownloadableModel.recommended }

    /// Check if recommended model is currently downloading
    private var isDownloading: Bool {
        if case .downloading = downloadManager.modelStatus[recommendedModel.id] {
            return true
        }
        return false
    }

    /// Current download progress (0-1)
    private var downloadProgress: Double {
        downloadManager.downloadProgress[recommendedModel.id] ?? 0
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Image(systemName: iconName)
                    .foregroundColor(iconColor)

                Text(titleText)
                    .font(.headline)

                Spacer()
            }

            // Foundation-specific content
            if backendType == .foundation {
                foundationBannerContent
            }

            // llama.cpp-specific content
            if backendType == .llamaCpp {
                llamaCppBannerContent
            }
        }
        .padding()
        .background(iconColor.opacity(0.1))
        .onAppear {
            updateAIStatus()
            startRefreshTimer()
        }
        .onDisappear {
            stopRefreshTimer()
        }
        .alert("Download local AI model?", isPresented: $showDownloadConfirmation) {
            Button("Download") {
                onSwitchToLocalModels?()
                downloadManager.download(model: recommendedModel)
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("~900MB, works offline. May take a few minutes.")
        }
    }

    // MARK: - Status Refresh

    private func updateAIStatus() {
        if #available(iOS 26.0, *) {
            let newStatus = LLMBackendType.appleIntelligenceStatus

            // Detect transition from .notEnabledOrNotReady → .available
            if newStatus == .available && previousStatus == .notEnabledOrNotReady {
                print("✅ [UnavailableBanner] Apple Intelligence became available, triggering re-init")
                onStatusBecameAvailable?()
                stopRefreshTimer()
            }

            previousStatus = aiStatus
            aiStatus = newStatus
        }
    }

    private func startRefreshTimer() {
        // Only refresh for Foundation backend with recoverable states
        guard backendType == .foundation else { return }

        // Check initial status - only start timer for recoverable state
        if #available(iOS 26.0, *) {
            let status = LLMBackendType.appleIntelligenceStatus
            guard status == .notEnabledOrNotReady else { return }
        }

        refreshTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { _ in
            updateAIStatus()
        }
    }

    private func stopRefreshTimer() {
        refreshTimer?.invalidate()
        refreshTimer = nil
    }

    // MARK: - Foundation Banner Content

    @ViewBuilder
    private var foundationBannerContent: some View {
        if #available(iOS 26.0, *) {
            switch aiStatus {
            case .notEnabledOrNotReady:
                notEnabledContent

            case .deviceNotEligible:
                deviceNotEligibleContent

            case .available:
                // Should not show banner when available
                EmptyView()
            }
        } else {
            // iOS < 26 fallback
            deviceNotEligibleContent
        }
    }

    // MARK: - Not Enabled Content (disabled in Settings or downloading)

    private var notEnabledContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("To enable Apple Intelligence:")
                .font(.caption.weight(.medium))
                .foregroundColor(.primary)

            // Settings screenshot
            Image("apple_intelligence_settings")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(maxHeight: 165)
                .cornerRadius(8)
                .shadow(color: .black.opacity(0.1), radius: 4, x: 0, y: 2)

            VStack(alignment: .leading, spacing: 4) {
                Text("1. Open Settings → Apple Intelligence & Siri")
                Text("2. Enable Apple Intelligence toggle")
                Text("3. Wait for download to complete (may take a few minutes)")
            }
            .font(.caption)
            .foregroundColor(.secondary)

            Text("After enabling, the model downloads automatically. Connect to Wi-Fi for faster download.")
                .font(.caption2)
                .foregroundColor(.secondary)
                .italic()

            // Alternative option
            if onSwitchToLocalModels != nil {
                Button {
                    showDownloadConfirmation = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.right.circle")
                        Text("Use Local Models Instead")
                    }
                    .font(.caption.weight(.medium))
                }
                .buttonStyle(.borderedProminent)
                .tint(.purple)
                .padding(.top, 4)
            }
        }
    }

    // MARK: - Device Not Eligible Content

    private var deviceNotEligibleContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Requires iPhone 15 Pro or later")
                .font(.caption)
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)

            if onSwitchToLocalModels != nil {
                Button {
                    showDownloadConfirmation = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.right.circle")
                        Text("Use Local Models Instead")
                    }
                    .font(.caption.weight(.medium))
                }
                .buttonStyle(.borderedProminent)
                .tint(.purple)
                .padding(.top, 4)
            }
        }
    }

    // MARK: - llama.cpp Banner Content

    @ViewBuilder
    private var llamaCppBannerContent: some View {
        if isDownloading {
            VStack(spacing: 4) {
                ProgressView(value: downloadProgress)
                    .progressViewStyle(.linear)
                HStack {
                    Text("Downloading \(recommendedModel.name)... \(Int(downloadProgress * 100))%")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    Spacer()
                    Button("Cancel") {
                        downloadManager.cancelDownload(modelId: recommendedModel.id)
                    }
                    .font(.caption2)
                    .foregroundColor(.red)
                }
            }
            .padding(.top, 4)
        } else {
            HStack(spacing: 12) {
                if let onGoToModels {
                    Button {
                        onGoToModels()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.right.circle")
                            Text("Go to Models")
                        }
                        .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .tint(.purple)
                }

                if onDownloadRecommended != nil {
                    Button {
                        // Start download directly - manager prevents duplicates
                        downloadManager.download(model: recommendedModel)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.down.circle.fill")
                            Text("Download Recommended")
                        }
                        .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.purple)
                }

                Spacer()
            }
            .padding(.top, 4)
        }
    }

    // MARK: - Computed Properties

    private var titleText: String {
        switch backendType {
        case .foundation:
            return "Apple Intelligence Not Available"
        case .llamaCpp:
            return isDownloading ? "Please Wait" : "Local Model Not Ready"
        }
    }

    private var iconName: String {
        switch backendType {
        case .foundation:
            return "exclamationmark.triangle.fill"
        case .llamaCpp:
            return "square.and.arrow.down"
        }
    }

    private var iconColor: Color {
        switch backendType {
        case .foundation:
            return .orange
        case .llamaCpp:
            return .purple
        }
    }
}
