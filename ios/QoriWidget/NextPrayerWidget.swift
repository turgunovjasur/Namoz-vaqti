import SwiftUI
import WidgetKit

struct Provider: TimelineProvider {
    var module: AppModule = .namoz
    var store = SharedDashboardStore.shared
    var now: () -> Date = Date.init
    var readSettings: () -> WidgetSettings? = { WidgetSettings.read() }
    var readMonth: (String, Date) -> PrayerMonth? = { PrayerMonth.cached(slug: $0, date: $1) }
    func placeholder(in context: Context) -> DashboardEntry { .example(for: module, appearance: store.widgetAppearance()) }
    func getSnapshot(in context: Context, completion: @escaping (DashboardEntry) -> Void) {
        if context.isPreview { completion(.example(for: module, appearance: store.widgetAppearance())) }
        else { Task { completion(await timeline().entries[0]) } }
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<DashboardEntry>) -> Void) {
        Task { completion(await timeline()) }
    }
    func timeline() async -> Timeline<DashboardEntry> {
        let now = now()
        let preferences = store.preferences()
        let settings = module == .namoz && preferences.contains(.namoz) ? readSettings() : nil
        var rows: [PrayerWidgetRow] = []
        var boundaries: Set<Date> = [now]
        if let settings {
            var month: PrayerMonth?
            for shift in 0..<3 {
                guard store.preferences().contains(.namoz) else { rows = []; break }
                let day = PrayerClock.calendar.date(byAdding: .day, value: shift, to: now)!
                if month?.meta.ym != PrayerClock.month(day) { month = readMonth(settings.slug, day) }
                if let schedule = try? month?.day(day) {
                    rows += PrayerWidgetSnapshot.rows(day: schedule, date: day, offsets: settings.offsets)
                }
                if shift > 0 { boundaries.insert(PrayerClock.calendar.startOfDay(for: day)) }
            }
        }
        let current = store.preferences()
        let appearance = store.widgetAppearance()
        let snapshot = current.contains(module) ? store.snapshot() : DashboardSnapshot()
        if !current.contains(.namoz) { rows = [] }
        if module == .namoz {
            for row in rows where row.time > now { boundaries.insert(row.time) }
            // On iOS 18+ Text(TimeDataSource) handles minute changes without reloads.
            // Older systems get bounded, OS-scheduled five-minute snapshots.
            if #unavailable(iOS 18) {
                for step in 1...72 { boundaries.insert(now.addingTimeInterval(Double(step * 300))) }
            }
        }
        if module == .nasihat { for item in snapshot.advice where item.due > now { boundaries.insert(item.due) } }
        if module == .eslatmalar { for item in snapshot.reminders where item.due > now { boundaries.insert(item.due) } }
        boundaries.insert(PrayerClock.calendar.startOfDay(for: PrayerClock.tomorrow(now)))
        let entries = boundaries.sorted().map { date in
            DashboardEntry(date: date, module: module, enabled: current.enabled, dashboard: snapshot,
                           prayer: PrayerWidgetSnapshot(date: date, region: settings?.regionName ?? "", rows: rows),
                           appearance: appearance)
        }
        return Timeline(entries: entries, policy: .after(now.addingTimeInterval(module == .namoz && rows.isEmpty ? 900 : 21600)))
    }
}

private struct DashboardWidgetView: View {
    let entry: DashboardEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var systemColorScheme
    private var colorScheme: ColorScheme { entry.appearance.colorScheme(system: systemColorScheme) }
    private var background: Color { WidgetPalette(colorScheme: colorScheme).background }
    private var destination: URL {
        entry.module == .hisob && entry.enabled.contains(.hisob) ? WidgetCatalog.addEntryURL : entry.module.url
    }
    var body: some View {
        Group {
            if #available(iOS 17, *) {
                DashboardWidgetContent(entry: entry, family: family).containerBackground(background, for: .widget)
            } else {
                DashboardWidgetContent(entry: entry, family: family).padding(16).background(background)
            }
        }.environment(\.colorScheme, colorScheme).widgetURL(destination)
    }
}

struct ModuleWidget: Widget {
    let module: AppModule
    init() { module = .namoz }
    init(module: AppModule) { self.module = module }
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetCatalog.kind(for: module), provider: Provider(module: module)) { entry in
            DashboardWidgetView(entry: entry)
        }
        .configurationDisplayName(module == .hisob ? "Hisob qo‘shish" : module.title)
        .description(description)
        .supportedFamilies(WidgetCatalog.sizes(for: module).map(\.family))
    }
    private var description: String {
        switch module {
        case .namoz: return "Keyingi namoz, qolgan vaqt va bugungi jadval."
        case .hisob: return "Summalarni ko‘rsatmasdan yangi hisob yozuvini qo‘shish."
        case .eslatmalar: return "Vaqti o‘tgan so‘nggi eslatmalarni o‘qing."
        case .nasihat: return "O‘qilmagan nasihatlar soni va so‘nggi parchalar."
        case .qori: return ""
        }
    }
}

#if !DASHBOARD_CHECKS
@main
#endif
struct YordamchiWidgets: WidgetBundle {
    var body: some Widget {
        ModuleWidget(module: .namoz)
        ModuleWidget(module: .hisob)
        ModuleWidget(module: .eslatmalar)
        ModuleWidget(module: .nasihat)
    }
}
