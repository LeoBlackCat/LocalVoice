import SwiftUI
import Combine
import NeoBrutalism

enum AppStyle: String, CaseIterable, Identifiable {
    case classic = "Classic"
    case neoBrutalism = "Neo-Brutalism"

    var id: String { self.rawValue }
}

enum NeoBrutalismColor: String, CaseIterable, Identifiable {
    // 12 colors (2 rows of 6 on iPhone)
    case red, orange, yellow, lime, green, teal
    case cyan, blue, indigo, purple, fuchsia, pink

    var id: String { rawValue }

    var theme: NBTheme {
        switch self {
        case .red: return .red
        case .orange: return .orange
        case .yellow: return .yellow
        case .lime: return .lime
        case .green: return .green
        case .teal: return .teal
        case .cyan: return .cyan
        case .blue: return .blue
        case .indigo: return .indigo
        case .purple: return .purple
        case .fuchsia: return .fuchsia
        case .pink: return .pink
        }
    }

    /// Whether this is a light color that needs dark (black) foreground text
    var isLight: Bool {
        switch self {
        case .yellow, .lime, .green, .cyan, .orange:
            return true
        case .red, .teal, .blue, .indigo, .purple, .fuchsia, .pink:
            return false
        }
    }

    /// Appropriate foreground color for text/icons on this background
    var foregroundColor: Color {
        isLight ? .black : .white
    }
}

class StyleManager: ObservableObject {
    @AppStorage("selected_app_style") var selectedStyle: AppStyle = .neoBrutalism {
        willSet { objectWillChange.send() }
    }

    @AppStorage("neo_color_theme") var currentNeoColor: NeoBrutalismColor = .yellow {
        willSet { objectWillChange.send() }
    }
    
    static let shared = StyleManager()

    private init() {}

    /// Main background for neo-brutalism: black in dark mode, theme color in light mode
    var neoBackground: Color {
        Color(UIColor { [self] traitCollection in
            if traitCollection.userInterfaceStyle == .dark {
                return .black
            } else {
                return UIColor(currentNeoColor.theme.background)
            }
        })
    }

    /// Whether the current style is neo-brutalism
    var isNeo: Bool { selectedStyle == .neoBrutalism }

    /// Whether the current style is classic
    var isClassic: Bool { selectedStyle == .classic }

    // MARK: - Text Helpers

    /// Returns uppercase text for neo-brutalism, original for classic
    func styledText(_ text: String) -> String {
        isNeo ? text.uppercased() : text
    }

    // MARK: - Font Helpers

    /// Section header font: .caption.weight(.black) for neo, .headline for classic
    var sectionHeaderFont: Font {
        isNeo ? .caption.weight(.black) : .headline
    }

    /// Body bold font: .body.weight(.bold) for neo, .body for classic
    var bodyBoldFont: Font {
        isNeo ? .body.weight(.bold) : .body
    }

    /// Subheadline bold font: .subheadline.weight(.bold) for neo, .subheadline for classic
    var subheadlineBoldFont: Font {
        isNeo ? .subheadline.weight(.bold) : .subheadline
    }

    /// Caption font for buttons: .caption2 for neo, .caption for classic
    var buttonCaptionFont: Font {
        isNeo ? .caption2 : .caption
    }

    /// Caption bold font: .caption.weight(.black) for neo, .caption for classic
    var captionBoldFont: Font {
        isNeo ? .caption.weight(.black) : .caption
    }

    // MARK: - Font Weight Helpers

    /// Bold weight: .black for neo, .semibold for classic
    var boldWeight: Font.Weight {
        isNeo ? .black : .semibold
    }

    /// Medium weight: .bold for neo, .medium for classic
    var mediumWeight: Font.Weight {
        isNeo ? .bold : .medium
    }

    // MARK: - Color Helpers

    /// Input/card background: theme.bw for neo, secondarySystemBackground for classic
    var inputBackground: Color {
        isNeo ? currentNeoColor.theme.bw : Color(.secondarySystemBackground)
    }

    /// Icon tint: primary for neo (adapts to dark mode), blue for classic
    var iconTint: Color {
        isNeo ? .primary : .blue
    }

    /// Primary text color: primary for both (adapts to dark mode)
    var primaryTextColor: Color {
        .primary
    }

    /// Selection accent color: theme.main for neo, blue for classic
    var selectionAccent: Color {
        isNeo ? currentNeoColor.theme.main : .blue
    }

    /// Foreground color for text/icons on neo accent background (black for light colors, white for dark)
    var neoAccentForeground: Color {
        currentNeoColor.foregroundColor
    }

