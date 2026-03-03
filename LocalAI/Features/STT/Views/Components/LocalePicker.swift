//
//  LocalePicker.swift
//  tts
//
//  Created by Leo on 11/22/25.
//

import SwiftUI


// MARK: - Locale Picker

struct LocalePicker: View {
    @Binding var selectedLocale: Locale

    @State private var supportedLocales: [Locale] = []
    @State private var isLoadingLocales = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Language")
                .secondaryCaption()

            if supportedLocales.isEmpty {
                Button("Load Supported Languages") {
                    loadSupportedLocales()
                }
                .font(.caption)
            } else {
                Picker("Language", selection: $selectedLocale) {
                    ForEach(supportedLocales, id: \.identifier) { locale in
                        Text(locale.localizedString(forIdentifier: locale.identifier) ?? locale.identifier)
                            .tag(locale)
                    }
                }
                .pickerStyle(.menu)
            }
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(10)
        .onAppear {
            loadSupportedLocales()
        }
    }

    private func loadSupportedLocales() {
        guard !isLoadingLocales else { return }

        isLoadingLocales = true
        Task {
            if #available(iOS 26.0, *) {
                let locales = await SpeechRecognitionManager.getSupportedLocales()
                await MainActor.run {
                    supportedLocales = locales
                    isLoadingLocales = false

                    // Set default to English if available
                    if let enUS = locales.first(where: { $0.identifier == "en_US" }) {
                        selectedLocale = enUS
                    }
                }
            } else {
                // Fallback for iOS 18-25: provide default en_US locale
                await MainActor.run {
                    supportedLocales = [Locale(identifier: "en_US")]
                    selectedLocale = Locale(identifier: "en_US")
                    isLoadingLocales = false
                }
            }
        }
    }
}
