import Foundation

enum AppModule: String, Codable, CaseIterable, Identifiable {
    case namoz, qori, nasihat, hisob, eslatmalar
    var id: String { rawValue }
    var title: String {
        switch self { case .namoz: return "Namoz"; case .qori: return "Qori"; case .nasihat: return "Nasihat"; case .hisob: return "Hisob"; case .eslatmalar: return "Eslatmalar" }
    }
    var icon: String {
        switch self { case .namoz: return "sunrise"; case .qori: return "book"; case .nasihat: return "text.book.closed"; case .hisob: return "wallet.pass"; case .eslatmalar: return "bell" }
    }
    var url: URL { URL(string: "qori-namoz://" + (self == .namoz ? "times" : rawValue))! }
}

struct MenuPreferences: Codable, Equatable {
    private(set) var order = AppModule.allCases
    private(set) var disabled: Set<AppModule> = []
    private(set) var primary: AppModule = .namoz
    private(set) var disabledAt: [AppModule: Date] = [:]
    var enabled: [AppModule] { order.filter { !disabled.contains($0) } }
    func contains(_ module: AppModule) -> Bool { enabled.contains(module) }
    func selected(_ candidate: AppModule?) -> AppModule {
        if let candidate, contains(candidate) { return candidate }
        return contains(primary) ? primary : enabled.first ?? .namoz
    }
    func next(after module: AppModule?, step: Int) -> AppModule {
        let values = enabled
        let index = values.firstIndex(of: selected(module)) ?? 0
        return values[(index + (step >= 0 ? 1 : -1) + values.count) % values.count]
    }
    mutating func setEnabled(_ module: AppModule, _ on: Bool, at date: Date = Date()) {
        if on { disabled.remove(module); disabledAt.removeValue(forKey: module) }
        else if contains(module), enabled.count > 1 { disabled.insert(module); disabledAt[module] = date }
        if !contains(primary) { primary = enabled.first ?? .namoz }
    }
    mutating func setPrimary(_ module: AppModule) { if contains(module) { primary = module } }
    mutating func reorder(_ modules: [AppModule]) {
        var seen = Set<AppModule>()
        order = (modules + AppModule.allCases).filter { seen.insert($0).inserted }
    }
    func route(_ url: URL) -> AppModule? {
        guard url.scheme == "qori-namoz" else { return nil }
        let module = url.host == "times" ? AppModule.namoz : AppModule(rawValue: url.host ?? "")
        return module.flatMap { contains($0) ? $0 : nil }
    }
    init() {}
    enum CodingKeys: String, CodingKey { case order, disabled, primary, disabledAt }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        reorder(try c.decodeIfPresent([AppModule].self, forKey: .order) ?? AppModule.allCases)
        disabled = try c.decodeIfPresent(Set<AppModule>.self, forKey: .disabled) ?? []
        primary = try c.decodeIfPresent(AppModule.self, forKey: .primary) ?? .namoz
        disabledAt = try c.decodeIfPresent([AppModule: Date].self, forKey: .disabledAt) ?? [:]
        if enabled.isEmpty { disabled.remove(primary) }
        primary = selected(primary)
    }
}

enum WidgetSize: String, CaseIterable, Identifiable {
    case small, medium, large
    var id: String { rawValue }
    var title: String { switch self { case .small: return "Kichik"; case .medium: return "O‘rta"; case .large: return "Katta" } }
}

enum WidgetAppearance: String, Codable, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: return "Tizim"
        case .light: return "Yorug‘"
        case .dark: return "Qorong‘i"
        }
    }
}

enum WidgetCatalog {
    static let modules: [AppModule] = [.namoz, .hisob, .eslatmalar, .nasihat]
    static func sizes(for module: AppModule) -> [WidgetSize] {
        module == .qori ? [] : WidgetSize.allCases
    }
    static func kind(for module: AppModule) -> String {
        module == .namoz ? "QoriNextPrayer" : "Yordamchi." + module.rawValue
    }
    static let addEntryURL = URL(string: "qori-namoz://hisob/add")!
    static func voiceDraftURL(_ id: UUID) -> URL {
        AppModule.hisob.url.appendingPathComponent("draft").appendingPathComponent(id.uuidString)
    }
    static func voiceDraftID(_ url: URL) -> UUID? {
        let parts = url.pathComponents
        guard url.scheme == "qori-namoz", url.host == "hisob", parts.count == 3, parts[1] == "draft" else { return nil }
        return UUID(uuidString: parts[2])
    }
}

