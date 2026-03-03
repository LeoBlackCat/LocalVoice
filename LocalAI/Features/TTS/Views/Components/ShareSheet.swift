//
//  ShareSheet.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI


// MARK: - Share Sheet Helper

struct ShareSheet: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        print("📤 [ShareSheet] makeUIViewController called")
        print("   Activity items count: \(activityItems.count)")
        print("   Items: \(activityItems)")

        // Validate URLs
        for (index, item) in activityItems.enumerated() {
            if let url = item as? URL {
                let exists = FileManager.default.fileExists(atPath: url.path)
                print("   [\(index + 1)] URL: \(url.lastPathComponent)")
                print("       Path: \(url.path)")
                print("       Exists: \(exists)")
                print("       Is file URL: \(url.isFileURL)")
            } else {
                print("   [\(index + 1)] Not a URL: \(type(of: item))")
            }
        }

        let controller = UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
        print("✅ [ShareSheet] UIActivityViewController created")
        return controller
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {
        print("📤 [ShareSheet] updateUIViewController called")
    }
}
