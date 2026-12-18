import SwiftUI

enum ScriptStyle: String, CaseIterable { case uthmani = "Usmoniy", simple = "Imloviy" }

enum ReadingLayout: String, CaseIterable {
    case byVerse = "Oyatma-oyat"
    case mushaf = "Mushaf"
}

enum MushafAlignment: String, CaseIterable {
    case right, center, justified
    var title: String {
        switch self {
        case .right: return "O‘ngga"
        case .center: return "O‘rtaga"
        case .justified: return "To‘liq"
        }
    }
    var textAlignment: NSTextAlignment {
        switch self {
        case .right: return .right
        case .center: return .center
        case .justified: return .justified
        }
    }
}

enum MushafVerseStart: String, CaseIterable {
    case continuous, newLine
    var title: String { self == .continuous ? "Davomidan" : "Yangi qatordan" }
    var separator: String { self == .continuous ? " " : "\n" }
}

enum ReadingBackground: String, CaseIterable {
    case black, green, paper

    var title: String {
        switch self {
        case .black: return "Qora"
        case .green: return "Yashil"
        case .paper: return "Qog‘oz"
        }
    }

    var surface: Color {
        switch self {
        case .black: return Color(red: 0.098, green: 0.110, blue: 0.106)
        case .green: return Color(red: 0.843, green: 0.894, blue: 0.831)
        case .paper: return Color(red: 0.949, green: 0.894, blue: 0.776)
        }
    }

    var ink: Color {
        switch self {
        case .black: return Color(red: 0.94, green: 0.93, blue: 0.89)
        case .green: return Color(red: 0.09, green: 0.16, blue: 0.12)
        case .paper: return Color(red: 0.19, green: 0.14, blue: 0.09)
        }
    }

    var scheme: ColorScheme { self == .black ? .dark : .light }
}

struct ReadingPreferences: DynamicProperty {
    @AppStorage("qori.readingBackground", store: .qoriReading) var background: ReadingBackground?
    @Environment(\.colorScheme) private var appScheme

    var page: ReadingBackground { background ?? (appScheme == .dark ? .black : .paper) }

    @AppStorage("qori.mushafAlignment") var alignment = MushafAlignment.right
    @AppStorage("qori.mushafVerseStart") var verseStart = MushafVerseStart.continuous
    @AppStorage("qori.readingLayout") var layout = ReadingLayout.byVerse
    @AppStorage("qori.arabicSize") var arabicSize = 30
    @AppStorage("qori.translationSize") var translationSize = 16
    @AppStorage("qori.showTranslation") var showTranslation = true
    @AppStorage("qori.script") var script = ScriptStyle.uthmani
    @AppStorage("qori.reciter") var reciter = Reciter.alafasy
}

private final class MushafPageRule: NSTextAttachment {
    override func attachmentBounds(for textContainer: NSTextContainer?, proposedLineFragment lineFrag: CGRect,
                                   glyphPosition position: CGPoint, characterIndex charIndex: Int) -> CGRect {
        CGRect(x: 0, y: 0, width: lineFrag.width, height: 1)
    }
}

@MainActor
private enum TajwidFonts {
    // Hold only recently displayed pages. CGFont reads the PostScript name from the file.
    private static let pages: NSCache<NSNumber, CGFont> = {
        let cache = NSCache<NSNumber, CGFont>()
        cache.countLimit = 8
        return cache
    }()

    // The bundled COLR page fonts have a second CPAL palette for dark paper.
    // Core Graphics renders palette zero. Swap the two equal-sized colour blocks
    // in the in-memory copy, preserving the font table and file checksums.
    private static func usingNightPalette(_ source: Data) -> Data? {
        func uint16(_ offset: Int) -> Int { Int(source[offset]) << 8 | Int(source[offset + 1]) }
        func uint32(_ offset: Int) -> Int { uint16(offset) << 16 | uint16(offset + 2) }
        guard source.count >= 12 else { return nil }
        let directoryEnd = 12 + 16 * uint16(4)
        guard directoryEnd <= source.count else { return nil }
        for record in stride(from: 12, to: directoryEnd, by: 16) where uint32(record) == kCTFontTableCPAL {
            let table = uint32(record + 8)
            let length = uint32(record + 12)
            guard length >= 16, table + length <= source.count, uint16(table + 4) >= 2 else { return nil }
            let bytes = 4 * uint16(table + 2)
            let colors = table + uint32(table + 8)
            let first = colors + 4 * uint16(table + 12)
            let second = colors + 4 * uint16(table + 14)
            guard bytes > 0, first + bytes <= second, second + bytes <= table + length else { return nil }
            var result = source
            result.replaceSubrange(first..<first + bytes, with: source[second..<second + bytes])
            result.replaceSubrange(second..<second + bytes, with: source[first..<first + bytes])
            return result
        }
        return nil
    }

