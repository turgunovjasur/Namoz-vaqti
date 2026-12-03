import SwiftUI
import WidgetKit

extension WidgetAppearance {
    func colorScheme(system: ColorScheme) -> ColorScheme {
        switch self {
        case .system: return system
        case .light: return .light
        case .dark: return .dark
        }
    }
}

struct WidgetPalette {
    let colorScheme: ColorScheme
    var background: Color {
        colorScheme == .dark ? Color(red: 0.055, green: 0.08, blue: 0.07) : .white
    }
    var ink: Color {
        colorScheme == .dark ? Color(red: 0.90, green: 0.94, blue: 0.91) : Color(red: 0.10, green: 0.13, blue: 0.12)
    }
    var green: Color {
        colorScheme == .dark ? Color(red: 0.43, green: 0.82, blue: 0.64) : Color(red: 0.02, green: 0.38, blue: 0.27)
    }
}

struct DashboardEntry: TimelineEntry {
    let date: Date
    let module: AppModule
    let enabled: [AppModule]
    let dashboard: DashboardSnapshot
    let prayer: PrayerWidgetSnapshot
    var appearance: WidgetAppearance = .system
    static var example: Self { example(for: .namoz) }
    static func example(for module: AppModule, appearance: WidgetAppearance = .system) -> Self {
        let prayer = PrayerWidgetSnapshot.example
        var data = DashboardSnapshot()
        data.advice = [
            .init(title: "Yaxshi so‘z", text: "Bugun bir kishiga samimiy yaxshi so‘z ayting. Kichik e’tibor ham insonning ko‘nglini ko‘taradi.", due: prayer.date.addingTimeInterval(-60)),
            .init(title: "Vaqtni qadrlash", text: "Muhim ish uchun bugun ozgina vaqt ajrating.", due: prayer.date.addingTimeInterval(-3600))
        ]
        data.reminders = [
            .init(id: "preview-1", title: "Kitob o‘qish", note: "10 sahifa mutolaa qiling.", due: prayer.date.addingTimeInterval(-1800)),
            .init(id: "preview-2", title: "Tushlik tanaffusi", note: "Biroz dam oling.", due: prayer.date.addingTimeInterval(-7200)),
            .init(id: "preview-3", title: "Onamga qo‘ng‘iroq", note: "Hol-ahvol so‘rash.", due: prayer.date.addingTimeInterval(-14400)),
            .init(id: "preview-4", title: "Kun rejasi", note: "Bugungi ishlarni ko‘rib chiqing.", due: prayer.date.addingTimeInterval(-21600))
        ]
        return Self(date: prayer.date, module: module, enabled: WidgetCatalog.modules, dashboard: data, prayer: prayer, appearance: appearance)
    }
}

extension WidgetSize {
    var family: WidgetFamily { switch self { case .small: return .systemSmall; case .medium: return .systemMedium; case .large: return .systemLarge } }
}

struct DashboardWidgetContent: View {
    let entry: DashboardEntry
    let family: WidgetFamily
    /// Galleries use their supplied date; actual widgets use system-driven text.
    var liveCountdown = true
    @Environment(\.colorScheme) private var colorScheme
    private var palette: WidgetPalette { WidgetPalette(colorScheme: colorScheme) }
    private var green: Color { palette.green }
    private var ink: Color { palette.ink }
    private var small: Bool { family == .systemSmall }
    private var large: Bool { family == .systemLarge }
    private var allowed: Bool { entry.enabled.contains(entry.module) && WidgetCatalog.modules.contains(entry.module) }