enum LedgerWidgetVoiceState: Codable, Equatable {
    static let recordingLimit: TimeInterval = 120
    static let confirmationDuration: TimeInterval = 1
    case recording(UUID, started: Date)
    case saved(UUID, analyzing: Bool)
    case audioOnly(UUID)
    case analysisFailed(UUID)
    case ready(UUID)
    case startFailed

    var draftID: UUID? {
        switch self {
        case let .saved(id, _), let .ready(id), let .audioOnly(id), let .analysisFailed(id): return id
        case .recording, .startFailed: return nil
        }
    }
}

enum WidgetCountdown {
    // WidgetKit can decode this Foundation style in its separate home-screen renderer.
    static let format = Date.ComponentsFormatStyle(
        style: .wide, locale: Locale(identifier: "uz_Latn_UZ"), fields: [.hour, .minute])

    // Show the last partial minute until the prayer starts.
    static func roundedEnd(_ end: Date) -> Date { end.addingTimeInterval(59.999) }

    static func label(until end: Date, at date: Date) -> String {
        format.format(date..<roundedEnd(max(date, end)))
    }
}

/// Display-only data. Ledger values and the Quran library are never published here.
struct DashboardSnapshot: Codable, Equatable {
    struct Advice: Codable, Equatable {
        var title: String
        var text: String
        var due: Date
        var readAt: Date? = nil
        var activatedAt: Date? = nil
        func isDelivered(at date: Date) -> Bool { due <= date || activatedAt.map { $0 <= date } == true }
    }
    struct Reminder: Codable, Equatable, Identifiable {
        var id: String
        var title: String
        var note: String
        var due: Date
    }
    struct VoiceDraft: Codable, Equatable, Identifiable {
        var id: UUID
        var createdAt: Date
    }
    var voiceEnabled = false
    var voiceRecordOnly = false
    var recentVoiceDrafts: [VoiceDraft] = []
    var voiceConfirmationUntil: Date?
    var voiceConfirmationDraftID: UUID?

    func visibleVoiceDrafts(at date: Date) -> [VoiceDraft] {
        let hiddenID = voiceConfirmationUntil.map { date < $0 } == true ? voiceConfirmationDraftID : nil
        return Array(recentVoiceDrafts.filter { $0.id != hiddenID }
            .sorted { $0.createdAt > $1.createdAt }.prefix(2))
    }
    var voiceState: LedgerWidgetVoiceState?
    var advice: [Advice] = []
    var reminders: [Reminder] = []
    var date = Date()
    static func widgetAdvice(_ items: [Advice], at date: Date) -> [Advice] {
        let ordered = items.sorted { $0.due > $1.due }
        let recent = Set(ordered.indices.filter { ordered[$0].isDelivered(at: date) }.prefix(3))
        return ordered.enumerated().filter { recent.contains($0.offset) || $0.element.readAt == nil }.map(\.element)
    }
    func deliveredAdvice(at date: Date) -> [Advice] {
        advice.filter { $0.isDelivered(at: date) }.sorted { $0.due > $1.due }
    }
    func unreadAdviceCount(at date: Date) -> Int {
        advice.filter { $0.readAt == nil && $0.isDelivered(at: date) }.count
    }
    func elapsedReminders(at date: Date) -> [Reminder] {
        reminders.filter { $0.due <= date }.sorted { $0.due == $1.due ? $0.id < $1.id : $0.due > $1.due }
    }
    init() {}
    enum CodingKeys: String, CodingKey { case advice, reminders, date, voiceEnabled, voiceRecordOnly, recentVoiceDrafts, voiceState, voiceConfirmationUntil, voiceConfirmationDraftID }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        voiceEnabled = try c.decodeIfPresent(Bool.self, forKey: .voiceEnabled) ?? false
        voiceRecordOnly = try c.decodeIfPresent(Bool.self, forKey: .voiceRecordOnly) ?? false
        recentVoiceDrafts = try c.decodeIfPresent([VoiceDraft].self, forKey: .recentVoiceDrafts) ?? []
        voiceConfirmationDraftID = try c.decodeIfPresent(UUID.self, forKey: .voiceConfirmationDraftID)
        voiceConfirmationUntil = try c.decodeIfPresent(Date.self, forKey: .voiceConfirmationUntil)
        voiceState = try c.decodeIfPresent(LedgerWidgetVoiceState.self, forKey: .voiceState)
        advice = try c.decodeIfPresent([Advice].self, forKey: .advice) ?? []
        reminders = try c.decodeIfPresent([Reminder].self, forKey: .reminders) ?? []
        date = try c.decodeIfPresent(Date.self, forKey: .date) ?? .distantPast
    }
}