    static func font(page: Int, size: CGFloat, dark: Bool) -> UIFont? {
        let key = NSNumber(value: dark ? -page : page)
        if let cached = pages.object(forKey: key) {
            return CTFontCreateWithGraphicsFont(cached, size, nil, nil) as UIFont
        }
        guard let url = Bundle.main.url(forResource: "p\(page).ttf", withExtension: "zlib", subdirectory: "Tajwid"),
              let packed = try? NSData(contentsOf: url, options: .mappedIfSafe),
              let unpacked = try? packed.decompressed(using: .zlib) else { return nil }
        let original = unpacked as Data
        guard let data = dark ? usingNightPalette(original) : original,
              let provider = CGDataProvider(data: data as CFData),
              let font = CGFont(provider) else { return nil }
        pages.setObject(font, forKey: key)
        return CTFontCreateWithGraphicsFont(font, size, nil, nil) as UIFont
    }
    private static func pageFooter(_ page: Int, dark: Bool) -> NSAttributedString {
        let centered = NSMutableParagraphStyle()
        centered.alignment = .center
        centered.paragraphSpacingBefore = 10
        centered.paragraphSpacing = 6
        let footer = NSMutableAttributedString(string: "\(page)\n", attributes: [
            .font: UIFont.preferredFont(forTextStyle: .caption1),
            .foregroundColor: UIColor(white: dark ? 0.76 : 0.36, alpha: 1), .paragraphStyle: centered
        ])
        let rule = MushafPageRule()
        rule.image = dark ? darkRule : lightRule
        let line = NSMutableAttributedString(attachment: rule)
        line.append(NSAttributedString(string: "\n"))
        let style = NSMutableParagraphStyle()
        style.paragraphSpacing = 14
        line.addAttributes([.font: UIFont.systemFont(ofSize: 1), .paragraphStyle: style],
                           range: NSRange(location: 0, length: line.length))
        footer.append(line)
        return footer
    }

    private static let darkRule = ruleImage(white: 0.33)
    private static let lightRule = ruleImage(white: 0.84)
    private static func ruleImage(white: CGFloat) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1)).image { context in
            UIColor(white: white, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
        }
    }

    static func passage(_ verses: [Verse], size: CGFloat, alignment: MushafAlignment,
                        verseStart: MushafVerseStart, dark: Bool) -> MushafPassage {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = alignment.textAlignment
        paragraph.baseWritingDirection = .rightToLeft
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.minimumLineHeight = size * 1.9
        paragraph.maximumLineHeight = paragraph.minimumLineHeight

        let text = NSMutableAttributedString(string: "")
        var ranges: [NSRange] = []
        var currentPage: Int?
        var pageFont: UIFont?
        var accessibilityText = ""
        for (index, verse) in verses.enumerated() {
            if currentPage != verse.tajwid.page {
                currentPage = verse.tajwid.page
                pageFont = font(page: verse.tajwid.page, size: size, dark: dark)
            }
            // The last glyph of each ayah is already its numbered end marker.
            let words = pageFont == nil ? verse.verseBody(in: verse.uthmani) : verse.tajwid.glyphs
            let displayFont = pageFont ?? UIFont.systemFont(ofSize: size)
            let attributes: [NSAttributedString.Key: Any] = [
                .font: displayFont,
                .foregroundColor: dark ? UIColor.white : UIColor.black, .paragraphStyle: paragraph
            ]
            let start = text.length
            if verse.hasOpeningBasmala {
                let attachment = NSTextAttachment()
                attachment.image = UIImage(named: "Bismillah", in: .main,
                                           compatibleWith: UITraitCollection(userInterfaceStyle: dark ? .dark : .light))
                let opening = NSMutableAttributedString(attachment: attachment)
                opening.append(NSAttributedString(string: "\n"))
                let centered = NSMutableParagraphStyle()
                centered.alignment = .center
                centered.paragraphSpacing = 6
                let range = NSRange(location: 0, length: opening.length)
                opening.addAttributes([.paragraphStyle: centered, .font: displayFont], range: range)
                text.append(opening)
            }
            text.append(NSAttributedString(string: words, attributes: attributes))
            // Jumping to the first ayah should also reveal its opening.
            ranges.append(NSRange(location: start, length: text.length - start))
            accessibilityText += verse.uthmani
            if verses.showsPageFooter(after: index) {
                text.append(NSAttributedString(string: "\n", attributes: attributes))
                text.append(pageFooter(verse.tajwid.page, dark: dark))
                // The reader uses an Arabic VoiceOver voice for the passage.
                accessibilityText += "\nصفحة \(verse.tajwid.page)\n"
            } else if index + 1 < verses.count {
                let separator = verse.surahID == verses[index + 1].surahID ? verseStart.separator : "\n"
                text.append(NSAttributedString(string: separator, attributes: attributes))
                accessibilityText += separator
            }
        }
        return MushafPassage(text: text, verses: ranges, accessibilityText: accessibilityText)
    }

}

