import Foundation

struct TajwidVerse {
    let page: Int
    let glyphs: String

    init(_ record: String) throws {
        let fields = record.split(separator: "|", maxSplits: 1)
        guard fields.count == 2, let page = Int(fields[0]), (1...604).contains(page),
              !fields[1].isEmpty else { throw Quran.LoadError.invalidCorpus }
        self.page = page
        glyphs = String(fields[1])
    }
}

struct Verse: Identifiable {
    let surahID: Int
    let tajwid: TajwidVerse
    let id: Int
    let uthmani: String
    let simple: String
    let translation: String
    let note: String?

    // Fotiha 1:1 is the basmala itself. Tavba starts without one.
    var hasOpeningBasmala: Bool { id == 1 && surahID != 1 && surahID != 9 }

    func verseBody(in text: String) -> String {
        guard hasOpeningBasmala else { return text }
        // Both Tanzil scripts include the four opening words before the numbered text.
        let parts = text.split(separator: " ", maxSplits: 4)
        return parts.count == 5 ? String(parts[4]) : text
    }

    init(surahID: Int, id: Int, uthmani: String, simple: String, translated: String, tajwid: TajwidVerse) {
        self.surahID = surahID
        self.tajwid = tajwid
        self.id = id
        self.uthmani = uthmani
        self.simple = simple
        // Separate only a complete trailing commentary. Keep parenthetical words
        // within the translation itself (for example, in Fotiha 1:7).
        // A semicolon follows the closing parenthesis in the source for 2:3.
        let passage = translated.hasSuffix(");") ? translated.dropLast() : translated[...]
        if passage.last == ")" {
            var depth = 0
            for i in passage.indices.reversed() {
                if translated[i] == ")" { depth += 1 }
                if translated[i] == "(" { depth -= 1 }
                if depth == 0, i > translated.startIndex,
                   translated[translated.index(before: i)] == " " {
                    translation = String(translated[..<translated.index(before: i)])
                    note = String(passage[passage.index(after: i)..<passage.index(before: passage.endIndex)])
                    return
                }
                if depth <= 0 { break }
            }
        }
        translation = translated
        note = nil
    }
}

struct Surah: Identifiable {
    let id: Int
    let name: String
    let verses: [Verse]
}

extension Array where Element == Verse {
    func showsPageFooter(after index: Int) -> Bool {
        guard first?.tajwid.page != last?.tajwid.page else { return false }
        return index + 1 == count || self[index].tajwid.page != self[index + 1].tajwid.page
    }
}

enum Quran {
    enum LoadError: Error { case missingResource(String), invalidCorpus }

    static func load(from directory: URL) throws -> [Surah] {
        func read(_ filename: String) throws -> String {
            let url = directory.appendingPathComponent(filename)
            return try String(contentsOf: url, encoding: .utf8)
        }
        func chapters(_ filename: String) throws -> [[String]] {
            var result = Array(repeating: [String](), count: 114)
            for line in try read(filename).split(whereSeparator: \.isNewline) where !line.hasPrefix("#") {
                let fields = line.split(separator: "|", maxSplits: 2)
                guard fields.count == 3, let chapter = Int(fields[0]), (1...114).contains(chapter),
                      let number = Int(fields[1]), number == result[chapter - 1].count + 1 else {
                    throw LoadError.invalidCorpus
                }
                result[chapter - 1].append(String(fields[2]))
            }
            return result
        }
        let names = try read("surah-names.txt").split(whereSeparator: \.isNewline)
        let uthmani = try chapters("quran-uthmani.txt")
        let tajwid = try chapters("Tajwid/verses.txt")
        let simple = try chapters("quran-simple.txt")
        let translated = try chapters("uz-sodik.txt")
        guard names.count == 114, uthmani.allSatisfy({ !$0.isEmpty }),
              uthmani.map(\.count) == simple.map(\.count), uthmani.map(\.count) == translated.map(\.count),
              uthmani.map(\.count) == tajwid.map(\.count),
              uthmani.reduce(0, { $0 + $1.count }) == 6236 else { throw LoadError.invalidCorpus }
        return try names.indices.map { i in
            Surah(id: i + 1, name: String(names[i]), verses: try uthmani[i].indices.map { j in
                Verse(surahID: i + 1, id: j + 1, uthmani: uthmani[i][j], simple: simple[i][j],
                      translated: translated[i][j], tajwid: try TajwidVerse(tajwid[i][j]))
            })
        }
    }
}

enum Reciter: String, CaseIterable, Identifiable {
    case alafasy = "Alafasy_128kbps"
    case husary = "Husary_128kbps"
    var id: Self { self }
    var name: String { self == .alafasy ? "Mishari Alafasiy" : "Mahmud Xalil Husariy" }

    func audioURL(surah: Int, verse: Int) -> URL {
        let file = String(format: "%03d%03d.mp3", surah, verse)
        return URL(string: "https://everyayah.com/data/")!.appendingPathComponent(rawValue).appendingPathComponent(file)
    }
}