struct SharedDashboardStore {
    static let kind = "QoriNextPrayer"
    static let shared: Self = {
        #if os(iOS)
        let root = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.uz.namozvaqti.Qori")
        return Self(directory: root?.appendingPathComponent("Library/Application Support/Dashboard", isDirectory: true))
        #else
        return Self(directory: nil)
        #endif
    }()
    let directory: URL?
    func widgetAppearance() -> WidgetAppearance { read("appearance", as: WidgetAppearance.self) ?? .system }
    func saveWidgetAppearance(_ value: WidgetAppearance) throws { try write(value, name: "appearance") }
    func preferences() -> MenuPreferences { read("menus", as: MenuPreferences.self) ?? MenuPreferences() }
    func savePreferences(_ value: MenuPreferences) throws { try write(value, name: "menus") }
    func selection() -> AppModule { preferences().selected(read("cursor", as: AppModule.self)) }
    func select(_ value: AppModule) throws { try write(preferences().selected(value), name: "cursor") }
    func advance(_ step: Int) throws { try select(preferences().next(after: selection(), step: step)) }
    func snapshot() -> DashboardSnapshot { read("snapshot", as: DashboardSnapshot.self) ?? DashboardSnapshot() }
    private struct StoredSnapshot: Decodable {
        let value: DashboardSnapshot
        let needsMigration: Bool
        private enum LegacyKeys: String, CodingKey { case finance, surahCount }
        init(from decoder: Decoder) throws {
            let legacy = try decoder.container(keyedBy: LegacyKeys.self)
            needsMigration = legacy.contains(.finance) || legacy.contains(.surahCount)
            if needsMigration {
                value = (try? DashboardSnapshot(from: decoder)) ?? DashboardSnapshot()
            } else {
                value = try DashboardSnapshot(from: decoder)
            }
        }
    }
    @discardableResult func saveSnapshot(_ value: DashboardSnapshot) throws -> Bool {
        try updateSnapshot { $0 = value }
    }
    @discardableResult func updateSnapshot(_ update: (inout DashboardSnapshot) -> Void) throws -> Bool {
        let stored = read("snapshot", as: StoredSnapshot.self)
        let old = stored?.value ?? DashboardSnapshot()
        var new = old
        update(&new)
        new.date = old.date
        guard new != old || stored?.needsMigration == true else { return false }
        new.date = Date()
        try write(new, name: "snapshot")
        return true
    }
    private func read<T: Decodable>(_ name: String, as type: T.Type) -> T? {
        guard let file = directory?.appendingPathComponent(name + ".json"), let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
    private func write<T: Encodable>(_ value: T, name: String) throws {
        guard let directory else { throw CocoaError(.fileNoSuchFile) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(value)
        #if os(iOS)
        try data.write(to: directory.appendingPathComponent(name + ".json"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try data.write(to: directory.appendingPathComponent(name + ".json"), options: .atomic)
        #endif
    }
}
