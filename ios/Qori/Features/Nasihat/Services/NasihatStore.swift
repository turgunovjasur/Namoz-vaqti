import Foundation
import Combine
import PDFKit
import CryptoKit

// Older installations have the same PDF and a corpus split at changes of speaker.
// This index upgrades that exact corpus offline, including downloads from an older server.
private struct BukhariBoundaries: Decodable {
    static let bookID = "al-jomi-as-sahih-1"
    let legacySHA256: String
    let groups: [[String]]
    let overrides: [String: AdvicePassage]

    func restore(_ corpus: AdviceCorpus, from data: Data) throws -> AdviceCorpus {
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard digest == legacySHA256 else { throw CocoaError(.fileReadCorruptFile) }
        let original = Dictionary(uniqueKeysWithValues: corpus.passages.map { ($0.id, $0) })
        let reports = try groups.map { ids -> AdvicePassage in
            guard let id = ids.first else { throw CocoaError(.fileReadCorruptFile) }
            if let corrected = overrides[id] { return corrected }
            let parts = try ids.map { id in
                guard let part = original[id] else { throw CocoaError(.fileReadCorruptFile) }
                return part
            }
            guard let first = parts.first, let last = parts.last else { throw CocoaError(.fileReadCorruptFile) }
            return AdvicePassage(id: first.id, text: parts.map(\.text).joined(separator: " "),
                                 pageStart: first.pageStart, pageEnd: last.pageEnd, reference: first.reference,
                                 chapter: first.chapter, kind: "narration",
                                 legacyIDs: ids.count > 1 ? Array(ids.dropFirst()) : nil)
        }
        return AdviceCorpus(title: corpus.title, author: corpus.author, translator: corpus.translator, passages: reports)
    }
}

// The index stores chapter introductions verbatim and references the downloaded
// narrations by ID, so existing installations can assemble the same chapters offline.
private struct BukhariChapter: Decodable {
    let chapter: String
    let pageStart: Int
    let pageEnd: Int
    let parts: [String]

    enum CodingKeys: String, CodingKey {
        case chapter, parts
        case pageStart = "page_start", pageEnd = "page_end"
    }

    static func assemble(_ corpus: AdviceCorpus, index: Data, pages: Int) throws -> AdviceCorpus {
        let chapters = try JSONDecoder().decode([Self].self, from: index)
        var reports = Dictionary(uniqueKeysWithValues: corpus.passages.map { ($0.id, $0) })
        let passages = try chapters.enumerated().map { offset, entry in
            guard !entry.chapter.isEmpty, !entry.parts.isEmpty, entry.pageStart > 0,
                  entry.pageStart <= entry.pageEnd, entry.pageEnd <= pages else {
                throw CocoaError(.fileReadCorruptFile)
            }
            var aliases: [String] = []
            let paragraphs = try entry.parts.map { part in
                guard part.hasPrefix("bux1-") else { return part }
                guard let report = reports.removeValue(forKey: part) else { throw CocoaError(.fileReadCorruptFile) }
                aliases.append(report.id)
                aliases.append(contentsOf: report.legacyIDs ?? [])
                return report.text
            }
            return AdvicePassage(id: "bux1-chapter-\(offset + 1)", text: paragraphs.joined(separator: "\n\n"),
                                 pageStart: entry.pageStart, pageEnd: entry.pageEnd, reference: "",
                                 chapter: entry.chapter, kind: "chapter", legacyIDs: aliases)
        }
        guard reports.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        return AdviceCorpus(title: corpus.title, author: corpus.author, translator: corpus.translator, passages: passages)
    }
}

struct AdviceNotificationRoute: Equatable {
    let requestID = UUID()
    let deliveryID: String
}