// UIKit lets us set the baseline distance independently of the page font's print metrics.
struct TajwidPassage: UIViewRepresentable {
    @Environment(\.colorScheme) private var colorScheme
    let size: CGFloat
    let verses: [Verse]
    var alignment: MushafAlignment = .right
    var verseStart: MushafVerseStart = .continuous

    func makeUIView(context: Context) -> UITextView {
        // Use the reader's TextKit 1 layout for justified RTL paragraphs, including their last line.
        let view = UITextView(usingTextLayoutManager: false)
        view.isScrollEnabled = false
        view.isEditable = false
        view.isSelectable = false
        view.backgroundColor = .clear
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.isAccessibilityElement = true
        view.accessibilityTraits = .staticText
        view.accessibilityLanguage = "ar"
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        let passage = TajwidFonts.passage(verses, size: size, alignment: alignment, verseStart: verseStart, dark: colorScheme == .dark)
        view.attributedText = passage.text
        if let first = verses.first {
            view.accessibilityIdentifier = "qori.tajwid.\(first.surahID).\(first.id)"
        }
        view.accessibilityLabel = passage.accessibilityText
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width else { return nil }
        let height = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        return CGSize(width: width, height: ceil(height))
    }
}

private struct MushafText: UIViewRepresentable {
    @Environment(\.colorScheme) private var colorScheme
    final class Connection { weak var pane: MushafReaderPane? }
    let connection: Connection
    let verses: [Verse]
    let passageID: String
    let initialVerse: Int?
    let selection: Int?
    let verseReferences: [String]?
    let size: CGFloat

    let alignment: MushafAlignment
    let verseStart: MushafVerseStart
    let onSelectVerse: (Int) -> Void
    let onReadingPosition: (Int) -> Void
    let onPageTap: () -> Void

    final class Coordinator {
        var alignment: MushafAlignment?
        var verseStart: MushafVerseStart?
        var passageID: String?
        var fontSize: CGFloat?
        var colorScheme: ColorScheme?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MushafReaderPane {
        let pane = MushafReaderPane(nativeText: UIAccessibility.isVoiceOverRunning)
        connection.pane = pane
        return pane
    }

