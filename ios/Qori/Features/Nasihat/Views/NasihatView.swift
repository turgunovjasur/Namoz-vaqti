import SwiftUI

struct NasihatView: View {
    @EnvironmentObject private var store: NasihatStore
    @EnvironmentObject private var notifications: AdviceNotifications
    @State private var path: [AdvicePage] = []

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.cardGap) {
                    if !store.isAvailable {
                        Label(store.error ?? "Nasihat ma’lumotlarini ochib bo‘lmadi.", systemImage: "exclamationmark.triangle")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else if !store.isReady {
                        if let error = store.error {
                            Label(error, systemImage: "exclamationmark.triangle")
                            Button("Qayta urinish") { store.setEnabled(true) }
                        } else {
                            ProgressView("Kitoblar ochilmoqda…")
                        }
                    } else {
                        if let item = store.latestUnread {
                            VStack(spacing: AppSpacing.cardGap) {
                                unreadNotice
                                historyLink
                            }
                            AdviceCard(advice: item.advice) { store.markRead(id: item.id) }
                        } else {
                            if store.state.preferences.selectedBooks.isDisjoint(with: store.downloaded) {
                                chooseSource
                            } else {
                                waitingCard
                            }
                            historyLink
                        }
                    }
                    if store.isReady, store.state.preferences.notificationsEnabled, let issue = notifications.issue {
                        NavigationLink(value: AdvicePage.settings) {
                            Label(issue, systemImage: "bell.badge").font(.footnote)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(14)
                                .background(Palette.green.opacity(0.06), in: RoundedRectangle(cornerRadius: AppRadius.card))
                        }
                    }
                }.padding(AppSpacing.pageInset)
            }
            .background(Palette.paper).menuHeader(AppModule.nasihat.title, module: .nasihat)
            .navigationDestination(for: AdvicePage.self) { page in
                Group {
                    switch page {
                    case .unread: UnreadAdviceView()
                    case .history: AdviceHistoryView()
                    case .catalog: AdviceCatalogView()
                    case .saved: SavedAdviceView()
                    case .settings: AdviceSettingsView()
                    case .advice(let id): AdviceReadView(deliveryID: id)
                    }
                }.navigationBarTitleDisplayMode(.inline).toolbar(.hidden, for: .tabBar)
            }
            .toolbar {
                AppToolbarActions {
                    NavigationLink(value: AdvicePage.catalog) {
                        Image(systemName: "books.vertical").appIconTarget()
                    }.accessibilityLabel("Manbalarni tanlash").disabled(!store.isReady)
                    NavigationLink(value: AdvicePage.saved) {
                        Image(systemName: "bookmark").appIconTarget()
                    }.accessibilityLabel("Saqlangan nasihatlar").disabled(!store.isReady)
                    NavigationLink(value: AdvicePage.settings) { ModuleSettingsIcon(module: .nasihat) }
                }
            }
        }
        .onReceive(store.$notificationRoute) { route in
            if let route { path = [.advice(route.deliveryID)] }
        }
        .alert("Nasihat", isPresented: Binding(get: { store.isReady && store.error != nil }, set: { if !$0 && store.isReady { store.error = nil } })) {
            Button("Yopish", role: .cancel) { store.error = nil }
        } message: { Text(store.error ?? "") }
    }

    private var chooseSource: some View {
        let hasDownloads = !store.downloaded.isEmpty
        return VStack(spacing: 14) {
            Image(systemName: "books.vertical").font(.largeTitle).foregroundStyle(Palette.green)
            Text("Nasihat manbasini tanlang").font(.headline)
            Text(hasDownloads ? "Yuklab olingan kitoblardan birini nasihat uchun belgilang."
                 : "Nasihat olish uchun avval manbalardan kitob yuklab oling.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            NavigationLink(hasDownloads ? "Manbani tanlash" : "Manbalarni ochish",
                           value: hasDownloads ? AdvicePage.settings : .catalog)
                .buttonStyle(AppPrimaryButtonStyle())
        }.padding(22).frame(maxWidth: .infinity)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
    }

    private var historyLink: some View {
        NavigationLink(value: AdvicePage.history) {
            HStack(spacing: 12) {
                Image(systemName: "clock.arrow.circlepath").foregroundStyle(Palette.green)
                Text("O‘qilgan nasihatlar").font(.body.weight(.medium))
                Spacer()
                Text("\(store.state.queue.items.lazy.filter { $0.readAt != nil }.count)")
                    .monospacedDigit().foregroundStyle(.secondary)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
            }
            .padding(16).background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
        }.buttonStyle(.plain).accessibilityIdentifier("nasihat.history")
    }

    private var waitingCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "book")
                .font(.title2).foregroundStyle(Palette.green)
                .padding(12).background(Palette.card, in: Circle())
            Text("Yangi nasihat hali kelmadi")
                .font(.system(.title2, design: .serif).weight(.semibold))
                .foregroundStyle(Palette.ink)
            if let next = store.state.queue.nextRefresh(after: store.now) {
                let date = next.formatted(.dateTime.day().month(.wide).hour().minute().locale(Locale(identifier: "uz_Latn_UZ")))
                Label("Keyingi nasihat: \(date)", systemImage: "clock")
                    .font(.subheadline).foregroundStyle(Palette.ink)
            }
        }
        .padding(22).frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.green.opacity(0.07), in: RoundedRectangle(cornerRadius: AppRadius.card))
    }

    private var unreadNotice: some View {
        VStack(alignment: .leading, spacing: 12) {
            if store.state.queue.pausedUntilRead {
                Label {
                    Text("Sizda o‘qilmagan nasihatlar bor. Hammasini o‘qib tasdiqlamaguningizcha yangi nasihat kelmaydi.")
                } icon: { Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange) }
                    .font(.subheadline)
            }
            NavigationLink(value: AdvicePage.unread) {
                HStack {
                    Text("O‘qilmaganlar · \(store.unread.count)").bold()
                    Spacer()
                    Image(systemName: "chevron.right")
                }.padding(.vertical, 4)
            }
        }.padding(16).background(store.state.queue.pausedUntilRead ? Color.orange.opacity(0.12) : Palette.green.opacity(0.07),
                                in: RoundedRectangle(cornerRadius: AppRadius.card))
    }
}