@MainActor
final class NasihatStore: ObservableObject {
    @Published private(set) var books: [AdviceBook] = []
    @Published private(set) var state = AdviceState()
    @Published private(set) var downloaded: Set<String> = []
    @Published private(set) var damagedBooks: Set<String> = []
    @Published private(set) var downloading: Set<String> = []
    @Published var error: String?
    @Published private(set) var revision = 0
    @Published private(set) var now = Date()
    @Published private(set) var notificationRoute: AdviceNotificationRoute?
    private(set) var isEnabled: Bool
    private(set) var isAvailable = false
    private var installs: [String: Task<AdviceCorpus, Error>] = [:]
    private let clock: () -> Date
    var unread: [AdviceDelivery] { state.queue.unread(at: now) }
    var latestUnread: AdviceDelivery? { state.queue.latestUnread(at: now) }
    func delivery(id: String) -> AdviceDelivery? { state.queue.items.first { $0.id == id } }
    private var corpora: [String: AdviceCorpus] = [:]
    @Published private(set) var isReady = false
    private var libraryLoaded = false
    private var libraryTask: Task<Void, Never>?
    private var pendingNotificationID: String?
    private let root: URL
    private let resources: URL
    private let fetchBookFiles: @Sendable (AdviceBook, URL) async throws -> Void
    nonisolated static let booksURL = URL(string: "https://qa-assistant.uz/yordamchi/books/")!
    @Published private(set) var catalogError: String?
    private var fetchingCatalog = false
    private var cachedCatalog: URL { root.appendingPathComponent("catalog.json") }
    private var stateFile: URL { root.appendingPathComponent("state.json") }

    init(root: URL? = nil, catalogRoot: URL? = nil, clock: @escaping () -> Date = { Date() }, enabled: Bool = true, disabledAt: Date? = nil,
         fetchBookFiles: @escaping @Sendable (AdviceBook, URL) async throws -> Void = { try await NasihatStore.fetchRemoteFiles(book: $0, into: $1) }) {
        self.isEnabled = enabled
        self.clock = clock
        self.now = clock()
        self.root = root ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Nasihat", isDirectory: true)
        self.fetchBookFiles = fetchBookFiles
        self.resources = catalogRoot ?? Bundle.main.resourceURL!
        let catalog = resources.appendingPathComponent("catalog.json")
        do {
            try FileManager.default.createDirectory(at: self.root, withIntermediateDirectories: true)
            if let cached = try? Self.decodeCatalog(Data(contentsOf: cachedCatalog)) {
                books = cached
            } else {
                books = try Self.decodeCatalog(Data(contentsOf: catalog))
            }
            do {
                state = try JSONDecoder().decode(AdviceState.self, from: Data(contentsOf: stateFile))
            } catch CocoaError.fileReadNoSuchFile {
                // First launch has no saved history.
            }
            isAvailable = true
            setEnabled(enabled, disabledAt: disabledAt)
        } catch { self.error = "Nasihat ma’lumotlarini ochib bo‘lmadi. Tarixni saqlab qolish uchun o‘zgarishlar vaqtincha to‘xtatildi. Ilovani qayta ochib ko‘ring." }
    }

    deinit { libraryTask?.cancel() }

    private func startLibraryLoad(at date: Date) {
        guard libraryTask == nil else { return }
        error = nil
        libraryTask = Task.detached(priority: .userInitiated) { [weak self, books, root, resources, state] in
            var installed: [String: AdviceCorpus] = [:]
            var damaged: Set<String> = []
            for book in books {
                guard !Task.isCancelled else { return }
                let directory = root.appendingPathComponent(book.id)
                guard FileManager.default.fileExists(atPath: directory.path) else { continue }
                do { installed[book.id] = try Self.loadCorpus(book: book, directory: directory, resources: resources) }
                catch { damaged.insert(book.id) }
            }
            guard !Task.isCancelled else { return }
            let migrated = Self.migrate(state, at: date, books: books, corpora: installed)
            await self?.finishLibraryLoad(state: migrated, installed: installed, damaged: damaged)
        }
    }

    private func finishLibraryLoad(state: AdviceState, installed: [String: AdviceCorpus], damaged: Set<String>) {
        guard !Task.isCancelled, isEnabled else { return }
        libraryTask = nil
        corpora = installed
        downloaded = Set(installed.keys)
        damagedBooks = damaged
        activate(state)
    }

    @discardableResult
    func waitUntilReady() async -> Bool {
        guard isEnabled else { return false }
        let initialization = libraryTask
        await initialization?.value
        return isReady && initialization?.isCancelled != true && !Task.isCancelled
    }

