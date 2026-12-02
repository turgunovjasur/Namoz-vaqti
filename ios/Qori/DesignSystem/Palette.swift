import SwiftUI
import UIKit

enum AppSpacing {
    static let pageInset: CGFloat = 16
    static let cardGap: CGFloat = 12
    static let sectionGap: CGFloat = 16
    static let headingGap: CGFloat = 8
}

/// iPhone control dimensions in points. The row owns the minimum height once.
/// Allow labels and multiline editors to grow with Dynamic Type.
enum AppControl {
    static let minimumHeight: CGFloat = 44
    static let primaryHeight: CGFloat = 48
    static let formInsets = EdgeInsets(top: 0, leading: AppSpacing.pageInset,
                                       bottom: 0, trailing: AppSpacing.pageInset)
}

enum AppRadius {
    static let card: CGFloat = 16
    static let control: CGFloat = 12
    static let primaryButton: CGFloat = 16
}

struct AppPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: AppControl.primaryHeight)
            .background(Palette.buttonGreen.opacity(enabled ? (configuration.isPressed ? 0.8 : 1) : 0.4),
                        in: RoundedRectangle(cornerRadius: AppRadius.primaryButton))
            .contentShape(Rectangle())
    }
}

extension View {
    /// Use on the outer row in a Form or List, including rows with an inline unit or stepper.
    func appInputRow() -> some View {
        frame(minHeight: AppControl.minimumHeight)
            .listRowInsets(AppControl.formInsets)
    }

    func appIconTarget() -> some View {
        frame(minWidth: AppControl.minimumHeight, minHeight: AppControl.minimumHeight)
            .contentShape(Rectangle())
    }

    @ViewBuilder
    func groupedPageSpacing() -> some View {
        if #available(iOS 17, *) {
            self
                .contentMargins(.top, AppSpacing.pageInset, for: .scrollContent)
                .contentMargins(.horizontal, AppSpacing.pageInset, for: .scrollContent)
                .listSectionSpacing(AppSpacing.sectionGap)
        } else {
            self
        }
    }
}

enum AppAppearance: String, CaseIterable, Identifiable {
    case system, light, dark
    static let key = "app.appearance"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: return "Tizim"
        case .light: return "Yorug‘"
        case .dark: return "Qorong‘i"
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum Palette {
    static func adaptive(_ light: UIColor, _ dark: UIColor) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }
    static let paper = adaptive(
        UIColor(red: 0.98, green: 0.97, blue: 0.94, alpha: 1),
        UIColor(red: 0.055, green: 0.08, blue: 0.07, alpha: 1))
    static let card = adaptive(
        UIColor(red: 1, green: 0.99, blue: 0.97, alpha: 1),
        UIColor(red: 0.10, green: 0.14, blue: 0.12, alpha: 1))
    static let green = adaptive(
        UIColor(red: 0.035, green: 0.40, blue: 0.27, alpha: 1),
        UIColor(red: 0.43, green: 0.82, blue: 0.64, alpha: 1))
    static let ink = adaptive(
        UIColor(red: 0.10, green: 0.22, blue: 0.18, alpha: 1),
        UIColor(red: 0.90, green: 0.94, blue: 0.91, alpha: 1))
    // Filled controls retain a dark enough background for white labels.
    static let buttonGreen = Color(red: 0.035, green: 0.40, blue: 0.27)
    static let upcoming = adaptive(
        UIColor(red: 0.88, green: 0.96, blue: 0.89, alpha: 1),
        UIColor(red: 0.10, green: 0.22, blue: 0.16, alpha: 1))
    static let mutedInk = adaptive(
        UIColor(red: 0.43, green: 0.44, blue: 0.42, alpha: 1),
        UIColor(red: 0.63, green: 0.68, blue: 0.65, alpha: 1))
}
