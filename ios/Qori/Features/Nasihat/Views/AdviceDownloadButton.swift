import SwiftUI

struct AdviceDownloadButton: View {
    @EnvironmentObject private var store: NasihatStore
    let book: AdviceBook
    var offersSettings = true
    var body: some View {
        if store.downloading.contains(book.id) {
            ProgressView("Yuklanmoqda…").frame(maxWidth: .infinity, minHeight: AppControl.minimumHeight)
        } else if store.downloaded.contains(book.id) {
            VStack(alignment: .leading, spacing: 10) {
                Label("Yuklab olingan", systemImage: "checkmark.circle.fill").font(.subheadline).foregroundStyle(Palette.green)
                if offersSettings {
                    NavigationLink { AdviceSettingsView() } label: {
                        Text("Nasihat uchun tanlash").frame(maxWidth: .infinity).padding(.vertical, 6)
                    }.buttonStyle(.bordered)
                }
            }
        } else {
            Button {
                InputKeyboard.dismiss()
                Task { await store.download(book) }
            } label: {
                Label(store.damagedBooks.contains(book.id) ? "Qayta yuklab olish" : "Yuklab olish", systemImage: "arrow.down.to.line")
            }.buttonStyle(AppPrimaryButtonStyle())
        }
    }
}

