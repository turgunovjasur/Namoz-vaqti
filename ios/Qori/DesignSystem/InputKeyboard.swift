import SwiftUI
import UIKit

@MainActor
enum InputKeyboard {
    static func dismiss() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

extension View {
    func keyboardDismissBar(visible: Bool, identifier: String, dismiss: @escaping () -> Void) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            if visible {
                HStack {
                    Spacer()
                    Button(action: dismiss) {
                        Label("Klaviaturani yopish", systemImage: "keyboard.chevron.compact.down")
                            .labelStyle(.iconOnly)
                            .appIconTarget()
                    }.accessibilityIdentifier(identifier)
                }.padding(.horizontal, 12).background(.bar)
            }
        }
    }
}

struct EmptySearchResult: View {
    @Environment(\.dismissSearch) private var dismissSearch
    let title: String
    @Binding var query: String

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.headingGap) {
            Text(title).font(.headline)
            Button("Qidiruvni tozalash") {
                query = ""
                dismissSearch()
                InputKeyboard.dismiss()
            }
            .frame(minHeight: AppControl.minimumHeight)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