    /// Disclosure accent: black for neo, blue for classic
    var disclosureAccent: Color {
        isNeo ? .black : .blue
    }

    /// Card/banner background: neoBackground for neo, secondarySystemBackground for classic
    var cardBackground: Color {
        isNeo ? neoBackground : Color(.secondarySystemBackground)
    }

    /// Hero banner background: transparent in neo, clear/black for classic light/dark
    var heroBannerBackground: Color {
        if isNeo {
            return neoBackground  // Black in dark, theme color in light (transparent)
        } else {
            // Classic mode: transparent in light, black in dark
            return Color(UIColor { traitCollection in
                if traitCollection.userInterfaceStyle == .dark {
                    return .black
                } else {
                    return .clear
                }
            })
        }
    }
}

// MARK: - Style-Conditional View Extensions

extension View {
    /// Conditionally applies a transform based on a boolean condition
    @ViewBuilder
    func `if`<Content: View>(_ condition: Bool, transform: (Self) -> Content) -> some View {
        if condition {
            transform(self)
        } else {
            self
        }
    }

    /// Applies neo-brutalism border or classic corner radius based on current style
    /// - Parameters:
    ///   - borderColor: The border color to use in neo mode (default: black)
    ///   - borderWidth: The border width in neo mode (default: 2)
    ///   - cornerRadius: The corner radius to apply in classic mode (default: 12)
    @ViewBuilder
    func styledContainer(
        borderColor: Color = .black,
        borderWidth: CGFloat = 2,
        cornerRadius: CGFloat = 12
    ) -> some View {
        if StyleManager.shared.isNeo {
            self.border(borderColor, width: borderWidth)
        } else {
            self.cornerRadius(cornerRadius)
        }
    }

    /// Applies appropriate button style based on current style
    /// - Parameters:
    ///   - neoType: The neo-brutalism button type (default: nil for primary)
    ///   - classicStyle: The classic button style (default: .borderedProminent)
    ///   - tint: Optional tint color for classic style
    @ViewBuilder
    func styledButton(
        neoType: NBButtonStyle.ButtonType? = nil,
        classicStyle: ClassicButtonStyle = .borderedProminent,
        tint: Color? = nil
    ) -> some View {
        if StyleManager.shared.isNeo {
            if let neoType {
                self.buttonStyle(.neoBrutalism(type: neoType))
            } else {
                self.buttonStyle(.neoBrutalism())
            }
        } else {
            switch classicStyle {
            case .borderedProminent:
                if let tint {
                    self.buttonStyle(.borderedProminent).tint(tint)
                } else {
                    self.buttonStyle(.borderedProminent)
                }
            case .bordered:
                if let tint {
                    self.buttonStyle(.bordered).tint(tint)
                } else {
                    self.buttonStyle(.bordered)
                }
            }
        }
    }
}

/// Classic button style options
enum ClassicButtonStyle {
    case borderedProminent
    case bordered
}

// MARK: - Neo Background Wrapper

extension View {
    /// Wraps content in a ZStack with neo background when in neo mode, passes through in classic mode
    /// Use this for top-level content views that need the neo background
    @ViewBuilder
    func withNeoBackground() -> some View {
        if StyleManager.shared.isNeo {
            ZStack {
                StyleManager.shared.neoBackground
                    .ignoresSafeArea()
                self
            }
        } else {
            self
        }
    }

    /// Applies neo-brutalism toolbar button styling (bordered square with icon)
    /// Use for toolbar buttons like plus, hamburger, etc.
    /// Default: accent style with theme.main background and auto foreground based on color lightness
    @ViewBuilder
    func neoToolbarStyle(background: Color? = nil, foreground: Color? = nil) -> some View {
        self
            .font(.system(size: 16, weight: .bold))  // Fixed size for consistent icon scaling
            .frame(width: 20, height: 20)
            .foregroundColor(foreground ?? StyleManager.shared.currentNeoColor.foregroundColor)
            .padding(8)
            .background(background ?? StyleManager.shared.currentNeoColor.theme.main)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.black, lineWidth: 2)
            )
            .fixedSize()  // Prevent toolbar from stretching the button
    }

    /// Caption font with secondary color - for metadata, timestamps, helper text
    func secondaryCaption() -> some View {
        self
            .font(.caption)
            .foregroundColor(.secondary)
    }
}

// MARK: - Neo Hamburger Button

/// Reusable hamburger button with neo-brutalism styling
/// Note: Does NOT include .buttonStyle(.glass) - add it manually when used in custom headers (not toolbars)
/// In toolbars, .glass style gets distorted; in custom headers it looks nice
struct NeoHamburgerButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "line.3.horizontal")
                .neoToolbarStyle()
        }
    }
}
