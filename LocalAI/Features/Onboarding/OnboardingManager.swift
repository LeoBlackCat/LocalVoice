//
//  OnboardingManager.swift
//  LocalVoice
//
//  Manages demo database selection state
//

import SwiftUI
import Combine

/// Document categories available for selection
/// Order: AI Fundamentals first, Psychology second
enum DocumentCategory: String, CaseIterable, Identifiable, Codable {
    case aiFundamentals  // First
    case psychology      // Second

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .aiFundamentals:
            return "AI Fundamentals"
        case .psychology:
            return "Psychology"
        }
    }

    var description: String {
        switch self {
        case .aiFundamentals:
            return "AI training materials: ML, prompt engineering, security, and more"
        case .psychology:
            return "Classic works by Freud, Jung, William James, Darwin, and more"
        }
    }

    var icon: String {
        switch self {
        case .aiFundamentals:
            return "cpu"
        case .psychology:
            return "brain.head.profile"
        }
    }

    var documentCount: Int {
        switch self {
        case .aiFundamentals:
            return 8
        case .psychology:
            return 17
        }
    }
}

/// Manages demo database selection
@available(iOS 18.0, *)
class DemoDatabaseManager: ObservableObject {
    static let shared = DemoDatabaseManager()

    private static let categoriesKey = "onboardingSelectedCategories"
    private static let hasAddedKey = "hasAddedDemoDatabases"

    /// Selected document categories
    @Published var selectedCategories: Set<DocumentCategory> = []

    /// Whether demo databases have been added
    var hasAddedDemoDatabases: Bool {
        UserDefaults.standard.bool(forKey: Self.hasAddedKey)
    }

    private init() {}

    /// Toggle category selection
    func toggleCategory(_ category: DocumentCategory) {
        if selectedCategories.contains(category) {
            selectedCategories.remove(category)
        } else {
            selectedCategories.insert(category)
        }
    }

    /// Complete category selection (demo merge removed for initial release)
    func completeSelection() {
        saveAndComplete()
    }

    /// Save selected categories and mark as added
    func saveAndComplete() {
        let categoryRawValues = selectedCategories.map { $0.rawValue }
        UserDefaults.standard.set(categoryRawValues, forKey: Self.categoriesKey)
        UserDefaults.standard.set(true, forKey: Self.hasAddedKey)
    }

    /// Skip without adding any databases
    func skip() {
        selectedCategories = []
        UserDefaults.standard.set([], forKey: Self.categoriesKey)
        // Don't mark hasAddedDemoDatabases so user can add later from Settings
    }

    /// Reset for re-adding from Settings
    func reset() {
        selectedCategories = []
    }

    /// Load selected categories from UserDefaults (for PDFFileManager to use)
    static func loadSavedCategories() -> Set<DocumentCategory> {
        guard let rawValues = UserDefaults.standard.stringArray(forKey: categoriesKey) else {
            return []
        }
        return Set(rawValues.compactMap { DocumentCategory(rawValue: $0) })
    }
}