    var body: some View {
        VStack(alignment: .leading, spacing: small ? 8 : 10) {
            header
            if !allowed {
                Spacer(minLength: 0)
                Text("Bo‘lim o‘chirilgan").font(.subheadline).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            } else {
                switch entry.module {
                case .namoz: prayer
                case .hisob: addEntry
                case .eslatmalar: reminders.privacySensitive()
                case .nasihat: advice.privacySensitive()
                case .qori: EmptyView()
                }
            }
        }
        .foregroundStyle(ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("widget.\(entry.module.rawValue).\(small ? "small" : large ? "large" : "medium")")
    }
    private var header: some View {
        HStack(spacing: 6) {
            Image(systemName: entry.module == .namoz ? "moon" : entry.module == .nasihat ? "book" : entry.module.icon)
            Text(entry.module.title).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            if entry.module == .namoz && !small && allowed {
                Label(entry.prayer.region, systemImage: "mappin.and.ellipse")
                    .font(.caption).foregroundStyle(green.opacity(0.75)).lineLimit(1).minimumScaleFactor(0.7)
            }
        }.font(.system(size: 16, weight: .semibold)).foregroundStyle(green)
    }
    @ViewBuilder private var prayer: some View {
        if let next = entry.prayer.upcoming.first {
            if small {
                Label(entry.prayer.region, systemImage: "mappin.and.ellipse")
                    .font(.caption).foregroundStyle(green.opacity(0.75)).lineLimit(1).minimumScaleFactor(0.7)
                Divider()
                Spacer(minLength: 0)
            }
            prayerTime(next, size: small ? 44 : 52)
                .frame(maxWidth: .infinity)
            if small { Spacer(minLength: 0) }
            if large {
                Divider()
                VStack(spacing: 2) {
                    ForEach(entry.prayer.today) { row in
                        let isNext = row.id == next.id
                        HStack {
                            Text(row.prayer.rawValue).fontWeight(isNext ? .semibold : .regular)
                            Spacer()
                            Text(PrayerClock.time(row.time)).fontWeight(.semibold).monospacedDigit()
                        }
                        .font(.system(size: 16))
                        .padding(.horizontal, 7)
                        .frame(maxHeight: .infinity)
                        .background(isNext ? green.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 6))
                    }
                }
            }
        } else {
            Spacer(minLength: 0)
            Text("Jadvalni yuklash uchun Namoz bo‘limini oching.").font(.caption).foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
    }
    private func prayerTime(_ next: PrayerWidgetRow, size: CGFloat) -> some View {
        VStack(spacing: 3) {
            Text(next.prayer.rawValue).font(.system(size: small ? 20 : 22, weight: .semibold))
            Text(PrayerClock.time(next.time)).font(.system(size: size, weight: .bold)).monospacedDigit()
                .foregroundStyle(green).lineLimit(1).minimumScaleFactor(0.7)
            if !small {
                countdown(until: next.time)
                    .font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .accessibilityIdentifier("widget.countdown")
            }
            if !PrayerClock.calendar.isDate(next.day, inSameDayAs: entry.date) { Text("Ertaga").font(.caption2).foregroundStyle(.secondary) }
        }
    }
    @ViewBuilder private func countdown(until end: Date) -> some View {
        if #available(iOS 18.0, *), liveCountdown {
            let format = WidgetCountdown.format
            let duration = Text(.dateRange(endingAt: WidgetCountdown.roundedEnd(end)), format: format)
            Text("Qoldi: \(duration)")
                .environment(\.locale, format.locale)
        } else {
            Text("Qoldi: \(WidgetCountdown.label(until: end, at: entry.date))")
        }
    }
    private var addEntry: some View {
        Group {
            if small {
                VStack(spacing: 9) {
                    Spacer(minLength: 0)
                    Image(systemName: "plus").font(.system(size: 32, weight: .medium))
                        .frame(width: 52, height: 52).background(green.opacity(0.10), in: Circle())
                    Text("Yozuv qo‘shish").font(.system(size: 17, weight: .semibold)).multilineTextAlignment(.center)
                    Spacer(minLength: 0)
                }.frame(maxWidth: .infinity)
            } else {
                VStack {
                    Spacer(minLength: 0)
                    HStack(spacing: 14) {
                        Image(systemName: "plus").font(.system(size: 28, weight: .medium))
                        Text("Yozuv qo‘shish").font(.system(size: 20, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    }.frame(maxWidth: .infinity).padding(.vertical, 18)
                        .background(green.opacity(0.10), in: RoundedRectangle(cornerRadius: 16))
                    Spacer(minLength: 0)
                }
            }
        }.foregroundStyle(green).accessibilityLabel("Yozuv qo‘shish")
    }
    @ViewBuilder private var reminders: some View {
        let items = entry.dashboard.elapsedReminders(at: entry.date)
        if items.isEmpty { emptyBook(icon: "bell.slash", label: "Vaqti o‘tgan eslatma yo‘q") }
        else if large {
            Text("Oxirgi eslatmalar").font(.caption).foregroundStyle(.secondary)
            ForEach(Array(items.prefix(4))) { item in
                if item.id != items.first?.id { Divider() }
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(PrayerClock.time(item.due)).font(.system(size: 17, weight: .semibold)).monospacedDigit()
                        if !PrayerClock.calendar.isDate(item.due, inSameDayAs: entry.date) {
                            Text(dayLabel(item.due)).font(.caption2).foregroundStyle(.secondary)
                        }
                    }.frame(width: 55, alignment: .leading)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.title).font(.system(size: 16, weight: .semibold)).lineLimit(2)
                        if !item.note.isEmpty { Text(item.note).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(2) }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.frame(maxHeight: .infinity, alignment: .top)
            }
        } else if let item = items.first {
            Spacer(minLength: 0)
            Text("\(dayLabel(item.due)), \(PrayerClock.time(item.due))").font(.caption).foregroundStyle(.secondary)
            Text(item.title).font(.system(size: small ? 20 : 22, weight: .bold)).lineLimit(small ? 3 : 2)
            if !small && !item.note.isEmpty { Text(item.note).font(.system(size: 14)).foregroundStyle(.secondary).lineLimit(2) }
            Spacer(minLength: 0)
        }
    }
    @ViewBuilder private var advice: some View {
        let items = entry.dashboard.deliveredAdvice(at: entry.date)
        if small {
            let count = entry.dashboard.unreadAdviceCount(at: entry.date)
            if count == 0 { emptyBook(icon: "book", label: "Yangi nasihat yo‘q") }
            else {
                Spacer(minLength: 0)
                Text("\(count) ta").font(.system(size: 44, weight: .bold)).foregroundStyle(green)
                    .lineLimit(1).minimumScaleFactor(0.65).frame(maxWidth: .infinity)
                    .accessibilityLabel("\(count) ta o‘qilmagan nasihat")
                Spacer(minLength: 0)
            }
        } else if items.isEmpty { emptyBook(icon: "book", label: "Nasihat yo‘q") }
        else if large {
            Text("So‘nggi nasihatlar").font(.caption).foregroundStyle(.secondary)
            ForEach(Array(items.prefix(3).enumerated()), id: \.offset) { index, item in
                if index > 0 { Divider() }
                adviceText(item, lines: 3).frame(maxHeight: .infinity, alignment: .top)
            }
        } else if let item = items.first { adviceText(item, lines: 3) }
    }
    private func adviceText(_ item: DashboardSnapshot.Advice, lines: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(dayLabel(item.due)), \(PrayerClock.time(item.due))").font(.caption2).foregroundStyle(.secondary)
            Text(item.title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
            Text(item.text).font(.system(size: 14)).lineLimit(lines).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private func emptyBook(icon: String, label: String) -> some View {
        VStack {
            Spacer(minLength: 0)
            Image(systemName: icon).font(.system(size: 44, weight: .light)).foregroundStyle(green.opacity(0.55))
                .accessibilityLabel(label)
            Spacer(minLength: 0)
        }.frame(maxWidth: .infinity)
    }
    private func dayLabel(_ date: Date) -> String {
        if PrayerClock.calendar.isDate(date, inSameDayAs: entry.date) { return "Bugun" }
        if PrayerClock.calendar.isDate(date, inSameDayAs: entry.date.addingTimeInterval(-86400)) { return "Kecha" }
        let f = DateFormatter(); f.timeZone = PrayerClock.calendar.timeZone; f.locale = Locale(identifier: "uz_Latn_UZ"); f.dateFormat = "d-MMMM"
        return f.string(from: date)
    }
}
