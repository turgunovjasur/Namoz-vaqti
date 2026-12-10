import SwiftUI

struct AdviceCard: View {
    @EnvironmentObject private var store: NasihatStore
    @Environment(\.dynamicTypeSize) private var textSize
    let advice: SavedAdvice
    var showsRemovalAction = false
    var onMarkRead: (() -> Void)? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            if advice.passage.isBookChapter, let chapter = advice.passage.chapter {
                Text(chapter)
                    .font(.headline)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text(advice.passage.text)
                .font(.system(.title3, design: .serif)).lineSpacing(7)
                .foregroundStyle(Palette.ink).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Label(advice.book.title, systemImage: "book").font(.headline)
                Text(advice.book.author).font(.subheadline).foregroundStyle(.secondary)
                Text(advice.passage.isBookChapter ? "PDF sahifasi: \(advice.passage.pages)" : advice.passage.sourceCitation)
                    .font(.footnote).foregroundStyle(.secondary)
                NavigationLink {
                    AdvicePDFView(book: advice.book, page: advice.passage.pageStart)
                        .toolbar(.hidden, for: .tabBar)
                } label: { Label("Manbani ochish", systemImage: "arrow.up.right") }
            }
            VStack(spacing: 12) {
                let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
                layout {
                    let isSaved = store.isSaved(advice)
                    let remove = showsRemovalAction && isSaved
                    Button { store.toggleSaved(advice) } label: {
                        Group {
                            if remove {
                                Label("Olib tashlash", systemImage: "trash")
                            } else {
                                Label(isSaved ? "Saqlangan" : "Saqlash",
                                      systemImage: isSaved ? "bookmark.fill" : "bookmark")
                            }
                        }.frame(maxWidth: .infinity, minHeight: AppControl.minimumHeight)
                    }
                    .accessibilityLabel(remove ? "Saqlanganlardan olib tashlash" : (isSaved ? "Saqlangan" : "Saqlash"))
                    AdviceShareButton(advice: advice)
                }.buttonStyle(AdviceActionStyle())
                if let onMarkRead {
                    Button(action: onMarkRead) {
                        Label("O‘qidim", systemImage: "checkmark")
                    }.buttonStyle(AppPrimaryButtonStyle())
                }
            }
        }
        .padding(22).background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
    }
}

struct AdviceShareButton: View {
    let advice: SavedAdvice
    var compact = false
    var body: some View {
        ShareLink(item: advice.shareText) {
            if compact {
                Image(systemName: "square.and.arrow.up").appIconTarget()
            } else {
                Label("Ulashish", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity, minHeight: AppControl.minimumHeight)
            }
        }.accessibilityLabel("Ulashish")
    }
}

private struct AdviceActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold)).foregroundStyle(Palette.green)
            .background(Palette.green.opacity(configuration.isPressed ? 0.12 : 0))
            .overlay { RoundedRectangle(cornerRadius: AppRadius.control).strokeBorder(Palette.green, lineWidth: 1) }
            .contentShape(Rectangle())
    }
}
