import SwiftUI

struct SavedAdviceView: View {
    @EnvironmentObject private var store: NasihatStore
    @State private var sourceID: String?
    private var sources: [AdviceBook] {
        Dictionary(grouping: store.state.saved, by: { $0.book.id }).values
            .compactMap { $0.first?.book }.sorted { $0.title < $1.title }
    }
    var body: some View {
        List {
            AdviceSourceFilter(sources: sources, selection: $sourceID)
            if store.state.saved.isEmpty {
                Section {
                    VStack(spacing: 12) {
                        Image(systemName: "bookmark").font(.largeTitle)
                        Text("Saqlangan nasihatlar yo‘q").font(.headline)
                        Text("Yoqtirgan nasihatingizdagi «Saqlash» tugmasini bosing.")
                            .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }.frame(maxWidth: .infinity).padding(.vertical, 30)
                }.listRowBackground(Palette.card)
            }
            ForEach(sources.filter { sourceID == nil || $0.id == sourceID }) { book in
                Section(book.title) {
                    ForEach(store.state.saved.filter { $0.book.id == book.id }) { advice in
                        NavigationLink {
                            ScrollView { AdviceCard(advice: advice, showsRemovalAction: true).padding(AppSpacing.pageInset) }
                                .background(Palette.paper).menuHeader("Nasihat").toolbar(.hidden, for: .tabBar)
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                AdviceListExcerpt(text: advice.passage.text)
                                Text("PDF sahifasi: \(advice.passage.pages)")
                                    .font(.caption).foregroundStyle(.secondary)
                            }.padding(.vertical, 8)
                        }.accessibilityIdentifier("nasihat.saved.item." + advice.id)
                    }.listRowBackground(Palette.card)
                }
            }
        }
        .groupedPageSpacing().scrollContentBackground(.hidden).background(Palette.paper)
        .menuHeader("Saqlanganlar")
    }
}

struct AdviceListExcerpt: View {
    let text: String

    var body: some View {
        Text(text).font(.system(.body, design: .serif)).lineLimit(3)
    }
}

struct AdviceSourceFilter: View {
    let sources: [AdviceBook]
    @Binding var selection: String?

    var body: some View {
        Section {
            Picker("Manba", selection: $selection) {
                Text("Barcha manbalar").tag(nil as String?)
                ForEach(sources) { book in
                    Text(book.title).tag(Optional(book.id))
                        .accessibilityIdentifier("nasihat.filter.book." + book.id)
                }
            }
            .pickerStyle(.menu)
            .accessibilityValue(sources.first { $0.id == selection }?.title ?? "Barcha manbalar")
            .accessibilityIdentifier("nasihat.sourceFilter")
        }.listRowBackground(Palette.card)
        .onChange(of: sources.map(\.id)) { ids in
            if let selection, !ids.contains(selection) { self.selection = nil }
        }
    }
}