    nonisolated private static func migrate(_ state: AdviceState, at date: Date, books: [AdviceBook],
                                            corpora: [String: AdviceCorpus]) -> AdviceState {
        var next = state
        var byID: [String: SavedAdvice] = [:]
        for book in books {
            for passage in corpora[book.id]?.passages ?? [] {
                let advice = SavedAdvice(book: book, passage: passage)
                byID[advice.id] = advice
                for id in passage.legacyIDs ?? [] { byID["\(book.id)/\(id)"] = advice }
            }
        }
        func updatedSnapshot(_ advice: SavedAdvice) -> SavedAdvice {
            guard let updated = byID[advice.id],
                  updated.passage.reference == advice.passage.reference else { return advice }
            return updated
        }
        var bookmarks = Set<String>()
        next.saved = next.saved.map(updatedSnapshot).filter { bookmarks.insert($0.id).inserted }
        for index in next.queue.items.indices {
            next.queue.items[index].advice = updatedSnapshot(next.queue.items[index].advice)
        }
        if let old = next.current, next.queue.items.isEmpty {
            let advice = updatedSnapshot(old)
            next.queue.items = [AdviceDelivery(advice: advice, dueAt: next.shownAt ?? date, activatedAt: date, number: 1)]
            next.queue.usedPassageIDs.insert(advice.id)
            next.queue.nextNumber = 2
            next.queue.nextDueAt = next.preferences.nextAllowed(onOrAfter: date.addingTimeInterval(next.preferences.interval))
        }
        next.current = nil
        next.shownAt = nil
        // Several old deliveries may now refer to a single chapter. Keep the earliest pending delivery.
        let bookID = BukhariBoundaries.bookID
        var pending = Set<String>()
        let previousItems = next.queue.items
        next.queue.items.removeAll { item in
            guard item.readAt == nil, item.advice.book.id == bookID else { return false }
            if corpora[bookID] != nil {
                guard byID[item.advice.id] != nil else { return true }
            } else if !item.advice.passage.isBookChapter && !item.advice.passage.isChapterNarration {
                return true
            }
            return !pending.insert(item.advice.id).inserted
        }
        if next.queue.items.count != previousItems.count {
            if next.queue.unread(at: date).isEmpty { next.queue.pausedUntilRead = false }
            if !next.queue.items.contains(where: { $0.readAt == nil }),
               let firstDue = previousItems.filter({ $0.readAt == nil }).map(\.dueAt).min() {
                next.queue.nextDueAt = next.preferences.nextAllowed(onOrAfter: max(date, firstDue))
            }
        }
        if corpora[bookID] != nil {
            next.queue.usedPassageIDs = Set(next.queue.usedPassageIDs.compactMap { id in
                id.hasPrefix(bookID + "/") ? byID[id]?.id : id
            })
        }
        if next.hadithVersion < 1 {
            next.queue.migrateToHadiths(at: date, preferences: next.preferences, corpora: corpora)
            next.hadithVersion = 1
        }
        return next
    }

    private func activate(_ loaded: AdviceState) {
        let date = clock()
        var next = loaded
        if next.modulePausedAt != nil {
            next.queue.resume(at: date, preferences: next.preferences)
            next.modulePausedAt = nil
        }
        next.queue.reconcile(at: date, preferences: next.preferences, books: books, corpora: corpora)
        do {
            if next != state { try commit(next) }
            now = date
            libraryLoaded = true
            isReady = true
            if let id = pendingNotificationID {
                pendingNotificationID = nil
                openNotification(id: id)
            }
        } catch { self.error = "Nasihat holati saqlanmadi. \(error.localizedDescription)" }
    }

    func setEnabled(_ value: Bool, disabledAt: Date? = nil) {
        isEnabled = value
        guard isAvailable else { return }
        if value {
            if isReady { refresh() }
            else if libraryLoaded { activate(state) }
            else { startLibraryLoad(at: clock()) }
            return
        }
        libraryTask?.cancel()
        libraryTask = nil
        installs.values.forEach { $0.cancel() }
        pendingNotificationID = nil
        notificationRoute = nil
        isReady = false
        guard state.modulePausedAt == nil else { return }
        let stopped = disabledAt ?? clock()
        var next = state
        next.queue.suspend(at: stopped)
        next.modulePausedAt = stopped
        do { try commit(next) }
        catch { self.error = "Nasihat holati saqlanmadi. \(error.localizedDescription)" }
    }