    func updateUIView(_ pane: MushafReaderPane, context: Context) {
        pane.select(selection)
        pane.onPageTap = onPageTap
        pane.onSelectVerse = onSelectVerse
        pane.onReadingPosition = onReadingPosition
        let state = context.coordinator
        guard state.passageID != passageID || state.fontSize != size || state.colorScheme != colorScheme ||
              state.alignment != alignment || state.verseStart != verseStart else { return }
        let passage = TajwidFonts.passage(verses, size: size, alignment: alignment, verseStart: verseStart, dark: colorScheme == .dark)
        pane.display(passage, reset: state.passageID != passageID, verseReferences: verseReferences, initialVerse: initialVerse)
        pane.reader.accessibilityLabel = passage.accessibilityText
        pane.reader.accessibilityIdentifier = passageID
        state.passageID = passageID
        state.fontSize = size
        state.colorScheme = colorScheme
        state.alignment = alignment
        state.verseStart = verseStart
    }
}

struct VerseText: View {
    @Environment(\.colorScheme) private var colorScheme
    let verse: Verse
    @ScaledMetric(relativeTo: .body) private var fontScale = 1.0
    var preferences = ReadingPreferences()

    init(verse: Verse) {
        self.verse = verse
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if preferences.layout == .mushaf || preferences.script == .uthmani {
                TajwidPassage(size: CGFloat(preferences.arabicSize) * fontScale, verses: [verse])
                    .padding(12)
            } else {
                if verse.hasOpeningBasmala {
                    Image("Bismillah").resizable().scaledToFit()
                        .frame(maxWidth: 276)
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                }
                Text(verbatim: verse.verseBody(in: verse.simple))
                    .accessibilityLabel(Text(verbatim: verse.simple))
                    .font(.custom("AmiriQuranColored-Regular", size: CGFloat(preferences.arabicSize), relativeTo: .body))
                    .brightness(colorScheme == .dark ? 0.12 : 0)
                    .lineSpacing(7)
                    .multilineTextAlignment(.leading)
                    .environment(\.layoutDirection, .rightToLeft)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            if preferences.layout == .byVerse && preferences.showTranslation {
                Text(verbatim: verse.translation)
                    .font(.custom("HelveticaNeue", size: CGFloat(preferences.translationSize), relativeTo: .body))
            }
        }.fixedSize(horizontal: false, vertical: true).foregroundStyle(preferences.page.ink)
    }
}

struct ReaderView: View {
    @EnvironmentObject private var menus: MenuStore
    private let verses: [Verse]
    private let passageID: String
    private let verseReferences: [String]?
    private let surahNames: [Int: String]
    private let pageNumber: Int?
    private let readerTitle: String
    private var onComplete: (() -> Void)?
    private var bookmarks = VerseBookmarks()
    @AppStorage("qori.shownBookmarkHint") private var shownHint = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var displaysHint = false
    @State private var readerSettings = false
    @State private var selectedIndex: Int?
    @State private var openingHighlight: Int?
    @State private var opensInMushaf = false
    private var layout: ReadingLayout { opensInMushaf ? .mushaf : preferences.layout }
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @ScaledMetric(relativeTo: .body) private var fontScale = 1.0
    private var preferences = ReadingPreferences()
    @StateObject private var audio = RecitationPlayer()
    @State private var currentVerse = 1
    @State private var mushaf = MushafText.Connection()
    @State private var listAnchor: Int?
    @State private var showsJump = false
    @State private var verseNumber = ""
    @State private var backVisible = true
    @State private var lastReaderTap = Date()
    @State private var listRail = VerseListRail.Connection()
    @State private var expandedNotes = Set<Int>()

    init(surah: Surah, initialVerse: Int? = nil, openBookmark: Bool = false) {
        _currentVerse = State(initialValue: initialVerse ?? 1)
        _listAnchor = State(initialValue: initialVerse)
        pageNumber = nil
        readerTitle = surah.name
        _opensInMushaf = State(initialValue: openBookmark)
        _openingHighlight = State(initialValue: initialVerse.map { $0 - 1 })
        verses = surah.verses
        passageID = "qori.mushaf.\(surah.id)"
        verseReferences = nil
        surahNames = [surah.id: surah.name]
    }

    init(page: Int, chapters: [Surah], onComplete: @escaping () -> Void) {
        pageNumber = page
        readerTitle = chapters.map(\.name).joined(separator: ", ")
        self.onComplete = onComplete
        _backVisible = State(initialValue: false)
        verses = chapters.flatMap(\.verses)
        passageID = "vird.mushaf.\(page)"
        verseReferences = verses.map { "\($0.surahID):\($0.id)" }
        surahNames = Dictionary(uniqueKeysWithValues: chapters.map { ($0.id, $0.name) })
    }

