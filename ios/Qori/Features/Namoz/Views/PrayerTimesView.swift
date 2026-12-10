import SwiftUI

struct PrayerTimesView: View {
    @AppStorage("namoz.region") private var regionID = "Toshkent"
    @AppStorage(PrayerPreferences.key) private var preferenceData = Data()
    @EnvironmentObject private var alerts: PrayerAlerts
    @State private var editingPrayer: Prayer?
    private var preferences: PrayerPreferences { PrayerPreferences(data: preferenceData) }
    @State private var choosingRegion = false
    @State private var retry = 0
    @State private var loadedKey = ""
    @State private var failedKey = ""
    @State private var today: PrayerDay?
    @State private var todayIsSaved = false
    @State private var tomorrow: PrayerDay?
    @State private var tomorrowFailed = false

    private var region: PrayerRegion? {
        PrayerGroup.catalog.lazy.flatMap(\.regions).first { $0.id == regionID } ?? PrayerGroup.catalog.first?.regions.first
    }

    var body: some View {
        NavigationStack {
            TimelineView(.everyMinute) { tick in
                if let region {
                    let now = tick.date
                    let key = region.slug + PrayerClock.day(now)
                    ScrollView {
                        VStack(alignment: .leading, spacing: AppSpacing.cardGap) {
                            Button { choosingRegion = true } label: {
                                HStack {
                                    Label("Hudud", systemImage: "location")
                                    Spacer()
                                    Text(region.name).fontWeight(.semibold)
                                    Image(systemName: "chevron.down").font(.caption.weight(.semibold))
                                        .foregroundStyle(Palette.green)
                                }
                                .padding(14).contentShape(Rectangle())
                                .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                            }.buttonStyle(.plain).accessibilityIdentifier("namoz.region")
                            if loadedKey == key, let today {
                                let following = PrayerClock.tomorrow(now)
                                let upcoming = today.nextPrayer(on: now, after: now, preferences: preferences)
                                    ?? tomorrow?.nextPrayer(on: following, after: now, preferences: preferences)
                                if let (next, target) = upcoming {
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text(PrayerClock.calendar.isDate(now, inSameDayAs: target) ? "Keyingi namoz" : "Keyingi namoz · Ertaga")
                                            .font(.subheadline)
                                        ViewThatFits(in: .horizontal) {
                                            HStack(alignment: .firstTextBaseline, spacing: 16) {
                                                nextTime(target)
                                                Spacer(minLength: 0)
                                                Text(next.rawValue).font(.title.bold()).fixedSize()
                                            }
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(next.rawValue).font(.headline)
                                                nextTime(target)
                                            }
                                        }
                                        Label(PrayerClock.remaining(until: target, from: now), systemImage: "clock")
                                            .font(.subheadline).monospacedDigit()
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading).padding(18)
                                    .foregroundStyle(.white).background(Palette.buttonGreen, in: RoundedRectangle(cornerRadius: AppRadius.card))
                                    .accessibilityElement(children: .combine)
                                } else if tomorrowFailed {
                                    retryButton("Ertangi bomdod vaqtini olishning imkoni bo‘lmadi.")
                                } else { ProgressView("Ertangi jadval yuklanmoqda…") }
                                VStack(alignment: .leading, spacing: AppSpacing.headingGap) {
                                    HStack {
                                        Text("Bugungi jadval").font(.title3.bold())
                                        Spacer()
                                        Text(PrayerClock.day(now)).font(.subheadline).foregroundStyle(.secondary)
                                    }
                                    VStack(spacing: 0) {
                                        ForEach(Prayer.allCases) { item in
                                            Button { editingPrayer = item } label: {
                                                HStack {
                                                    Image(systemName: item.icon).frame(width: 24).foregroundStyle(Palette.green)
                                                    Text(item.rawValue)
                                                    Spacer()
                                                    if preferences[item].reminder > 0 || preferences[item].signal != .off {
                                                        Image(systemName: "bell.fill").font(.caption).foregroundStyle(Palette.green)
                                                            .accessibilityLabel("Eslatma yoqilgan")
                                                    }
                                                    Text(PrayerClock.time(today.instant(item, on: now, offset: preferences[item].offset)))
                                                        .bold().monospacedDigit()
                                                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                                                }.padding(14).contentShape(Rectangle())
                                            }.buttonStyle(.plain)
                                            if item != .xufton { Divider().padding(.horizontal) }
                                        }
                                    }.background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                                }
                                VStack(alignment: .leading, spacing: 6) {
                                    Link("Manba · namoz-vaqti.uz", destination: URL(string: "https://namoz-vaqti.uz/")!)
                                        .foregroundStyle(Palette.green)
                                    Label(todayIsSaved ? "Jadval internetsiz ham ochiladi." :
                                          "Jadvalni telefonga saqlab bo‘lmadi.",
                                          systemImage: todayIsSaved ? "checkmark.circle" : "exclamationmark.triangle")
                                        .foregroundStyle(.secondary)
                                }.font(.footnote)
                            } else if failedKey == key {
                                retryButton("Bu hudud va sana uchun jadval telefonda saqlanmagan. Yuklash uchun internetga ulanib, qayta urining.")
                            } else { ProgressView("Jadval yuklanmoqda…") }
                            if preferences.hasAlerts, let coverage = alerts.coverage,
                               coverage.regionID == region.id, coverage.preferences == preferenceData {
                                VStack(alignment: .leading, spacing: 4) {
                                    if Prayer.allCases.contains(where: { preferences[$0].usesNotifications }) {
                                        coverageText("Oxirgi rejalashtirilgan xabar", date: coverage.notification, now: now)
                                    }
                                    if Prayer.allCases.contains(where: { preferences[$0].signal == .alarm }) {
                                        if coverage.alarmReadFailed {
                                            Text("Uyg‘otuvchi signallar jadvalini tekshirib bo‘lmadi.")
                                        } else {
                                            coverageText("Oxirgi uyg‘otuvchi signal", date: coverage.alarm, now: now)
                                        }
                                    }
                                    Text("Keyingi kunlar uchun ilovani vaqti-vaqti bilan oching.")
                                }.font(.footnote).foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(14)
                                .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                            }
                            if let issue = alerts.issue {
                                VStack(alignment: .leading) {
                                    Text(issue).font(.footnote)
                                    Button("Qayta urinish") { alerts.refresh(region: region, data: preferenceData, date: now) }
                                }
                            }
                        }.padding(AppSpacing.pageInset)
                    }.task(id: "\(key)/\(retry)") { await load(region: region, date: now, key: key) }
                } else { Text("Hududlar ro‘yxatini ochib bo‘lmadi.") }
            }
            .background(Palette.paper).foregroundStyle(Palette.ink)
            .menuHeader(AppModule.namoz.title, module: .namoz)
            .sheet(item: $editingPrayer) { prayer in
                if let today {
                    PrayerOptionsView(prayer: prayer, day: today, date: Date(), original: preferences[prayer]) { value in
                        var updated = preferences
                        updated[prayer] = value
                        preferenceData = try updated.encoded()
                    }
                }
            }
            .sheet(isPresented: $choosingRegion) { RegionPicker(regionID: $regionID) }
        }
    }

    private func nextTime(_ date: Date) -> some View {
        Text(PrayerClock.time(date)).font(.system(size: 52, weight: .bold))
            .monospacedDigit().fixedSize()
    }

    private func coverageText(_ title: String, date: Date?, now: Date) -> Text {
        if let date, date > now {
            return Text("\(title) · \(PrayerClock.day(date)) \(PrayerClock.time(date))")
        }
        return Text("\(title) · Hozircha yo‘q")
    }

    private func retryButton(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(message).font(.subheadline)
            Button("Qayta urinish") { retry += 1 }.fontWeight(.semibold)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(14)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
    }

    @MainActor
    private func load(region: PrayerRegion, date: Date, key: String) async {
        failedKey = ""
        tomorrowFailed = false
        do {
            let following = PrayerClock.tomorrow(date)
            if let saved = PrayerMonth.cached(slug: region.slug, date: date) {
                today = try saved.day(date)
                todayIsSaved = true
                tomorrow = try? saved.day(following)
                loadedKey = key
            }
            let month = try await PrayerMonth.load(slug: region.slug, date: date)
            try Task.checkCancellation()
            let day = try month.day(date)
            today = day
            todayIsSaved = isSaved(day, region: region, date: date)
            tomorrow = try? month.day(following)
            loadedKey = key
            if tomorrow == nil {
                do {
                    let nextMonth = try await PrayerMonth.load(slug: region.slug, date: following)
                    try Task.checkCancellation()
                    tomorrow = try nextMonth.day(following)
                } catch { if !Task.isCancelled { tomorrowFailed = true } }
            }
            // Download the next month before a month/year boundary, even early in this month.
            let monthStart = PrayerClock.calendar.dateInterval(of: .month, for: date)!.start
            let nextMonthDate = PrayerClock.calendar.date(byAdding: .month, value: 1, to: monthStart)!
            if PrayerClock.month(following) != PrayerClock.month(nextMonthDate) {
                _ = try? await PrayerMonth.load(slug: region.slug, date: nextMonthDate)
            }
        } catch { if !Task.isCancelled { failedKey = key; loadedKey = "" } }
    }

    private func isSaved(_ day: PrayerDay, region: PrayerRegion, date: Date) -> Bool {
        let saved = try? PrayerMonth.cached(slug: region.slug, date: date)?.day(date)
        return saved?.times == day.times
    }
}

