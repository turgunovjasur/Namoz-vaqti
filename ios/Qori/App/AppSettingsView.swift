import SwiftUI

struct AppSettingsView: View {
    @EnvironmentObject private var menus: MenuStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppAppearance.key) private var appearance = AppAppearance.system.rawValue
    @State private var draft: MenuPreferences
    @ScaledMetric(relativeTo: .body) private var rowHeight = AppControl.minimumHeight

    init(initial: MenuPreferences) { _draft = State(initialValue: initial) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.sectionGap) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Ko‘rinish").font(.headline)
                        Picker("Ko‘rinish", selection: $appearance) {
                            ForEach(AppAppearance.allCases) { mode in Text(mode.title).tag(mode.rawValue) }
                        }.pickerStyle(.segmented).accessibilityIdentifier("settings.appearance")
                    }.padding(16).background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))

                    Text("Mening menyularim").font(.title3.bold())
                    VStack(alignment: .leading, spacing: 6) {
                        menuHeader
                        menuList
                    }
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minX } action: { columnsStartX = $0 }
                    Text("★ bilan ilova ochiladigan menyuni tanlang. Tartibni o‘zgartirish uchun ≡ belgisini suring.")
                        .font(.footnote).foregroundStyle(.secondary)

                    if draft.enabled.count < draft.order.count {
                        Text("O‘chirilgan bo‘limning eslatmalari va vidjetlari to‘xtaydi. Ma’lumotlari saqlanadi.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }

                    NavigationLink {
                        WidgetGalleryView()
                    } label: {
                        HStack {
                            Label("Vidjetlar", systemImage: "square.grid.2x2")
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                        }.padding(.horizontal, 16).frame(minHeight: rowHeight)
                            .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                    }.accessibilityIdentifier("app.widgets")
                }.padding(AppSpacing.pageInset)
            }.accessibilityIdentifier("settings.content")
            .background(Palette.paper)
            .formHeader("Sozlamalar")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { FormToolbarButton("Yopish") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    FormToolbarButton("Saqlash") { if menus.save(draft) { dismiss() } }
                        .bold().accessibilityIdentifier("menus.save")
                }
            }
            .alert("Sozlamalar saqlanmadi", isPresented: Binding(get: { menus.error != nil }, set: { if !$0 { menus.error = nil } })) {
                Button("Yopish", role: .cancel) { menus.error = nil }
            } message: { Text(menus.error ?? "") }
        }.tint(Palette.green)
            .preferredColorScheme((AppAppearance(rawValue: appearance) ?? .system).colorScheme)
    }

    // The native reorder handle sits beyond the row content. Measure that inset
    // so the headings also follow the switch and star on different iOS versions.
    @State private var columnsStartX: CGFloat = 0
    @State private var rowEndX: CGFloat?
    private let starColumn = AppControl.minimumHeight
    private let toggleColumn: CGFloat = 62

    private var menuHeader: some View {
        HStack(spacing: 8) {
            Text("Menyu").frame(maxWidth: .infinity, alignment: .leading)
            Text("Asosiy").frame(minWidth: starColumn)
            Text("Yoqish").frame(minWidth: toggleColumn)
        }
        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        .padding(.leading, 48)
        .frame(width: rowEndX.map { max(0, $0 - columnsStartX) }, alignment: .leading)
        .accessibilityAddTraits(.isHeader)
    }

    private var menuList: some View {
        List {
            ForEach(draft.order) { module in
                HStack(spacing: 8) {
                    Label(module.title, systemImage: module.icon).font(.body.weight(.medium))
                    Spacer(minLength: 4)
                    let isPrimary = draft.primary == module
                    Button { draft.setPrimary(module) } label: {
                        Image(systemName: isPrimary ? "star.fill" : "star")
                            .foregroundStyle(isPrimary ? Palette.green : .secondary)
                            .frame(width: starColumn, height: AppControl.minimumHeight)
                    }
                    .buttonStyle(.plain)
                    .disabled(!draft.contains(module))
                    .accessibilityLabel("\(module.title) — asosiy menyu")
                    .accessibilityAddTraits(isPrimary ? .isSelected : [])
                    .accessibilityIdentifier("menus.primary.option." + module.rawValue)
                    Toggle(module.title, isOn: Binding(get: { draft.contains(module) }, set: { draft.setEnabled(module, $0) }))
                        .labelsHidden()
                        .frame(width: toggleColumn)
                        .disabled(draft.enabled.count == 1 && draft.contains(module))
                        .accessibilityIdentifier("menus.toggle." + module.rawValue)
                }
                .onGeometryChange(for: CGFloat.self) { geometry in
                    geometry.frame(in: .global).maxX
                } action: { endX in
                    if module == draft.order.first { rowEndX = endX }
                }
                .listRowBackground(Palette.card)
                .frame(minHeight: rowHeight)
                .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12))
            }
            .onMove { indices, destination in
                var order = draft.order
                order.move(fromOffsets: indices, toOffset: destination)
                draft.reorder(order)
            }
        }
        .environment(\.editMode, .constant(.active))
        .listStyle(.plain).scrollDisabled(true).scrollContentBackground(.hidden)
        .frame(height: (rowHeight + 8) * CGFloat(draft.order.count) + 4)
        .clipShape(RoundedRectangle(cornerRadius: AppRadius.card))
    }
}
