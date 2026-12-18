import SwiftUI
import WidgetKit

@MainActor
final class MenuStore: ObservableObject {
    @Published private(set) var preferences: MenuPreferences
    @Published var selected: AppModule
    @Published var showingSettings = false
    @Published var pendingLedgerEntry = false
    @Published var pendingLedgerDraft: UUID?
    @Published private(set) var ledgerNavigationID = UUID()
    @Published var pendingVird = false
    @Published var error: String?
    private let shared: SharedDashboardStore
    init(shared: SharedDashboardStore = .shared) {
        self.shared = shared
        let initial = shared.preferences()
        preferences = initial
        selected = initial.primary
    }
    @discardableResult func save(_ value: MenuPreferences) -> Bool {
        do {
            try shared.savePreferences(value)
            let previous = preferences.primary
            preferences = value
            selected = previous != value.primary ? value.primary : value.selected(selected)
            if previous != value.primary { try? shared.select(value.primary) }
            WidgetCenter.shared.reloadAllTimelines()
            error = nil
            return true
        } catch {
            self.error = "Menyu sozlamalari saqlanmadi. Qayta urinib ko‘ring."
            return false
        }
    }
    func open(_ url: URL) {
        guard let module = preferences.route(url) else { return }
        selected = module
        showingSettings = false
        if module == .hisob {
            pendingLedgerEntry = url.path == "/add"
            pendingLedgerDraft = WidgetCatalog.voiceDraftID(url)
            if pendingLedgerDraft != nil { ledgerNavigationID = UUID() }
        }
        if module == .qori && url.path == "/vird" { pendingVird = true }
    }
}

struct AppSettingsButton: View {
    @EnvironmentObject private var menus: MenuStore
    var body: some View {
        Button { menus.showingSettings = true } label: {
            Image(systemName: "gearshape").appIconTarget()
        }.accessibilityLabel("Sozlamalar").accessibilityIdentifier("app.settings")
    }
}

private struct MenuHeaderItems: ToolbarContent {
    let title: String
    var module: AppModule?
    @EnvironmentObject private var menus: MenuStore

    var body: some ToolbarContent {
        if let module, module == menus.preferences.primary {
            ToolbarItem(placement: .navigationBarLeading) { AppSettingsButton() }
        }
        if #available(iOS 26, *) {
            heading.sharedBackgroundVisibility(.hidden)
        } else {
            heading
        }
    }

    private var heading: some ToolbarContent {
        ToolbarItem(placement: .navigationBarLeading) {
            Text(title)
                .font(module == nil ? .title2.weight(.semibold) : .title.bold())
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: 220, alignment: .leading)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityAddTraits(.isHeader)
        }
    }
}

/// A native toolbar item contains the whole group so the navigation bar
/// cannot compress individual icon targets below the shared minimum.
struct AppToolbarActions<Actions: View>: ToolbarContent {
    @ViewBuilder let actions: Actions

    var body: some ToolbarContent {
        ToolbarItem(placement: .navigationBarTrailing) {
            HStack(spacing: 0) { actions }
                .buttonStyle(.borderless)
                .fixedSize()
        }
    }
}

struct SheetCloseButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Label("Yopish", systemImage: "xmark").labelStyle(.iconOnly).appIconTarget()
        }
    }
}

struct SheetCloseAction: ToolbarContent {
    let action: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) { SheetCloseButton(action: action) }
    }
}

struct FormToolbarButton: View {
    let title: String
    let action: () -> Void
    @ScaledMetric(relativeTo: .body) private var labelWidth: CGFloat = 60

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title).frame(minWidth: labelWidth)
        }
    }
}

private struct FormHeader: ViewModifier {
    let title: String
    let hasTrailingAction: Bool
    @State private var width: CGFloat?
    @ScaledMetric(relativeTo: .body) private var actionWidth: CGFloat = 60

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        // Reserve matching space on both sides for the glass buttons and their insets.
                        .frame(maxWidth: width.map { max(88, $0 - 2 * (hasTrailingAction ? actionWidth + 64 : 76)) })
                        .accessibilityAddTraits(.isHeader)
                }
            }
    }
}

extension View {
    func formHeader(_ title: String, hasTrailingAction: Bool = true) -> some View {
        modifier(FormHeader(title: title, hasTrailingAction: hasTrailingAction))
    }

    @ViewBuilder
    func menuHeader(_ title: String, module: AppModule? = nil, showsTitle: Bool = true) -> some View {
        let bar = navigationTitle(title).navigationBarTitleDisplayMode(.inline)
        if showsTitle && !title.isEmpty {
            if #available(iOS 18, *) {
                bar.toolbar(removing: .title)
                    .toolbar { MenuHeaderItems(title: title, module: module) }
            } else {
                bar.navigationTitle("")
                    .toolbar { MenuHeaderItems(title: title, module: module) }
            }
        } else {
            bar
        }
    }
}

struct ModuleSettingsIcon: View {
    let module: AppModule
    var body: some View {
        Label(module.title + " sozlamalari", systemImage: "slider.horizontal.3")
            .labelStyle(.iconOnly).appIconTarget()
    }
}
