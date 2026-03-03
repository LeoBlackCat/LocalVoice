//
//  ExportButtonSection.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI


// MARK: - Export Button Section

struct ExportButtonSection: View {
    @ObservedObject var viewModel: TTSViewModel
    @State private var itemsToShare: ShareItem?

    var body: some View {
        /*if !viewModel.outputCodes.isEmpty {
            Button(action: {
                print("📱 [ExportButton] Button pressed")
                let urls = viewModel.exportDebugData()
                print("📱 [ExportButton] Received \(urls.count) URLs:")
                for (index, url) in urls.enumerated() {
                    print("   [\(index + 1)] \(url.lastPathComponent)")
                }

                if !urls.isEmpty {
                    print("📱 [ExportButton] Creating ShareItem with \(urls.count) URLs")
                    itemsToShare = ShareItem(urls: urls)
                } else {
                    print("❌ [ExportButton] No URLs to share")
                }
            }) {
                HStack {
                    Image(systemName: "square.and.arrow.up")
                    Text("Export Debug Data")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.green)
                .foregroundColor(.white)
                .cornerRadius(10)
            }
            .sheet(item: $itemsToShare) { item in
                ShareSheet(activityItems: item.urls)
                    .onAppear {
                        print("📱 [ExportButton] Sheet presenting with \(item.urls.count) URLs")
                    }
            }
        }*/
    }
}
