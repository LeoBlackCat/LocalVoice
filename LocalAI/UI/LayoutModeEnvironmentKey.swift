//
//  LayoutModeEnvironmentKey.swift
//  Environment key for layout mode binding
//

import SwiftUI

private struct LayoutModeKey: EnvironmentKey {
    static let defaultValue: Binding<LayoutMode>? = nil
}

private struct IsInDrawerModeKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

private struct HamburgerActionKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}

extension EnvironmentValues {
    var layoutMode: Binding<LayoutMode>? {
        get { self[LayoutModeKey.self] }
        set { self[LayoutModeKey.self] = newValue }
    }

    var isInDrawerMode: Bool {
        get { self[IsInDrawerModeKey.self] }
        set { self[IsInDrawerModeKey.self] = newValue }
    }

    var hamburgerAction: (() -> Void)? {
        get { self[HamburgerActionKey.self] }
        set { self[HamburgerActionKey.self] = newValue }
    }
}
