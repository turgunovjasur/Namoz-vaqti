import Foundation

@main struct MenuChecks {
    static func main() throws {
        var value = MenuPreferences()
        precondition(value.enabled == AppModule.allCases && value.primary == .namoz)
        value.setPrimary(.hisob)
        value.setEnabled(.namoz, false)
        precondition(!value.contains(.namoz) && value.primary == .hisob)
        precondition(value.route(URL(string: "qori-namoz://times")!) == nil)
        precondition(value.route(URL(string: "qori-namoz://hisob")!) == .hisob)
        value.setEnabled(.hisob, false)
        precondition(value.primary == .qori)
        value.setEnabled(.nasihat, false)
        value.setEnabled(.eslatmalar, false)
        value.setEnabled(.qori, false)
        precondition(value.enabled == [.qori], "Cannot disable final module")
        value.setEnabled(.hisob, true)
        value.reorder([.hisob, .namoz, .qori, .nasihat])
        precondition(value.enabled == [.hisob, .qori])
        precondition(value.next(after: .hisob, step: -1) == .qori)
        precondition(value.next(after: .qori, step: 1) == .hisob)
        precondition(value.selected(.namoz) == .qori)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let app = SharedDashboardStore(directory: root), widget = SharedDashboardStore(directory: root)
        try app.savePreferences(value)
        precondition(widget.preferences() == value)
        try widget.select(.hisob)
        precondition(app.selection() == .hisob)
        value.setEnabled(.hisob, false)
        try app.savePreferences(value)
        precondition(widget.selection() == .qori, "Stale widget cursor must never select disabled module")
        let roundtrip = try JSONDecoder().decode(MenuPreferences.self, from: JSONEncoder().encode(value))
        precondition(roundtrip == value)
        print("PASS: all enabled defaults, primary fallback, last-module guard, order, wrap, disabled links, cross-reader persistence")
    }
}
