import Foundation
import CoreText

@main struct QuranBundleChecks {
    static func main() throws {
        let directory = URL(fileURLWithPath: CommandLine.arguments[1])
        let chapters = try Quran.load(from: directory)
        precondition(chapters.count == 114 && chapters[0].verses.count == 7)
        precondition(chapters[1].verses.count == 286 && chapters[113].verses.count == 6)
        precondition(chapters.flatMap(\.verses).count == 6236)
        precondition(chapters.flatMap(\.verses).allSatisfy {
            !$0.uthmani.isEmpty && !$0.simple.isEmpty && !$0.translation.isEmpty
        })
        let fotiha = chapters[0].verses[0]
        let baqaraThree = chapters[1].verses[2]
        precondition(baqaraThree.note?.hasPrefix("Ушбу оятда") == true)
        precondition(baqaraThree.translation.hasSuffix("нафақа қилурлар."))
        for verse in chapters.flatMap(\.verses) {
            for (text, basmala) in [(verse.simple, fotiha.simple), (verse.uthmani, fotiha.uthmani)] {
                let body = verse.verseBody(in: text)
                if verse.id == 1 && verse.surahID != 1 && verse.surahID != 9 {
                    // At 95:1 and 97:1 the initial ba carries an additional shadda.
                    let opening = [95, 97].contains(verse.surahID)
                        ? basmala.replacingOccurrences(of: "بِ", with: "بِّ", options: .anchored)
                        : basmala
                    precondition(verse.hasOpeningBasmala && !body.isEmpty && text == opening + " " + body)
                } else {
                    precondition(!verse.hasOpeningBasmala && body == text)
                }
            }
        }
        let byPage = Dictionary(grouping: chapters.flatMap(\.verses), by: { $0.tajwid.page })
        for chapter in chapters {
            let verses = chapter.verses
            let pages = Set(verses.map { $0.tajwid.page }).sorted()
            let ends = verses.indices.filter { verses.showsPageFooter(after: $0) }
            precondition(ends.map { verses[$0].tajwid.page } == (pages.count > 1 ? pages : []))
            for end in ends where end + 1 < verses.count {
                precondition(verses[end + 1].tajwid.page == verses[end].tajwid.page + 1)
            }
        }
        precondition(Set(byPage.keys) == Set(1...604))
        for (page, verses) in byPage {
            let file = directory.appendingPathComponent("Tajwid/p\(page).ttf.zlib")
            let packed = try NSData(contentsOf: file, options: [])
            let data = try packed.decompressed(using: .zlib)
            let provider = CGDataProvider(data: data as CFData)!
            let font = CTFontCreateWithGraphicsFont(CGFont(provider)!, 30, nil, nil)
            precondition(CTFontGetSymbolicTraits(font).contains(.traitColorGlyphs))
            for verse in verses {
                let chars = Array(verse.tajwid.glyphs.utf16)
                var glyphs = [CGGlyph](repeating: 0, count: chars.count)
                precondition(CTFontGetGlyphsForCharacters(font, chars, &glyphs, chars.count),
                             "Missing glyph in \(verse.surahID):\(verse.id) on page \(page)")
            }
        }
        for filename in ["AmiriQuranColored.ttf", "AmiriQuran-OFL.txt", "prayer-regions.json", "prayer-chime.wav"] {
            let data = try Data(contentsOf: directory.appendingPathComponent(filename))
            precondition(!data.isEmpty)
        }
        print("PASS: actual app bundle contains complete Quran, translations, font and prayer resources")
    }
}