    private var backLabel: String { verseReferences == nil ? "Suralarga qaytish" : "Virdga qaytish" }

    var body: some View {
        Group {
            if layout == .mushaf {
                MushafText(connection: mushaf, verses: verses, passageID: passageID, initialVerse: currentVerse,
                           selection: selectedIndex ?? openingHighlight, verseReferences: verseReferences,
                           size: CGFloat(preferences.arabicSize) * fontScale,
                           alignment: preferences.alignment, verseStart: preferences.verseStart,
                           onSelectVerse: { index in
                               displaysHint = false
                               openingHighlight = nil
                               backVisible = false
                               selectedIndex = index
                           }, onReadingPosition: recordPosition, onPageTap: revealHeader)
                    .id(voiceOverEnabled)
            } else {
                verseList
                    .contentShape(Rectangle())
                    .simultaneousGesture(TapGesture().onEnded { revealHeader() })
            }
        }
        .foregroundStyle(preferences.page.ink)
        .environment(\.colorScheme, preferences.page.scheme)
        .background {
            Palette.paper.ignoresSafeArea()
            preferences.page.surface.ignoresSafeArea(edges: verseReferences != nil && layout == .mushaf ? .all : [.horizontal, .bottom])
        }
        .statusBarHidden(verseReferences != nil && layout == .mushaf)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .overlay(alignment: .top) {
            ZStack(alignment: .top) {
                if (layout == .byVerse || selectedIndex == nil) && (backVisible || voiceOverEnabled) {
                    readerHeader.transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .clipped()
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: backVisible)
        .overlay(alignment: .bottom) {
            if layout == .mushaf {
                if let selectedIndex, verses.indices.contains(selectedIndex) {
                    versePanel(for: verses[selectedIndex])
                } else if let onComplete, backVisible || voiceOverEnabled {
                    VirdPageConfirmation(action: onComplete)
                } else if displaysHint {
                    Text("Oyatni tinglash yoki saqlash uchun uni bosib turing.")
                        .font(.subheadline).padding(12).background(.regularMaterial, in: RoundedRectangle(cornerRadius: AppRadius.control))
                        .padding().allowsHitTesting(false)
                }
            }
        }
        .task(id: layout) {
            guard layout == .mushaf, !shownHint else { return }
            shownHint = true
            displaysHint = true
            do { try await Task.sleep(nanoseconds: 5_000_000_000) } catch { return }
            displaysHint = false
        }
        .sheet(isPresented: $readerSettings) {
            ReaderSettings(readerLayout: Binding(get: { layout }, set: {
                opensInMushaf = false
                preferences.layout = $0
            }))
        }
        .alert("Oyatga o‘tish", isPresented: $showsJump) {
            TextField("Oyat raqami", text: $verseNumber).keyboardType(.numberPad)
            Button("Bekor qilish", role: .cancel) {}
            Button("O‘tish") {
                guard let verse = jumpTarget else { return }
                if layout == .mushaf {
                    openingHighlight = verse - 1
                    mushaf.pane?.goToVerse(verse)
                } else {
                    listRail.control?.onSelect?(verse)
                }
                backVisible = false
            }.disabled(jumpTarget == nil)
        } message: { Text("\(readerTitle) · 1–\(verses.count)") }
        .task(id: lastReaderTap) {
            do { try await Task.sleep(nanoseconds: 3_000_000_000) } catch { return }
            backVisible = false
        }
        .background {
            ReaderBackGesture { dismiss() }
        }
        .accessibilityAction(.escape) { dismiss() }
        .onAppear { savePosition(currentVerse) }
        .onDisappear { audio.stop() }
        .onChange(of: selectedIndex) { _ in audio.stop() }
        .onChange(of: layout) { _ in audio.stop() }
        .onChange(of: menus.preferences) { value in if !value.contains(.qori) { audio.stop() } }
        .alert("Qiroatni eshitib bo‘lmadi", isPresented: $audio.failed) {
            Button("Yopish") {}
        } message: { Text("Internet aloqasini tekshirib, oyatni yana bosing.") }
    }

    private func revealHeader() {
        selectedIndex = nil
        openingHighlight = nil
        displaysHint = false
        backVisible = true
        lastReaderTap = Date()
    }

    private var jumpTarget: Int? {
        guard let verse = Int(verseNumber), (1...verses.count).contains(verse) else { return nil }
        return verse
    }

    private var jumpButton: some View {
        Button("Oyatga o‘tish") {
            verseNumber = ""
            showsJump = true
        }.font(.subheadline.weight(.semibold)).frame(minHeight: AppControl.minimumHeight)
            .accessibilityValue("\(currentVerse)-oyat")
    }

    private func recordPosition(_ position: Int) {
        guard currentVerse != position else { return }
        currentVerse = position
        savePosition(position)
    }

    private func savePosition(_ position: Int) {
        guard verseReferences == nil, verses.indices.contains(position - 1) else { return }
        UserDefaults.qoriReading.set(VerseBookmarks.key(verses[position - 1]), forKey: "qori.lastVerse")
    }

    private var readerHeader: some View {
        HStack(spacing: 6) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.backward").appIconTarget()
            }
            .accessibilityLabel(backLabel).accessibilityIdentifier("qori.reader.back")
            VStack(alignment: .leading, spacing: 1) {
                if let pageNumber, layout == .byVerse {
                    Text("\(pageNumber)-sahifa").font(.title2.weight(.semibold))
                    Text(readerTitle).font(.caption).lineLimit(2)
                } else {
                    Text(readerTitle).font(.title2.weight(.semibold)).lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).multilineTextAlignment(.leading)
            if verseReferences == nil { jumpButton }
            Button { readerSettings = true } label: {
                Image(systemName: "gearshape").appIconTarget()
            }
            .accessibilityLabel("O‘qish sozlamalari").accessibilityIdentifier("qori.reader.settings")
        }
        .buttonStyle(.plain).foregroundStyle(.white)
        .padding(.horizontal, 8)
        .background(Color.black, ignoresSafeAreaEdges: [])
    }

    private func versePanel(for verse: Verse) -> some View {
        let saved = bookmarks.contains(verse)
        let title = "\(surahNames[verse.surahID] ?? readerTitle) · \(verse.id)-oyat"
        let actions = fontScale > 1.1 ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 10))
        return VStack(spacing: 8) {
            HStack {
                SheetCloseButton { selectedIndex = nil }
                Spacer()
                Text(title).font(.headline)
                Spacer()
                Color.clear.frame(width: AppControl.minimumHeight, height: 1)
            }
            actions {
                recitationButton(for: verse, title: title)
                    .accessibilityIdentifier("qori.listen.\(verse.surahID).\(verse.id)")
                Button {
                    bookmarks.save(verse)
                    selectedIndex = nil
                } label: {
                    Label(saved ? "Saqlangan" : "Saqlash", systemImage: saved ? "bookmark.fill" : "bookmark")
                }
                .buttonStyle(AppPrimaryButtonStyle())
                .disabled(saved).accessibilityIdentifier("qori.bookmark.save")
            }
        }
        .padding(.horizontal).padding(.bottom, 12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: AppRadius.card))
        .padding(.horizontal, 12).padding(.bottom, 6)
    }

    private var verseList: some View {
        GeometryReader { viewport in
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: AppSpacing.cardGap) {
                        ForEach(1..<(verses.count + 1), id: \.self) { position in
                            let index = position - 1
                            let verse = verses[index]
                            let last = index + 1 == verses.count
                            VStack(alignment: .leading, spacing: 10) {
                                verseCard(verse, index: index)
                                if verses.showsPageFooter(after: index) {
                                    VStack(spacing: 6) {
                                        Text(verbatim: String(verse.tajwid.page))
                                            .font(.caption.monospacedDigit())
                                            .foregroundStyle(Palette.mutedInk)
                                            .accessibilityLabel("\(verse.tajwid.page)-sahifa")
                                        Divider()
                                    }
                                    .padding(.vertical, 6)
                                }
                                if last && verseReferences == nil { credits }
                            }
                            // The final verse can stop at the same reading position as the others.
                            .frame(minHeight: last ? viewport.size.height : nil, alignment: .topLeading)
                            .background {
                                GeometryReader { row in
                                    let bounds = row.frame(in: .named("verseList"))
                                    Color.clear.preference(key: VisibleVerse.self, value:
                                        bounds.maxY > 1 && bounds.minY < viewport.size.height ? index + 1 : nil)
                                }
                            }
                            .id(index + 1)
                        }
                    }
                    .padding(.horizontal, AppSpacing.pageInset)
                    .onGeometryChange(for: CGFloat.self) { list in
                        list.frame(in: .named("verseList")).minY
                    } action: { _ in
                        // Keep the indicator up while the list coasts after the finger lifts.
                        if let rail = listRail.control, !rail.isHidden { rail.showWhileScrolling() }
                    }
                }
                .scrollIndicators(.hidden)
                .simultaneousGesture(DragGesture(minimumDistance: 3).onChanged { _ in
                    listAnchor = nil
                    listRail.control?.showWhileScrolling()
                })
                .accessibilityIdentifier("qori.byVerse.list")
                .coordinateSpace(name: "verseList")
                .onPreferenceChange(VisibleVerse.self) { verse in
                    guard let verse, listAnchor == nil || listAnchor == verse else { return }
                    listAnchor = nil
                    recordPosition(verse)
                }
                .onAppear {
                    if currentVerse > 1 {
                        listAnchor = currentVerse
                        proxy.scrollTo(currentVerse, anchor: .top)
                    }
                }
                .overlay(alignment: .leading) {
                    VerseListRail(connection: listRail, count: verses.count, current: currentVerse,
                                  verseReferences: verseReferences) { verse in
                        listAnchor = verse
                        recordPosition(verse)
                        proxy.scrollTo(verse, anchor: .top)
                    }
                    .frame(width: VerseRail.touchWidth)
                }
            }
        }
    }

    private func recitationButton(for verse: Verse, title: String) -> some View {
        let active = audio.isActive(surah: verse.surahID, verse: verse.id)
        let loading = active && audio.isLoading
        let icon = Group {
            if loading {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: active ? "stop.fill" : "play.fill")
            }
        }.frame(width: 28, height: 28)
        return Button {
            audio.toggle(surah: verse.surahID, verse: verse.id, reciter: preferences.reciter)
        } label: {
            if layout == .mushaf {
                HStack(spacing: 6) {
                    icon
                    Text(active ? "To‘xtatish" : "Tinglash").font(.headline)
                }
                .frame(maxWidth: .infinity, minHeight: AppControl.primaryHeight)
                .background(Palette.green.opacity(0.12), in: RoundedRectangle(cornerRadius: AppRadius.primaryButton))
                .contentShape(Rectangle())
            } else {
                HStack(spacing: 6) {
                    icon.background(Palette.green.opacity(0.09), in: RoundedRectangle(cornerRadius: 8))
                    Text(title).font(.subheadline.weight(.semibold))
                }.frame(minHeight: AppControl.minimumHeight).contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain).foregroundStyle(Palette.green)
        .accessibilityLabel(active ? "Qiroatni to‘xtatish" : "\(title)ni tinglash")
        .accessibilityValue(loading ? "Yuklanmoqda" : "")
    }

    private func verseCard(_ verse: Verse, index: Int) -> some View {
        let title = (surahNames.count > 1 ? (surahNames[verse.surahID] ?? "") + " · " : "") + "\(verse.id)-oyat"
        return VStack(alignment: .leading, spacing: 4) {
            VerseText(verse: verse)
            HStack(spacing: 8) {
                recitationButton(for: verse, title: title)
                Spacer()
                if verseReferences == nil {
                    let saved = bookmarks.contains(verse)
                    Button { bookmarks.save(verse) } label: {
                        Image(systemName: saved ? "bookmark.fill" : "bookmark")
                            .appIconTarget()
                    }
                    .disabled(saved)
                    .accessibilityLabel("\(verse.id)-oyatni saqlash")
                    .accessibilityValue(saved ? "Saqlangan" : "Saqlanmagan")
                    .accessibilityIdentifier("qori.bookmark.\(verse.surahID).\(verse.id)")
                }
                if preferences.showTranslation, verse.note != nil {
                    Button {
                        if !expandedNotes.insert(index).inserted { expandedNotes.remove(index) }
                    } label: {
                        HStack(spacing: 4) {
                            Text("Izoh")
                            Image(systemName: expandedNotes.contains(index) ? "chevron.down" : "chevron.right")
                                .font(.caption)
                        }.appIconTarget()
                    }.accessibilityValue(expandedNotes.contains(index) ? "Ochiq" : "Yopiq")
                    .accessibilityIdentifier("qori.note.\(verse.surahID).\(verse.id)")
                }
            }.foregroundStyle(Palette.green).buttonStyle(.plain)
            if preferences.showTranslation, expandedNotes.contains(index), let note = verse.note {
                Text(verbatim: note)
                    .font(.custom("HelveticaNeue", size: CGFloat(preferences.translationSize), relativeTo: .body))
            }
        }.padding(.horizontal, 14).padding(.vertical, 8)
            .background(preferences.page.ink.opacity(0.035), in: RoundedRectangle(cornerRadius: AppRadius.card))
    }

    private var credits: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Tarjima · Muhammad Sodiq Muhammad Yusuf")
            Link("Matn manbasi · Tanzil Project", destination: URL(string: "https://tanzil.net")!)
            Link("Rangli tajvid · QUL", destination: URL(string: "https://qul.tarteel.ai/resources/quran-script/47")!)
            Link("Qiroat · EveryAyah", destination: URL(string: "https://everyayah.com/")!)
        }.font(.footnote).padding(.vertical, 8)
    }
}