private struct RegionPicker: View {
    @Binding var regionID: String
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    private var matchingGroups: [PrayerGroup] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return PrayerGroup.catalog.compactMap { group in
            if query.isEmpty || group.name.localizedCaseInsensitiveContains(query) { return group }
            let matches = group.regions.filter { $0.name.localizedCaseInsensitiveContains(query) }
            return matches.isEmpty ? nil : PrayerGroup(name: group.name, regions: matches)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if search.isEmpty {
                    Section("Viloyat yoki shahar") {
                        ForEach(PrayerGroup.catalog, id: \.name) { group in
                            NavigationLink {
                                DistrictPicker(group: group, regionID: regionID, select: select)
                            } label: {
                                Text(group.name).foregroundStyle(Palette.ink)
                            }
                        }
                    }.listRowBackground(Palette.card)
                } else {
                    let groups = matchingGroups
                    if groups.isEmpty {
                        EmptySearchResult(title: "Hudud topilmadi", query: $search).listRowBackground(Palette.card)
                    }
                    ForEach(groups, id: \.name) { group in
                        Section(group.name) {
                            ForEach(group.regions) { region in
                                RegionChoice(region: region, selected: region.id == regionID, select: select)
                            }
                        }.listRowBackground(Palette.card)
                    }
                }
            }
            .groupedPageSpacing().scrollContentBackground(.hidden).background(Palette.paper)
            .scrollDismissesKeyboard(.interactively)
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Viloyat, tuman yoki shahar")
            .formHeader("Hududni tanlang", hasTrailingAction: false)
            .toolbar { SheetCloseAction { dismiss() } }
        }
    }

    private func select(_ region: PrayerRegion) {
        regionID = region.id
        dismiss()
    }
}

private struct DistrictPicker: View {
    let group: PrayerGroup
    let regionID: String
    let select: (PrayerRegion) -> Void
    @State private var search = ""

    var body: some View {
        let regions = group.regions.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }
        List {
            Section("Tuman yoki shahar") {
                if regions.isEmpty {
                    EmptySearchResult(title: "Hudud topilmadi", query: $search)
                }
                ForEach(regions) { region in
                    RegionChoice(region: region, selected: region.id == regionID, select: select)
                }
            }.listRowBackground(Palette.card)
        }
        .groupedPageSpacing().scrollContentBackground(.hidden).background(Palette.paper)
        .scrollDismissesKeyboard(.interactively)
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Tuman yoki shahar")
        .menuHeader(group.name)
    }
}

private struct RegionChoice: View {
    let region: PrayerRegion
    let selected: Bool
    let select: (PrayerRegion) -> Void

    var body: some View {
        Button { select(region) } label: {
            HStack {
                Text(region.name).foregroundStyle(Palette.ink)
                Spacer()
                if selected { Image(systemName: "checkmark").foregroundStyle(Palette.green) }
            }.contentShape(Rectangle())
        }.accessibilityAddTraits(selected ? .isSelected : [])
    }
}
