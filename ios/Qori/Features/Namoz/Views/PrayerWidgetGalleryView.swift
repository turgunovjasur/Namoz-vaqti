import SwiftUI
import WidgetKit
import UIKit

struct WidgetGalleryView: View {
    @EnvironmentObject private var menus: MenuStore
    @State private var module: AppModule = .namoz
    @State private var size: WidgetSize = .medium
    @State private var examples = false
    @State private var appearance = SharedDashboardStore.shared.widgetAppearance()
    @State private var appearanceSaveFailed = false
    @Environment(\.colorScheme) private var appColorScheme
    private var previewColorScheme: ColorScheme {
        // The app can force its own theme; System widgets follow the device instead.
        let style = UIScreen.main.traitCollection.userInterfaceStyle
        let system: ColorScheme = style == .unspecified ? appColorScheme : style == .dark ? .dark : .light
        return appearance.colorScheme(system: system)
    }
    private var modules: [AppModule] { WidgetCatalog.modules.filter { menus.preferences.contains($0) } }
    var body: some View {
        Form {
            if modules.isEmpty {
                Section {
                    Text("Vidjetlar uchun Namoz, Hisob, Eslatmalar yoki Nasihat bo‘limini yoqing.")
                        .foregroundStyle(.secondary)
                }.listRowBackground(Palette.card)
            } else {
                Section("Vidjetni tanlash") {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 4) { moduleChoices }
                        VStack(alignment: .leading, spacing: 2) { moduleChoices }
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 4) { sizeChoices }
                        VStack(alignment: .leading, spacing: 2) { sizeChoices }
                    }
                    Toggle("Namunaviy ma’lumotlar", isOn: $examples)
                        .accessibilityIdentifier("widgets.examples")
                }.listRowBackground(Palette.card)

                Section {
                    Group {
                        if examples || module == .hisob {
                            preview(entry: entry(at: Date()))
                        } else {
                            TimelineView(.everyMinute) { tick in
                                preview(entry: entry(at: tick.date))
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
                if module == .hisob {
                    Section {
                        Button { menus.open(WidgetCatalog.addEntryURL) } label: {
                            Label("Hisob qo‘shish", systemImage: "plus")
                        }.accessibilityIdentifier("widgets.hisob.add")
                    }.listRowBackground(Palette.card)
                }

                Section {
                    Picker("Rang rejimi", selection: Binding(get: { appearance }, set: saveAppearance)) {
                        ForEach(WidgetAppearance.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }.pickerStyle(.menu).accessibilityIdentifier("widgets.appearance")
                } header: {
                    Text("Barcha vidjetlar")
                } footer: {
                    if appearance == .system { Text("Ranglar iPhone ko‘rinishiga moslashadi.") }
                }.listRowBackground(Palette.card)

                Section {
                    DisclosureGroup("Bosh ekranga qo‘shish") {
                        Text("1. iPhone bosh ekranidagi bo‘sh joyni bosib turing.")
                        Text("2. Tahrirlash → Vidjet qo‘shish → Yordamchi bo‘limini oching.")
                        Text("3. \(module == .hisob ? "Hisob qo‘shish" : module.title) va \(size.title.lowercased()) o‘lchamni tanlang.")
                    }
                }.listRowBackground(Palette.card)
            }
        }
        .groupedPageSpacing().scrollContentBackground(.hidden).background(Palette.paper)
        .menuHeader("Vidjetlar")
        .toolbar(.hidden, for: .tabBar)
        .onAppear { if !modules.contains(module), let first = modules.first { module = first } }
        .onChange(of: module) { value in
            if !WidgetCatalog.sizes(for: value).contains(size) { size = .medium }
        }
        .alert("Ko‘rinish saqlanmadi", isPresented: $appearanceSaveFailed) {
            Button("Yopish", role: .cancel) {}
        } message: { Text("Vidjetlar ko‘rinishini saqlab bo‘lmadi. Qayta urinib ko‘ring.") }
    }
    private func saveAppearance(_ value: WidgetAppearance) {
        guard value != appearance else { return }
        do {
            try SharedDashboardStore.shared.saveWidgetAppearance(value)
            appearance = value
            for module in WidgetCatalog.modules {
                WidgetCenter.shared.reloadTimelines(ofKind: WidgetCatalog.kind(for: module))
            }
        } catch { appearanceSaveFailed = true }
    }
    private var moduleChoices: some View {
        ForEach(modules) { candidate in
            Button { module = candidate } label: { chip(candidate.title, selected: module == candidate) }
                .buttonStyle(.plain)
                .accessibilityAddTraits(module == candidate ? .isSelected : [])
                .accessibilityIdentifier("widgets.module." + candidate.rawValue)
        }
    }
    private var sizeChoices: some View {
        ForEach(WidgetCatalog.sizes(for: module)) { candidate in
            Button { size = candidate } label: { chip(candidate.title, selected: size == candidate) }
                .buttonStyle(.plain)
                .accessibilityAddTraits(size == candidate ? .isSelected : [])
                .accessibilityIdentifier("widgets.size." + candidate.rawValue)
        }
    }
    private func chip(_ text: String, selected: Bool) -> some View {
        Text(text).font(.subheadline.weight(.semibold)).fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 9).padding(.vertical, 6)
            .foregroundStyle(selected ? .white : Palette.green)
            .background(selected ? Palette.buttonGreen : Palette.green.opacity(0.07), in: Capsule())
            .frame(minHeight: AppControl.minimumHeight).contentShape(Rectangle())
    }
    private func entry(at now: Date) -> DashboardEntry {
        if examples { return .example(for: module) }
        let settings = WidgetSettings.read()
        var rows: [PrayerWidgetRow] = []
        if module == .namoz, let settings {
            for offset in 0..<3 {
                let date = PrayerClock.calendar.date(byAdding: .day, value: offset, to: now)!
                if let day = try? PrayerMonth.cached(slug: settings.slug, date: date)?.day(date) {
                    rows += PrayerWidgetSnapshot.rows(day: day, date: date, offsets: settings.offsets)
                }
            }
        }
        let snapshot = PrayerWidgetSnapshot(date: now, region: settings?.regionName ?? "", rows: rows)
        return DashboardEntry(date: now, module: module, enabled: menus.preferences.enabled,
                              dashboard: SharedDashboardStore.shared.snapshot(), prayer: snapshot)
    }
    private func preview(entry: DashboardEntry) -> some View {
        DashboardWidgetContent(entry: entry, family: size.family, liveCountdown: false)
            .allowsHitTesting(false)
            .padding(16)
            .frame(width: size == .small ? 170 : nil, height: size == .large ? 364 : 170)
            .background(WidgetPalette(colorScheme: previewColorScheme).background(for: entry), in: RoundedRectangle(cornerRadius: 24))
            .shadow(color: .black.opacity(0.06), radius: 8, y: 4)
            .environment(\.colorScheme, previewColorScheme)
    }
}
