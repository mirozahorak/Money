import SwiftUI

/// macOS has no system-wide Dynamic Type for app content, so Money scales its own text
/// from one setting (Settings ▸ General ▸ Text Size). Every font in the dashboard, menu bar
/// panel, picker, Welcome and About goes through `appFont`. The same approach is used in
/// the developer's other Mac apps.
enum TextSize: String, CaseIterable, Identifiable {
    case small, standard, large, extraLarge, largest

    static let defaultsKey = "textSize"

    var id: String { rawValue }

    var scale: CGFloat {
        switch self {
        case .small: 0.9
        case .standard: 1.0
        case .large: 1.15
        case .extraLarge: 1.3
        case .largest: 1.5
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .small: "Small"
        case .standard: "Default"
        case .large: "Large"
        case .extraLarge: "Extra Large"
        case .largest: "Largest"
        }
    }
}

/// Text styles with the standard macOS point sizes. Captions are 11 pt, so nothing in
/// the app drops below the smallest size Apple recommends for Mac text.
enum AppTextStyle {
    case largeTitle, title, title2, title3, headline, body, callout, subheadline, caption

    var baseSize: CGFloat {
        switch self {
        case .largeTitle: 26
        case .title: 22
        case .title2: 17
        case .title3: 15
        case .headline: 13
        case .body: 13
        case .callout: 12
        case .subheadline: 11
        case .caption: 11
        }
    }

    var defaultWeight: Font.Weight { self == .headline ? .bold : .regular }
}

private struct TextScaleKey: EnvironmentKey {
    static let defaultValue: CGFloat = 1
}

extension EnvironmentValues {
    var textScale: CGFloat {
        get { self[TextScaleKey.self] }
        set { self[TextScaleKey.self] = newValue }
    }
}

private struct AppFontModifier: ViewModifier {
    @Environment(\.textScale) private var scale
    let size: CGFloat
    let weight: Font.Weight
    let design: Font.Design

    func body(content: Content) -> some View {
        content.font(.system(size: (size * scale).rounded(), weight: weight, design: design))
    }
}

/// Reads the Text Size setting and passes it down. Apply once at each window root.
private struct AppTextScaleModifier: ViewModifier {
    @AppStorage(TextSize.defaultsKey) private var textSize = TextSize.standard

    func body(content: Content) -> some View {
        content.environment(\.textScale, textSize.scale)
    }
}

extension View {
    /// A text style that follows Settings ▸ General ▸ Text Size.
    func appFont(_ style: AppTextStyle, weight: Font.Weight? = nil, design: Font.Design = .default) -> some View {
        modifier(AppFontModifier(size: style.baseSize, weight: weight ?? style.defaultWeight, design: design))
    }

    /// A custom size (for example the large rate figure) that follows the Text Size setting.
    func appFont(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> some View {
        modifier(AppFontModifier(size: size, weight: weight, design: design))
    }

    /// Applies the Text Size setting to this window's content.
    func appTextScale() -> some View { modifier(AppTextScaleModifier()) }
}
