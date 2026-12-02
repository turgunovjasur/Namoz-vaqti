import SwiftUI
import UIKit

@main struct WidgetRenderChecks {
    @MainActor static func main() throws {
        let folder = URL(fileURLWithPath: CommandLine.arguments[1])
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for module in WidgetCatalog.modules {
            for size in WidgetCatalog.sizes(for: module) {
                try render(.example(for: module), size: size, name: module.rawValue + "-" + size.rawValue, folder: folder)
            }
        }
        let original = DashboardEntry.example(for: .nasihat)
        let empty = DashboardEntry(date: original.date, module: .nasihat, enabled: original.enabled,
                                   dashboard: DashboardSnapshot(), prayer: original.prayer)
        try render(empty, size: .small, name: "nasihat-empty", folder: folder)
        var data = original.dashboard
        let long = String(repeating: "Yaxshi so‘z va e’tibor inson ko‘nglini ko‘taradi. ", count: 15)
        data.advice = (0..<3).map { .init(title: "Uzoq nomli nasihat manbasi va kitob sarlavhasi", text: long, due: original.date.addingTimeInterval(Double(-$0 * 3600))) }
        let lengthy = DashboardEntry(date: original.date, module: .nasihat, enabled: original.enabled, dashboard: data, prayer: original.prayer)
        try render(lengthy, size: .large, name: "nasihat-long-text", folder: folder)
        print("PASS: rendered 11 approved native widgets plus empty and long-text states")
    }
    @MainActor static func render(_ entry: DashboardEntry, size: WidgetSize, name: String, folder: URL) throws {
        let view = DashboardWidgetContent(entry: entry, family: size.family, liveCountdown: false)
            .padding(16).frame(width: size == .small ? 170 : 364, height: size == .large ? 382 : 170)
            .background(.white, in: RoundedRectangle(cornerRadius: 24))
            .environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 3
        guard let png = renderer.uiImage?.pngData() else { fatalError("Render failed: " + name) }
        try png.write(to: folder.appendingPathComponent(name + ".png"))
    }
}