    func localPDF(_ book: AdviceBook) -> URL { root.appendingPathComponent(book.id).appendingPathComponent(book.pdf) }
    func isSaved(_ advice: SavedAdvice) -> Bool { state.saved.contains { $0.id == advice.id } }

    private func commit(_ next: AdviceState) throws {
        guard isAvailable else { throw CocoaError(.fileReadCorruptFile) }
        try JSONEncoder().encode(next).write(to: stateFile, options: .atomic)
        state = next
        revision += 1
    }

    func savePreferences(_ preferences: AdvicePreferences) -> Bool {
        guard isReady else { return false }
        var preferences = preferences
        preferences.order = .sequential
        var next = state
        let date = clock()
        next.queue.reconfigure(at: date, old: state.preferences, new: preferences)
        next.preferences = preferences
        next.queue.reconcile(at: date, preferences: preferences, books: books, corpora: corpora)
        do {
            try commit(next)
            refresh()
            return true
        } catch {
            self.error = "Sozlamalar saqlanmadi. \(error.localizedDescription)"
            return false
        }
    }

    func toggleSaved(_ advice: SavedAdvice) {
        guard isReady else { return }
        var next = state
        if isSaved(advice) { next.saved.removeAll { $0.id == advice.id } }
        else { next.saved.insert(advice, at: 0) }
        do { try commit(next) }
        catch { self.error = "Nasihatni saqlab bo‘lmadi. \(error.localizedDescription)" }
    }

    func refresh(at date: Date? = nil, calendar: Calendar = .current) {
        guard isReady else { return }
        let instant = date ?? clock()
        var next = state
        next.queue.reconcile(at: instant, preferences: next.preferences, books: books, corpora: corpora, calendar: calendar)
        guard next.queue != state.queue else { return }
        now = instant
        do { try commit(next) }
        catch { self.error = "Nasihat navbati saqlanmadi. \(error.localizedDescription)" }
    }

    @discardableResult
    func markRead(id: String) -> Bool {
        guard isReady else { return false }
        let instant = clock()
        now = instant
        var next = state
        next.queue.markRead(id: id, at: instant, preferences: next.preferences)
        guard next.queue != state.queue else { return false }
        next.queue.reconcile(at: instant, preferences: next.preferences, books: books, corpora: corpora)
        do { try commit(next); return true }
        catch { self.error = "O‘qilganlik tasdig‘i saqlanmadi. \(error.localizedDescription)"; return false }
    }

    func openNotification(id: String) {
        guard isAvailable, isEnabled else { return }
        guard isReady else { pendingNotificationID = id; return }
        refresh()
        guard let item = delivery(id: id), item.isDue(at: now) else { return }
        notificationRoute = AdviceNotificationRoute(deliveryID: id)
    }

