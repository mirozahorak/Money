import SwiftUI
import AppKit

/// Money's colours. The text variants are darker in Light Mode and lighter in Dark Mode,
/// so small text keeps at least a 4.5:1 contrast ratio (WCAG AA) on the window background.
enum MoneyColors {
    /// Brand tint for controls, selection and charts.
    static let tint = Color(red: 0.05, green: 0.57, blue: 0.42)

    /// Rising rates and the selected period, as text.
    static let positiveText = dynamic(light: (0.02, 0.45, 0.32), dark: (0.36, 0.82, 0.64))
    /// Falling rates, as text.
    static let negativeText = dynamic(light: (0.75, 0.13, 0.11), dark: (1.0, 0.45, 0.42))
    /// Warnings such as old observations, as text. System orange on white is only about 2.9:1.
    static let warningText = dynamic(light: (0.66, 0.31, 0.0), dark: (1.0, 0.68, 0.26))

    private static func dynamic(light: (Double, Double, Double), dark: (Double, Double, Double)) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let (r, g, b) = isDark ? dark : light
            return NSColor(srgbRed: r, green: g, blue: b, alpha: 1)
        })
    }
}
