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
        let ledger = DashboardEntry.example(for: .hisob)
        let id = UUID()
        let states: [(String, LedgerWidgetVoiceState?)] = [
            ("idle", nil), ("recording", .recording(id, started: ledger.date.addingTimeInterval(-12))),
            ("analyzing", .saved(id, analyzing: true)), ("ready", .ready(id)),
            ("confirmed", .audioOnly(id)), ("audio", .audioOnly(id)), ("failed", .analysisFailed(id)), ("start-failed", .startFailed)
        ]
        for (name, state) in states {
            var data = ledger.dashboard
            data.voiceState = state
            if name == "confirmed" || name == "audio" {
                data.recentVoiceDrafts.insert(.init(id: id, createdAt: ledger.date), at: 0)
                data.voiceConfirmationDraftID = id
                data.voiceConfirmationUntil = ledger.date.addingTimeInterval(name == "confirmed" ? 1 : -1)
            }
            let entry = DashboardEntry(date: ledger.date, module: .hisob, enabled: ledger.enabled,
                                       dashboard: data, prayer: ledger.prayer, appearance: .dark)
            for size in WidgetCatalog.sizes(for: .hisob) {
                try render(entry, size: size, name: "hisob-" + name + "-" + size.rawValue, folder: folder)
            }
        }
        print("PASS: rendered 12 native widget sizes, Hisob voice states, empty and long-text states")
    }
    @MainActor static func render(_ entry: DashboardEntry, size: WidgetSize, name: String, folder: URL) throws {
        let scheme = entry.appearance.colorScheme(system: .light)
        let view = DashboardWidgetContent(entry: entry, family: size.family, liveCountdown: false)
            .padding(16).frame(width: size == .small ? 170 : 364, height: size == .large ? 382 : 170)
            .background(WidgetPalette(colorScheme: scheme).background(for: entry), in: RoundedRectangle(cornerRadius: 24))
            .environment(\.colorScheme, scheme)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 3
        guard let png = renderer.uiImage?.pngData() else { fatalError("Render failed: " + name) }
        try png.write(to: folder.appendingPathComponent(name + ".png"))
    }
}
