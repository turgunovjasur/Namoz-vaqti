import SwiftUI

struct AdviceCatalogView: View {
    @EnvironmentObject private var store: NasihatStore
    var openedFromSettings = false
    @State private var search = ""
    @State private var detail: AdviceBook?
    private var books: [AdviceBook] {
        store.books.filter { search.isEmpty || "\($0.title) \($0.author)".localizedCaseInsensitiveContains(search) }
    }
    var body: some View {
        ScrollView {
            LazyVStack(spacing: AppSpacing.cardGap) {
                if let message = store.catalogError {
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                }
                ForEach(books) { book in
                    VStack(alignment: .leading, spacing: 12) {
                        Button {
                            InputKeyboard.dismiss()
                            detail = book
                        } label: {
                            HStack(alignment: .top, spacing: 18) {
                                AdviceCover(book: book)
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(book.title).font(.title3.bold()).foregroundStyle(Palette.ink)
                                    Text(book.author).foregroundStyle(.secondary)
                                    Label("Kitob haqida", systemImage: "info.circle")
                                        .font(.subheadline).foregroundStyle(Palette.green)
                                }.frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }.buttonStyle(.plain).accessibilityLabel("\(book.title), kitob haqida")
                        AdviceDownloadButton(book: book, offersSettings: !openedFromSettings)
                    }.padding(18).background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                }
                if books.isEmpty {
                    if !search.isEmpty && !store.books.isEmpty {
                        EmptySearchResult(title: "Kitob topilmadi", query: $search)
                    } else if store.catalogError == nil {
                        Text("Katalogda hozircha kitob yo‘q.").foregroundStyle(.secondary)
                    }
                }
            }.padding(AppSpacing.pageInset)
        }
        .background(Palette.paper).menuHeader("Manbalar")
        .task { await store.refreshCatalog() }
        .refreshable { await store.refreshCatalog() }
        .scrollDismissesKeyboard(.interactively)
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Kitob izlash")
        .sheet(item: $detail) { book in
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: AppSpacing.cardGap) {
                        HStack(alignment: .top, spacing: 20) {
                            AdviceCover(book: book)
                            VStack(alignment: .leading, spacing: 8) {
                                Text(book.title).font(.title2.bold())
                                Text(book.author)
                                Text("Tarjima: \(book.translator)").font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                        Text(book.description).lineSpacing(5)
                        AdviceDownloadButton(book: book, offersSettings: !openedFromSettings)
                    }.padding(AppSpacing.pageInset)
                }
                .background(Palette.paper).formHeader("Kitob haqida", hasTrailingAction: false)
                .toolbar { SheetCloseAction { detail = nil } }
            }.presentationDetents([.large]).environmentObject(store)
        }
    }
}

