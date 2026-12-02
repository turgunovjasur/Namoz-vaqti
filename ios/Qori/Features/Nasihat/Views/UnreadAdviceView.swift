import SwiftUI

struct AdviceHistoryView: View {
    @EnvironmentObject private var store: NasihatStore

    @State private var sourceID: String?

    var body: some View {
        let history = store.state.queue.readHistory
        let groups = Dictionary(grouping: history, by: { $0.advice.book.id })
        let books = groups.values.compactMap { $0.first?.advice.book }.sorted { $0.title < $1.title }
        List {
            AdviceSourceFilter(sources: books, selection: $sourceID)
            if history.isEmpty {
                Label("Hozircha o‘qilgan nasihatlar yo‘q", systemImage: "clock")
                    .foregroundStyle(.secondary).padding(.vertical, 12).listRowBackground(Palette.card)
            } else {
                ForEach(sourceID.flatMap { groups[$0] } ?? history) { item in
                    NavigationLink(value: AdvicePage.advice(item.id)) {
                        VStack(alignment: .leading, spacing: 8) {
                            AdviceListExcerpt(text: item.advice.passage.text)
                            if sourceID == nil {
                                Text(item.advice.book.title).font(.caption).foregroundStyle(.secondary)
                            }
                            if let date = item.readAt {
                                Text(date, format: .dateTime.day().month(.wide).year().hour().minute().locale(Locale(identifier: "uz_Latn_UZ")))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }.padding(.vertical, 8)
                    }.accessibilityIdentifier("nasihat.history.item." + item.id)
                    .listRowBackground(Palette.card)
                }
            }
        }
        .groupedPageSpacing().scrollContentBackground(.hidden).background(Palette.paper)
        .menuHeader("O‘qilgan nasihatlar")
    }
}

struct UnreadAdviceView: View {
    @EnvironmentObject private var store: NasihatStore
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: AppSpacing.cardGap) {
                if store.unread.isEmpty {
                    Label("Yangi nasihat hali kelmadi", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(Palette.green).padding(.vertical, 30)
                }
                ForEach(store.unread) { item in
                    HStack {
                        NavigationLink(value: AdvicePage.advice(item.id)) {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text("\(item.number)-nasihat").font(.headline)
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption)
                                }
                                Text(item.advice.book.title).font(.subheadline).foregroundStyle(.secondary)
                                Text(item.advice.passage.text).font(.system(.body, design: .serif)).lineLimit(3)
                            }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
                                .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                        }.buttonStyle(.plain)
                        AdviceShareButton(advice: item.advice, compact: true)
                    }
                }
            }.padding(AppSpacing.pageInset)
        }.background(Palette.paper).menuHeader("O‘qilmaganlar")
    }
}

