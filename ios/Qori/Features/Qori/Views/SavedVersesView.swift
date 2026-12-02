import SwiftUI

extension UserDefaults {
    static let qoriReading: UserDefaults = {
        #if DEBUG && targetEnvironment(simulator)
        if let session = ProcessInfo.processInfo.environment["VIRD_UI_TEST_SESSION"],
           let uuid = UUID(uuidString: session),
           let suite = UserDefaults(suiteName: "qori.bookmarks." + uuid.uuidString) { return suite }
        #endif
        return .standard
    }()
}

struct VerseBookmarks: DynamicProperty {
    @AppStorage("qori.savedVerses", store: .qoriReading) private var stored = ""

    var keys: [String] { stored.split(separator: ",").map(String.init) }

    static func key(_ verse: Verse) -> String { "\(verse.surahID):\(verse.id)" }

    func contains(_ verse: Verse) -> Bool { keys.contains(Self.key(verse)) }

    func save(_ verse: Verse) {
        guard !contains(verse) else { return }
        stored = ([Self.key(verse)] + keys).joined(separator: ",")
    }

    func remove(_ verse: Verse) {
        stored = keys.filter { $0 != Self.key(verse) }.joined(separator: ",")
    }
}

struct SavedVersesView: View {
    let library: [Surah]
    private var bookmarks = VerseBookmarks()

    var body: some View {
        List {
            if bookmarks.keys.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "bookmark").font(.largeTitle)
                    Text("Saqlangan oyatlar yo‘q").font(.headline)
                    Text("Oyat yonidagi xatcho‘pni bosing yoki Mushafda oyatni bosib turib «Saqlash»ni tanlang.")
                        .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 30)
                .listRowBackground(Palette.card)
            }
            ForEach(bookmarks.keys, id: \.self) { key in
                if let (surah, verse) = resolve(key) {
                    NavigationLink {
                        ReaderView(surah: surah, initialVerse: verse.id, openBookmark: true)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("\(surah.name) · \(verse.id)-oyat").font(.headline)
                            Text(verse.translation).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                        }.padding(.vertical, 6)
                    }
                    .accessibilityIdentifier("qori.saved." + key)
                    .listRowBackground(Palette.card)
                    .swipeActions {
                        Button("Olib tashlash", role: .destructive) { bookmarks.remove(verse) }
                    }
                }
            }
        }
        .groupedPageSpacing().scrollContentBackground(.hidden).background(Palette.paper)
        .menuHeader("Saqlangan oyatlar")
        .toolbar(.hidden, for: .tabBar)
    }

    private func resolve(_ key: String) -> (Surah, Verse)? {
        let parts = key.split(separator: ":")
        guard parts.count == 2, let chapter = Int(parts[0]), let number = Int(parts[1]),
              let surah = library.first(where: { $0.id == chapter }),
              let verse = surah.verses.first(where: { $0.id == number }) else { return nil }
        return (surah, verse)
    }
}
