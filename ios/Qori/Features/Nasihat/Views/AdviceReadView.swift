import SwiftUI

struct AdviceReadView: View {
    @EnvironmentObject private var store: NasihatStore
    @Environment(\.dismiss) private var dismiss
    let deliveryID: String
    var body: some View {
        ScrollView {
            if let item = store.delivery(id: deliveryID) {
                VStack(alignment: .leading, spacing: AppSpacing.cardGap) {
                    Text("\(item.number)-nasihat · \(item.readAt == nil ? "O‘qilmagan" : "O‘qilgan")")
                        .font(.subheadline).foregroundStyle(.secondary)
                    AdviceCard(advice: item.advice, onMarkRead: item.readAt == nil ? {
                        if store.markRead(id: item.id) { dismiss() }
                    } : nil)
                }.padding(AppSpacing.pageInset)
            } else { Text("Nasihat topilmadi.").padding() }
        }.background(Palette.paper).menuHeader("Nasihat")
    }
}

