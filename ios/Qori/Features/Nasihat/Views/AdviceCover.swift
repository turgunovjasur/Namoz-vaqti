import SwiftUI
import PDFKit

struct AdviceCover: View {
    @EnvironmentObject private var store: NasihatStore
    let book: AdviceBook
    @State private var cover: UIImage?
    var body: some View {
        Group {
            if let cover { Image(uiImage: cover).resizable().scaledToFit() }
            else { Image(systemName: "book.closed").font(.largeTitle).foregroundStyle(Palette.green) }
        }
        .frame(width: 94, height: 132).background(Palette.card)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(.black.opacity(0.08)))
        .accessibilityHidden(true)
        .task(id: store.downloaded.contains(book.id)) {
            guard store.downloaded.contains(book.id) else { cover = nil; return }
            let url = store.localPDF(book)
            cover = await Task.detached(priority: .utility) {
                PDFDocument(url: url)?.page(at: 0)?.thumbnail(of: CGSize(width: 188, height: 264), for: .mediaBox)
            }.value
        }
    }
}

