import SwiftUI
import UIKit

@main struct AppearanceChecks {
    static func luminance(_ color: Color, style: UIUserInterfaceStyle) -> Double {
        let resolved = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        precondition(resolved.getRed(&r, green: &g, blue: &b, alpha: &a))
        let channels: [Double] = [Double(r), Double(g), Double(b)].map { value -> Double in
            if value <= 0.04045 { return value / 12.92 }
            return pow((value + 0.055) / 1.055, 2.4)
        }
        return channels[0] * 0.2126 + channels[1] * 0.7152 + channels[2] * 0.0722
    }
    static func contrast(_ foreground: Color, _ background: Color, style: UIUserInterfaceStyle) -> Double {
        let a = luminance(foreground, style: style), b = luminance(background, style: style)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }
    static func main() {
        precondition(luminance(Palette.paper, style: .dark) < 0.1, "Dark appearance must use a dark background")
        precondition(luminance(Palette.paper, style: .light) > 0.8, "Light appearance must retain the paper background")
        for style: UIUserInterfaceStyle in [.light, .dark] {
            precondition(contrast(.white, Palette.buttonGreen, style: style) >= 4.5, "Filled button labels must remain readable")
            for background in [Palette.paper, Palette.card, Palette.upcoming] {
                precondition(contrast(Palette.ink, background, style: style) >= 4.5, "Body text must remain readable")
                precondition(contrast(Palette.green, background, style: style) >= 4.5, "Accent text must remain readable")
            }
        }
        print("PASS: light/dark backgrounds and body/accent text contrast")
    }
}
