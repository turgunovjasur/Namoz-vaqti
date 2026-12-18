import SwiftUI

struct ChecklistLink: View {
    let list: ReminderChecklist
    let subtitle: String

    var body: some View {
        NavigationLink(value: ReminderDestination.list(list.id)) {
            HStack(spacing: 12) {
                Image(systemName: "checklist").foregroundStyle(Palette.green)
                VStack(alignment: .leading, spacing: 4) {
                    Text(list.name).font(.headline)
                    Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
            }.padding(14).foregroundStyle(Palette.ink)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
        }.buttonStyle(.plain)
    }
}

struct ReminderChecklistView: View {
    let id: UUID
    @EnvironmentObject private var store: ReminderStore
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false

    var body: some View {
        if let list = store.state.checklist(id) {
            let reminder = store.state.items.first { $0.id == id }
            List {
                Section {
                    if list.products.isEmpty {
                        Text("Hozircha mahsulotlar yo‘q").foregroundStyle(.secondary)
                    }
                    ForEach(list.products) { product in
                        Button {
                            _ = store.updateProducts(in: id) { products in
                                guard let index = products.firstIndex(where: { $0.id == product.id }) else { return }
                                products[index].isChecked.toggle()
                            }
                        } label: {
                            HStack {
                                Image(systemName: product.isChecked ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(product.isChecked ? Palette.green : Palette.mutedInk)
                                Text(product.name).strikethrough(product.isChecked)
                                    .foregroundStyle(product.isChecked ? Palette.mutedInk : Palette.ink)
                                Spacer()
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityValue(product.isChecked ? "Olindi" : "Olinmagan")
                    }.onDelete { offsets in
                        let ids = Set(offsets.map { list.products[$0].id })
                        _ = store.updateProducts(in: id) { $0.removeAll { ids.contains($0.id) } }
                    }
                } header: { Text(list.progress).textCase(nil) }
                Section {
                    Button { editing = true } label: {
                        HStack {
                            Label("Eslatma", systemImage: "bell")
                            Spacer()
                            Text(reminder.map { $0.whenTitle() + " · " + $0.timingLabel } ?? "O‘chiq")
                                .font(.subheadline).multilineTextAlignment(.trailing)
                            Image(systemName: "chevron.right").font(.caption)
                        }
                    }
                }
                if let error = store.error { Text(error).foregroundStyle(.red) }
            }
            .groupedPageSpacing().scrollContentBackground(.hidden).background(Palette.paper)
            .menuHeader(list.name)
            .safeAreaInset(edge: .bottom) {
                Button { editing = true } label: { Label("Ro‘yxatni tahrirlash", systemImage: "pencil") }
                    .buttonStyle(AppPrimaryButtonStyle()).padding(.horizontal, AppSpacing.pageInset)
                    .padding(.vertical, 12).background(Palette.paper)
            }
            .sheet(isPresented: $editing) { ReminderEditor(item: reminder, checklist: list) }
        } else {
            Color.clear.onAppear { dismiss() }
        }
    }
}

struct ReminderSearchView: View {
    @EnvironmentObject private var store: ReminderStore
    @State private var query = ""
    @State private var editing: PersonalReminder?

    var body: some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let lists = store.state.lists.filter { list in
            list.name.localizedStandardContains(term) || list.products.contains { $0.name.localizedStandardContains(term) }
        }
        let reminders = store.state.items.filter { item in
            store.state.checklist(item.id) == nil &&
            (item.title.localizedStandardContains(term) || item.note.localizedStandardContains(term))
        }
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.cardGap) {
                if !term.isEmpty {
                    if !lists.isEmpty { Text("Ro‘yxatlar").font(.headline) }
                    ForEach(lists) { list in
                        let match = list.products.first { $0.name.localizedStandardContains(term) }
                        ChecklistLink(list: list, subtitle: match.map {
                            $0.name + ($0.isChecked ? " · olindi" : " · olinmagan")
                        } ?? list.progress)
                    }
                    if !reminders.isEmpty { Text("Eslatmalar").font(.headline) }
                    ForEach(reminders) { item in
                        Button { editing = item } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.title).font(.headline)
                                Text(item.whenTitle() + " · " + item.timingLabel).font(.subheadline)
                            }.frame(maxWidth: .infinity, alignment: .leading).padding(14)
                                .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                        }.buttonStyle(.plain)
                    }
                    if lists.isEmpty && reminders.isEmpty { Text("Hech narsa topilmadi").foregroundStyle(.secondary) }
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(AppSpacing.pageInset)
        }.background(Palette.paper).menuHeader("Qidiruv")
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Eslatma, ro‘yxat yoki mahsulot")
            .sheet(item: $editing) { ReminderEditor(item: $0) }
    }
}
