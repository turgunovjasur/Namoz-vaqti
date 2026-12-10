import SwiftUI

struct ReaderSettings: View {
    var preview: [Verse] = []
    var readerLayout: Binding<ReadingLayout>?
    private var layout: Binding<ReadingLayout> { readerLayout ?? prefs.$layout }
    @State private var loadedPreview: [Verse] = []
    @ScaledMetric(relativeTo: .body) private var fontScale = 1.0
    @Environment(\.dismiss) private var dismiss
    private var prefs = ReadingPreferences()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: AppSpacing.cardGap) {
                    sample.fixedSize(horizontal: false, vertical: true)
                    backgroundPicker
                    controls
                }
                .padding(.horizontal, AppSpacing.pageInset).padding(.top, AppSpacing.pageInset)
            }
            .accessibilityIdentifier("qori.settings.page")
            .background(Palette.paper)
            .formHeader("O‘qish sozlamalari", hasTrailingAction: false)
            .toolbar { SheetCloseAction { dismiss() } }
        }.tint(Palette.green)
        .task {
            guard preview.isEmpty, loadedPreview.isEmpty,
                  let directory = Bundle.main.resourceURL else { return }
            loadedPreview = await Task.detached {
                guard let fotiha = try? Quran.load(from: directory).first else { return [Verse]() }
                return Array(fotiha.verses.prefix(3))
            }.value
        }
    }

    @ViewBuilder private var sample: some View {
        let verses = preview.isEmpty ? loadedPreview : preview
        if let verse = verses.first {
            VStack(alignment: .leading, spacing: 8) {
                let last = layout.wrappedValue == .mushaf ? verses.last?.id ?? verse.id : verse.id
                Text(last == verse.id ? "Fotiha · \(verse.id)-oyat" : "Fotiha · \(verse.id)–\(last)-oyatlar")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink)
                Group {
                    if layout.wrappedValue == .mushaf {
                        TajwidPassage(size: CGFloat(prefs.arabicSize) * fontScale, verses: verses,
                                      alignment: prefs.alignment, verseStart: prefs.verseStart)
                    } else {
                        VerseText(verse: verse)
                    }
                }
                .environment(\.colorScheme, prefs.page.scheme)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(prefs.page.surface, in: RoundedRectangle(cornerRadius: AppRadius.control))
            }.padding(16).background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
        }
    }

    @Environment(\.dynamicTypeSize) private var typeSize

    private var backgroundPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("O‘qish foni").font(.headline)
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
            layout {
                ForEach(ReadingBackground.allCases, id: \.self) { choice in
                    let selected = prefs.page == choice
                    Button { prefs.background = choice } label: {
                        HStack(spacing: 4) {
                            if selected { Image(systemName: "checkmark").accessibilityHidden(true) }
                            Text(choice.title)
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(choice.ink)
                        .frame(maxWidth: .infinity, minHeight: AppControl.minimumHeight)
                        .background(choice.surface, in: RoundedRectangle(cornerRadius: AppRadius.control))
                        .overlay {
                            RoundedRectangle(cornerRadius: AppRadius.control)
                                .strokeBorder(selected ? Palette.green : Color.secondary.opacity(0.3),
                                              lineWidth: selected ? 2 : 1)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("qori.background." + choice.rawValue)
                }
            }
        }.padding(16).background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: AppSpacing.cardGap) {
            VStack(alignment: .leading, spacing: 4) {
                Text("O‘qish ko‘rinishi").font(.headline)
                ReadingPicker(label: "O‘qish ko‘rinishi", selection: layout) { $0.rawValue }
                if layout.wrappedValue == .mushaf {
                    Text("Matnni tekislash").font(.headline).padding(.top, 8)
                    ReadingPicker(label: "Matnni tekislash", selection: prefs.$alignment) { $0.title }
                    Text("Keyingi oyat").font(.headline).padding(.top, 10)
                    ReadingPicker(label: "Keyingi oyat", selection: prefs.$verseStart) { $0.title }
                }
            }.padding().background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
            VStack(spacing: AppSpacing.cardGap) {
                Stepper("Arabcha matn kattaligi · \(prefs.arabicSize)", value: prefs.$arabicSize, in: 24...36, step: 6)
                if layout.wrappedValue == .byVerse {
                    Divider()
                    Toggle("Tarjimani ko‘rsatish", isOn: prefs.$showTranslation)
                    if prefs.showTranslation {
                        Divider()
                        Stepper("Tarjima kattaligi · \(prefs.translationSize)",
                                onIncrement: prefs.translationSize < 20 ? { prefs.translationSize = prefs.translationSize < 16 ? 16 : 20 } : nil,
                                onDecrement: prefs.translationSize > 13 ? { prefs.translationSize = prefs.translationSize > 16 ? 16 : 13 } : nil)
                    }
                }
            }.padding().background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
            if layout.wrappedValue == .byVerse {
                VStack(alignment: .leading) {
                    Text("Arabcha yozuv").font(.headline)
                    ReadingPicker(label: "Arabcha yozuv", selection: prefs.$script) { $0 == .uthmani ? "Rangli tajvid" : $0.rawValue }
                }.padding().background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                VStack(alignment: .leading, spacing: 6) {
                    Text("Qiroat").font(.headline)
                    ForEach(Reciter.allCases) { q in
                        Button { prefs.reciter = q } label: {
                            HStack {
                                Text(q.name).foregroundStyle(Palette.ink); Spacer()
                                Image(systemName: prefs.reciter == q ? "largecircle.fill.circle" : "circle")
                            }.frame(minHeight: AppControl.minimumHeight).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        .accessibilityAddTraits(prefs.reciter == q ? .isSelected : [])
                    }
                }.padding().background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
            }
        }.padding(.bottom, 16)
    }
}

private struct ReadingPicker<Option: CaseIterable & Hashable>: View {
    let label: String
    @Binding var selection: Option
    let title: (Option) -> String

    var body: some View {
        let options = Array(Option.allCases)
        Picker(label, selection: $selection) {
            ForEach(options, id: \.self) { option in Text(title(option)).tag(option) }
        }
        .pickerStyle(.segmented)
        .overlay {
            HStack(spacing: 0) {
                ForEach(options, id: \.self) { option in
                    Capsule().strokeBorder(Palette.green.opacity(option == selection ? 0.75 : 0), lineWidth: 1)
                        .padding(2).frame(maxWidth: .infinity)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