    func download(_ book: AdviceBook) async {
        guard await waitUntilReady(), books.contains(book), !downloading.contains(book.id), !downloaded.contains(book.id) else { return }
        downloading.insert(book.id)
        defer { downloading.remove(book.id); installs.removeValue(forKey: book.id) }
        let destination = root.appendingPathComponent(book.id, isDirectory: true)
        let staging = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: staging) }
        let fetch = fetchBookFiles
        let resources = self.resources
        do {
            let install = Task.detached(priority: .userInitiated) {
                try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
                try await fetch(book, staging)
                try Task.checkCancellation()
                return try Self.loadCorpus(book: book, directory: staging, resources: resources)
            }
            installs[book.id] = install
            let corpus = try await withTaskCancellationHandler(operation: { try await install.value }, onCancel: { install.cancel() })
            guard isEnabled, !Task.isCancelled, !install.isCancelled else { return }
            if damagedBooks.contains(book.id) && FileManager.default.fileExists(atPath: destination.path) {
                _ = try FileManager.default.replaceItemAt(destination, withItemAt: staging)
            } else {
                try FileManager.default.moveItem(at: staging, to: destination)
            }
            corpora[book.id] = corpus
            damagedBooks.remove(book.id)
            downloaded.insert(book.id)
            activate(Self.migrate(state, at: clock(), books: books, corpora: corpora))
        } catch { if isEnabled, !Task.isCancelled, !(error is CancellationError) { self.error = "Kitob yuklanmadi. \(error.localizedDescription)" } }
    }

    nonisolated private static func decodeCatalog(_ data: Data) throws -> [AdviceBook] {
        let books = try JSONDecoder().decode([AdviceBook].self, from: data)
        var ids = Set<String>()
        let components = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789-_")
        func valid(_ value: String) -> Bool {
            !value.isEmpty && value.utf8.count <= 200 &&
                value.unicodeScalars.allSatisfy(components.contains)
        }
        func validFile(_ name: String, suffix: String) -> Bool {
            name.hasSuffix(suffix) && valid(String(name.dropLast(suffix.count)))
        }
        guard books.allSatisfy({ book in
            valid(book.id) && ids.insert(book.id).inserted && !book.title.isEmpty &&
                book.corpus != "catalog.json" && validFile(book.pdf, suffix: ".pdf") &&
                validFile(book.corpus, suffix: ".json")
        }) else { throw CocoaError(.fileReadCorruptFile) }
        return books
    }

    func refreshCatalog(fetch: @Sendable () async throws -> Data = {
        let request = URLRequest(url: NasihatStore.booksURL.appendingPathComponent("catalog.json"),
                                 cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        let (data, response) = try await URLSession.shared.data(for: request)
        try NasihatStore.checkResponse(response)
        return data
    }) async {
        guard await waitUntilReady(), !fetchingCatalog else { return }
        fetchingCatalog = true
        defer { fetchingCatalog = false }
        do {
            let online = try Self.decodeCatalog(try await fetch())
            try Task.checkCancellation()
            guard isEnabled else { return }
            let listed = Set(online.map(\.id))
            let local = books.filter { downloaded.contains($0.id) || downloading.contains($0.id) }
            let merged = online.map { entry in local.first { $0.id == entry.id } ?? entry }
                + books.filter { !listed.contains($0.id) && (local.contains($0) || damagedBooks.contains($0.id)) }
            try JSONEncoder().encode(merged).write(to: cachedCatalog, options: .atomic)
            books = merged
            catalogError = nil
        } catch {
            if !Task.isCancelled { catalogError = "Katalog yangilanmadi. Qayta urinish uchun ro‘yxatni pastga torting." }
        }
    }

    nonisolated private static func checkResponse(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.url?.scheme == "https", http.url?.host == booksURL.host else {
            throw URLError(.badServerResponse)
        }
    }

    nonisolated static func fetchRemoteFiles(book: AdviceBook, into directory: URL) async throws {
        for name in [book.pdf, book.corpus] {
            try Task.checkCancellation()
            let (file, response) = try await URLSession.shared.download(from: booksURL.appendingPathComponent(name))
            try checkResponse(response)
            try FileManager.default.moveItem(at: file, to: directory.appendingPathComponent(name))
        }
    }

    nonisolated private static func loadCorpus(book: AdviceBook, directory: URL, resources: URL) throws -> AdviceCorpus {
        let data = try Data(contentsOf: directory.appendingPathComponent(book.corpus))
        var corpus = try JSONDecoder().decode(AdviceCorpus.self, from: data)
        if book.id == BukhariBoundaries.bookID, corpus.passages.allSatisfy({ $0.kind == nil }) {
            let index = try Data(contentsOf: resources.appendingPathComponent("bukhari-v1-boundaries.json"))
            corpus = try JSONDecoder().decode(BukhariBoundaries.self, from: index).restore(corpus, from: data)
        }
        try Task.checkCancellation()
        guard let pdf = PDFDocument(url: directory.appendingPathComponent(book.pdf)) else { throw CocoaError(.fileReadCorruptFile) }
        let pages = pdf.pageCount
        guard !corpus.passages.isEmpty,
              book.id != BukhariBoundaries.bookID || corpus.passages.allSatisfy(\.isChapterNarration),
              Set(corpus.passages.map(\.id)).count == corpus.passages.count,
              corpus.passages.allSatisfy({ !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.pageStart > 0 && $0.pageEnd >= $0.pageStart && $0.pageEnd <= pages }) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        if book.id == BukhariBoundaries.bookID {
            let index = try Data(contentsOf: resources.appendingPathComponent("bukhari-chapters.json"))
            return try BukhariChapter.assemble(corpus, index: index, pages: pages)
        }
        return corpus
    }
}