// Recognize a horizontal edge swipe without taking vertical drags from the verse rail.
private struct ReaderBackGesture: UIViewRepresentable {
    let goBack: () -> Void

    func makeUIView(context: Context) -> Attachment { Attachment() }
    func updateUIView(_ view: Attachment, context: Context) { view.goBack = goBack }

    final class Attachment: UIView, UIGestureRecognizerDelegate {
        var goBack: (() -> Void)?
        private lazy var swipe: UIPanGestureRecognizer = {
            let recognizer = UIPanGestureRecognizer(target: self, action: #selector(didSwipe(_:)))
            // Once the horizontal back swipe wins, the rail must discard its pending jump.
            recognizer.cancelsTouchesInView = true
            recognizer.delegate = self
            return recognizer
        }()

        override func didMoveToWindow() {
            super.didMoveToWindow()
            swipe.view?.removeGestureRecognizer(swipe)
            window?.addGestureRecognizer(swipe)
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            let start = touch.location(in: self)
            return bounds.contains(start) && start.x <= 32
        }

        override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            let motion = swipe.velocity(in: self)
            return motion.x > abs(motion.y)
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { true }

        @objc private func didSwipe(_ sender: UIPanGestureRecognizer) {
            if sender.state == .ended, sender.translation(in: self).x > 64 { goBack?() }
        }
    }
}

private struct VisibleVerse: PreferenceKey {
    static let defaultValue: Int? = nil
    static func reduce(value: inout Int?, nextValue: () -> Int?) {
        if let next = nextValue() { value = min(value ?? next, next) }
    }
}

private struct VerseListRail: UIViewRepresentable {
    final class Connection { weak var control: VerseRail? }

    let connection: Connection
    let count: Int
    let current: Int
    let verseReferences: [String]?
    let select: (Int) -> Void

    final class Overlay: UIView {
        let rail = VerseRail()

        override init(frame: CGRect) {
            super.init(frame: frame)
            rail.tintTrack(UIColor(Palette.green))
            rail.accessibilityIdentifier = "qori.byVerse.verseRail"
            addSubview(rail)
        }

        required init?(coder: NSCoder) { fatalError() }

        override func layoutSubviews() {
            super.layoutSubviews()
            rail.frame = bounds
        }

        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
            rail.hitTest(point, with: event)
        }
    }

    func makeUIView(context: Context) -> Overlay {
        let overlay = Overlay()
        connection.control = overlay.rail
        return overlay
    }

    func updateUIView(_ overlay: Overlay, context: Context) {
        let rail = overlay.rail
        if rail.verseReferences != verseReferences { rail.verseReferences = verseReferences }
        if rail.count != count { rail.count = count }
        rail.current = current
        rail.onSelect = select
    }
}
