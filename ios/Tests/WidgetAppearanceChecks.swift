import Foundation

@main struct WidgetAppearanceChecks {
    static func main() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let app = SharedDashboardStore(directory: directory)
        precondition(app.widgetAppearance() == .system, "Existing installations follow the system by default")
        var menus = MenuPreferences()
        menus.setEnabled(.hisob, false)
        try app.savePreferences(menus)
        var snapshot = DashboardSnapshot()
        snapshot.reminders = [.init(id: "saved", title: "Keep me", note: "", due: Date())]
        try app.saveSnapshot(snapshot)
        let snapshotFile = directory.appendingPathComponent("snapshot.json")
        var legacy = try JSONSerialization.jsonObject(with: Data(contentsOf: snapshotFile)) as! [String: Any]
        legacy["finance"] = ["old"]
        try JSONSerialization.data(withJSONObject: legacy).write(to: snapshotFile)
        let migrated = try app.updateSnapshot { _ in }
        let persisted = try JSONSerialization.jsonObject(with: Data(contentsOf: snapshotFile)) as! [String: Any]
        precondition(migrated && persisted["finance"] == nil && app.snapshot().reminders == snapshot.reminders)
        let unchanged = try app.updateSnapshot { _ in }
        precondition(!unchanged, "Identical widget data should not trigger a timeline reload")
        let malformedLegacy = Data(#"{"finance":{"total":500},"reminders":"unsupported"}"#.utf8)
        try malformedLegacy.write(to: snapshotFile)
        let cleaned = try app.updateSnapshot { _ in }
        precondition(cleaned, "Remove legacy finance values even when the old display data cannot decode")
        try app.saveSnapshot(snapshot)

        for mode in WidgetAppearance.allCases {
            try app.saveWidgetAppearance(mode)
            let widget = SharedDashboardStore(directory: directory)
            precondition(widget.widgetAppearance() == mode, "A fresh widget reader must see the saved appearance")
            precondition(widget.preferences() == menus, "Appearance must not overwrite menu preferences")
            precondition(widget.snapshot().reminders == snapshot.reminders, "Appearance must not overwrite widget data")
        }
        let file = directory.appendingPathComponent("appearance.json")
        try Data(#""unknown-future-theme""#.utf8).write(to: file)
        precondition(app.widgetAppearance() == .system, "Unknown appearance must fall back safely")
        try Data("invalid".utf8).write(to: file)
        precondition(app.widgetAppearance() == .system, "Unreadable appearance must fall back safely")
        do {
            try SharedDashboardStore(directory: nil).saveWidgetAppearance(.dark)
            preconditionFailure("Unavailable shared storage must report a failed save")
        } catch is CocoaError {}
        print("PASS: widget appearance persistence, shared reads, defaults, invalid data and save errors")
    }
}
