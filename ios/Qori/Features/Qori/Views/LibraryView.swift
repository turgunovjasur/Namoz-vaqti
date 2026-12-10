import SwiftUI

struct LibraryView: View {
    private enum Destination: Hashable {
        case vird, saved
        case reader(Int, Int?)
        case assignment(UUID, ClosedRange<Int>)
    }
    @EnvironmentObject private var virdNotifications: VirdNotifications
    @EnvironmentObject private var vird: VirdStore
    @EnvironmentObject private var menus: MenuStore
    @State private var path: [Destination] = []
    @AppStorage("qori.selected") private var savedIDs = ""
    @State private var library: [Surah] = []
    @State private var loadFailed = false
    @State private var search = ""
    @State private var adding = false
    @State private var openAfterSearch: Int?
    @AppStorage("qori.lastVerse", store: .qoriReading) private var lastVerse = ""
    @State private var settings = false
    private var selected: Set<Int> { Set(savedIDs.split(separator: ",").compactMap { Int($0) }) }

    private var filteredSurahs: [Surah] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return library }
        if let number = Int(query) { return library.filter { $0.id == number } }
        return library.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if loadFailed {
                    Text("Qur’on matnini ochib bo‘lmadi.")
                } else if library.isEmpty {
                    ProgressView("Suralar yuklanmoqda…")
                } else {
                    libraryContent
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Palette.paper)
            .menuHeader(AppModule.qori.title, module: .qori)
            .navigationDestination(for: Destination.self) { destination in
                switch destination {
                case let .reader(id, verse):
                    if let surah = library.first(where: { $0.id == id }) {
                        ReaderView(surah: surah, initialVerse: verse)
                    }
                case .saved: SavedVersesView(library: library)
                case .vird: VirdView(library: library)
                case let .assignment(id, pages): VirdReaderView(library: library, pages: pages, planID: id)
                }
            }
            .toolbar {
                AppToolbarActions {
                    NavigationLink(value: Destination.saved) {
                        Image(systemName: "bookmark").appIconTarget()
                    }
                    .accessibilityLabel("Saqlangan oyatlar")
                    .accessibilityIdentifier("qori.saved")
                    .disabled(library.isEmpty)
                    Button { settings = true } label: { ModuleSettingsIcon(module: .qori) }
                }
            }
            .sheet(isPresented: $settings) { ReaderSettings(preview: Array(library.first?.verses.prefix(3) ?? [])) }
            .sheet(isPresented: $adding, onDismiss: {
                search = ""
                if let id = openAfterSearch {
                    openAfterSearch = nil
                    path.append(.reader(id, nil))
                }
            }) {
                NavigationStack {
                    List(filteredSurahs) { s in
                        HStack {
                            Button {
                                openAfterSearch = s.id
                                adding = false
                            } label: {
                                SurahLabel(surah: s).frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .accessibilityIdentifier("qori.open.\(s.id)")
                            Button {
                                InputKeyboard.dismiss()
                                var ids = selected
                                if ids.contains(s.id) { ids.remove(s.id) } else { ids.insert(s.id) }
                                savedIDs = ids.sorted().map(String.init).joined(separator: ",")
                            } label: {
                                Image(systemName: selected.contains(s.id) ? "checkmark.circle.fill" : "plus.circle")
                                    .foregroundStyle(Palette.green).appIconTarget()
                            }
                            .accessibilityLabel("\(s.name), \(selected.contains(s.id) ? "tanlanganlardan olish" : "tanlanganlarga qo‘shish")")
                            .accessibilityIdentifier("qori.selection.\(s.id)")
                            .accessibilityValue(selected.contains(s.id) ? "Tanlangan" : "Tanlanmagan")
                        }
                        .buttonStyle(.plain)
                        .listRowInsets(AppControl.formInsets)
                        .listRowBackground(Palette.card)
                    }
                    .groupedPageSpacing().scrollContentBackground(.hidden).background(Palette.paper)
                    .overlay {
                        if filteredSurahs.isEmpty && !search.isEmpty {
                            EmptySearchResult(title: "Sura topilmadi", query: $search)
                                .padding(AppSpacing.pageInset)
                        }
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Sura nomi yoki raqami")
                    .formHeader("Barcha suralar", hasTrailingAction: false)
                    .toolbar { SheetCloseAction { adding = false } }
                }.tint(Palette.green)
            }
            .task {
                guard library.isEmpty, !loadFailed else { return }
                do {
                    guard let directory = Bundle.main.resourceURL else { throw Quran.LoadError.missingResource("bundle") }
                    library = try await Task.detached { try Quran.load(from: directory) }.value
                } catch { loadFailed = true }
            }
            .onChange(of: virdNotifications.openedPages) { _ in followVirdLink() }
            .onChange(of: menus.pendingVird) { _ in followVirdLink() }
            .onChange(of: library.count) { _ in followVirdLink() }
            .onAppear { followVirdLink() }
        }
    }

    private var libraryContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.sectionGap) {
                VStack(spacing: AppSpacing.cardGap) {
                    if let saved = resumeLocation {
                        NavigationLink(value: Destination.reader(saved.surah.id, saved.verse)) {
                            readingCard("Davom etish", subtitle: "\(saved.surah.name) · \(saved.verse)-oyat", titleFont: .headline)
                        }
                        .accessibilityIdentifier("qori.resume")
                    }
                    NavigationLink(value: Destination.vird) {
                        readingCard("Xatm rejasi", subtitle: vird.plan == nil ? "Kunlik sahifalar sonini tanlang" : "Bugungi virdni ko‘rish",
                                    titleFont: .title3.bold())
                    }
                    .accessibilityIdentifier("qori.vird")
                }
                VStack(alignment: .leading, spacing: AppSpacing.headingGap) {
                    Text("Tanlangan suralar").font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary).accessibilityAddTraits(.isHeader)
                        .padding(.horizontal, AppSpacing.pageInset)
                    VStack(alignment: .leading, spacing: 0) {
                        Button { adding = true } label: {
                            Label("Barcha suralar", systemImage: "magnifyingglass")
                                .font(.body.weight(.semibold)).foregroundStyle(Palette.green)
                                .frame(maxWidth: .infinity, minHeight: AppControl.minimumHeight, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        ForEach(library.filter { selected.contains($0.id) }) { surah in
                            Divider()
                            NavigationLink(value: Destination.reader(surah.id, nil)) {
                                HStack {
                                    LabeledContent(surah.name, value: "\(surah.verses.count) oyat")
                                    disclosure
                                }
                                .frame(minHeight: AppControl.minimumHeight).contentShape(Rectangle())
                            }
                            .accessibilityIdentifier("qori.surah.\(surah.id)")
                        }
                    }
                    .padding(.horizontal, AppSpacing.pageInset)
                    .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                }
            }
            .padding(AppSpacing.pageInset)
            .buttonStyle(.plain)
        }
    }

    private func readingCard(_ title: String, subtitle: String, titleFont: Font) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(titleFont).foregroundStyle(Palette.ink)
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            disclosure
        }
        .padding(.horizontal, AppSpacing.pageInset).padding(.vertical, 12)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
        .contentShape(Rectangle())
    }

    private var disclosure: some View {
        Image(systemName: "chevron.right").font(.caption.weight(.semibold))
            .foregroundStyle(.secondary).accessibilityHidden(true)
    }

    private var resumeLocation: (surah: Surah, verse: Int)? {
        let parts = lastVerse.split(separator: ":")
        guard parts.count == 2, let id = Int(parts[0]), let verse = Int(parts[1]),
              let surah = library.first(where: { $0.id == id }),
              (1...surah.verses.count).contains(verse) else { return nil }
        return (surah, verse)
    }

    private func followVirdLink() {
        guard !library.isEmpty else { return }
        if let pages = virdNotifications.openedPages, let id = virdNotifications.openedPlanID {
            path = [.vird, .assignment(id, pages)]
            virdNotifications.openedPages = nil
        } else if menus.pendingVird {
            path = [.vird]
        } else {
            return
        }
        settings = false
        openAfterSearch = nil
        adding = false
        menus.pendingVird = false
    }
}

private struct SurahLabel: View {
    let surah: Surah
    var body: some View {
        HStack(spacing: 14) {
            Text(String(format: "%02d", surah.id)).font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary).frame(minWidth: 32, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                Text(surah.name).font(.body.weight(.medium)).foregroundStyle(Palette.ink)
                Text("\(surah.verses.count) oyat").font(.caption).foregroundStyle(.secondary)
            }
        }.padding(.vertical, 6)
    }
}
