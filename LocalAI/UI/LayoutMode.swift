//
//  LayoutMode.swift
//  Layout configuration for main app navigation
//

import Foundation

enum LayoutMode: String, CaseIterable {
    case tabs = "tabs"
    case drawer = "drawer"

    var displayName: String {
        switch self {
        case .tabs:
            return "Tabs"
        case .drawer:
            return "Drawer"
        }
    }

    static var current: LayoutMode {
        guard let rawValue = UserDefaults.standard.string(forKey: "layout_mode"),
              let mode = LayoutMode(rawValue: rawValue) else {
            return .drawer // Default to drawer
        }
        return mode
    }

    func save() {
        UserDefaults.standard.set(rawValue, forKey: "layout_mode")
    }
}
