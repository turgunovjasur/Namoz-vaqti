import Foundation
import Combine
@main struct Check {
    @MainActor static func main() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("nasihat-check-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let catalog = URL(fileURLWithPath: CommandLine.arguments[1])
        let pack = URL(fileURLWithPath: CommandLine.arguments[2])
        let fetch: @Sendable (AdviceBook, URL) async throws -> Void = { book, directory in
            for name in [book.pdf, book.corpus] {
                try FileManager.default.copyItem(at: pack.appendingPathComponent(name), to: directory.appendingPathComponent(name))
            }
        }
        let now = Date()
        let store = NasihatStore(root: root, catalogRoot: catalog, clock: { now }, fetchBookFiles: fetch)
        await store.waitUntilReady()
        precondition(store.error == nil && !store.books.isEmpty && store.unread.isEmpty)
        let book = store.books.first { $0.id == "riyozus-solihiyn" }!
        let damagedRoot = root.appendingPathComponent("damaged-history")
        try FileManager.default.createDirectory(at: damagedRoot, withIntermediateDirectories: true)
        let historyFile = damagedRoot.appendingPathComponent("state.json")
        let damagedHistory = Data(#"{"saved":[{"book":"unfinished"#.utf8)
        try damagedHistory.write(to: historyFile)
        let locked = NasihatStore(root: damagedRoot, catalogRoot: catalog)
        precondition(locked.error != nil && !locked.isAvailable)
        locked.refresh()
        locked.setEnabled(false)
        locked.setEnabled(true)
        let savedSettings = locked.savePreferences(AdvicePreferences())
        let afterAttempts = try Data(contentsOf: historyFile)
        precondition(afterAttempts == damagedHistory, "An unreadable history file must survive refresh, module toggles and settings writes")
        precondition(!savedSettings && locked.revision == 0)
        let bookmark = SavedAdvice(book: book, passage: AdvicePassage(id: "kept", text: "Saqlangan nasihat", pageStart: 1, pageEnd: 1, reference: "1"))
        locked.toggleSaved(bookmark)
        let afterBookmark = try Data(contentsOf: historyFile)
        precondition(afterBookmark == damagedHistory && locked.state.saved.isEmpty)
        for raw in [#"{"hadithVersion":2,"saved":[]}"#, #"{"futureHistory":{"entries":[]}}"#] {
            let unsupported = Data(raw.utf8)
            try unsupported.write(to: historyFile)
            let future = NasihatStore(root: damagedRoot, catalogRoot: catalog)
            await future.waitUntilReady()
            future.refresh()
            future.setEnabled(false)
            precondition(!future.isAvailable && !future.savePreferences(AdvicePreferences()))
            let unchanged = try Data(contentsOf: historyFile)
            precondition(unchanged == unsupported)
        }
        var recoveredState = AdviceState()
        recoveredState.saved = [bookmark]
        try JSONEncoder().encode(recoveredState).write(to: historyFile)
        let recovered = NasihatStore(root: damagedRoot, catalogRoot: catalog)
        await recovered.waitUntilReady()
        precondition(recovered.isAvailable && recovered.state.saved == [bookmark])
        precondition(!FileManager.default.fileExists(atPath: catalog.appendingPathComponent(book.pdf).path))
        precondition(!FileManager.default.fileExists(atPath: catalog.appendingPathComponent(book.corpus).path))
        precondition(store.downloaded.isEmpty)
        let newBook = AdviceBook(id: "yangi-kitob", title: "Yangi kitob", author: book.author,
                                 translator: book.translator, description: "", pdf: "yangi.pdf", corpus: "yangi.json")
        let listing = try JSONEncoder().encode([book, newBook])
        await store.refreshCatalog { listing }
        precondition(store.books == [book, newBook] && store.downloaded.isEmpty)
        let cached = NasihatStore(root: root, catalogRoot: catalog)
        await cached.refreshCatalog { throw URLError(.notConnectedToInternet) }
        precondition(cached.books == [book, newBook] && cached.catalogError != nil)
        let invalid = Data(String(decoding: listing, as: UTF8.self).replacingOccurrences(of: "yangi.pdf", with: "../bad.pdf").utf8)
        await store.refreshCatalog { invalid }
        precondition(store.books == [book, newBook] && store.catalogError != nil)
        let failed = NasihatStore(root: root, catalogRoot: catalog, fetchBookFiles: { book, directory in
            try FileManager.default.copyItem(at: pack.appendingPathComponent(book.pdf), to: directory.appendingPathComponent(book.pdf))
            throw URLError(.networkConnectionLost)
        })
        await failed.download(book)
        precondition(failed.error != nil && failed.downloaded.isEmpty && failed.downloading.isEmpty)
        precondition(!FileManager.default.fileExists(atPath: root.appendingPathComponent(book.id).path))
        await store.download(book)
        await store.download(book)
        precondition(store.error == nil && store.downloaded.contains(book.id))
        precondition(!FileManager.default.fileExists(atPath: root.appendingPathComponent(newBook.id).path))
        await store.refreshCatalog { try JSONEncoder().encode([newBook]) }
        precondition(store.catalogError == nil && store.books == [newBook, book])
        var selected = AdvicePreferences(); selected.selectedBooks = [book.id]
        selected.startMinute = 0; selected.endMinute = 0
        precondition(store.savePreferences(selected))
        precondition(store.unread.count == 1 && store.state.queue.items.count == 3)
        var clockPublications = 0
        let observation = store.$now.dropFirst().sink { _ in clockPublications += 1 }
        let unchangedRevision = store.revision
        store.refresh(at: now.addingTimeInterval(15))
        precondition(clockPublications == 0 && store.revision == unchangedRevision,
                     "An unchanged queue must not invalidate every Nasihat view")
        observation.cancel()
        precondition(store.unread[0].advice.passage.reference == "1/1", "First delivery must be the first hadith")
        let first = store.unread[0]
        store.toggleSaved(first.advice)
        store.openNotification(id: first.id)
        precondition(store.unread.count == 1 && store.notificationRoute?.deliveryID == first.id)
        let later = now.addingTimeInterval(2 * 86400)
        let restored = NasihatStore(root: root, catalogRoot: catalog, clock: { later })
        precondition(!restored.isReady && restored.downloaded.isEmpty, "Launching must return before library validation completes")
        precondition(!restored.savePreferences(AdvicePreferences()) && !restored.markRead(id: first.id))
        restored.toggleSaved(first.advice)
        restored.openNotification(id: first.id)
        precondition(restored.notificationRoute == nil)
        await restored.waitUntilReady()
        precondition(restored.isReady && restored.notificationRoute?.deliveryID == first.id)
        precondition(restored.error == nil && restored.state.saved == [first.advice])
        precondition(restored.unread.count == 3 && restored.state.queue.pausedUntilRead)
        precondition(restored.markRead(id: first.id))
        precondition(restored.unread.count == 2 && restored.state.queue.pausedUntilRead)
        selected.selectedBooks = []
        precondition(restored.savePreferences(selected))
        precondition(restored.unread.count == 2, "Deselecting source must not discard unread advice")
        let twice = NasihatStore(root: root, catalogRoot: catalog, clock: { later })
        await twice.waitUntilReady()
        precondition(twice.unread.count == 2 && twice.state.queue.pausedUntilRead)
        precondition(twice.state.saved == [first.advice])

        // A broken first book must not hide the second book or block history updates.
        let brokenDirectory = root.appendingPathComponent(newBook.id)
        try FileManager.default.createDirectory(at: brokenDirectory, withIntermediateDirectories: true)
        let brokenFile = brokenDirectory.appendingPathComponent(newBook.corpus)
        let brokenBytes = Data("partial book".utf8)
        try brokenBytes.write(to: brokenFile)
        let incomplete = NasihatStore(root: root, catalogRoot: catalog, clock: { later }, fetchBookFiles: { _, _ in })
        await incomplete.waitUntilReady()
        precondition(incomplete.downloaded == [book.id] && incomplete.isAvailable)
        precondition(incomplete.state.saved == [first.advice] && incomplete.unread.count == 2)
        await incomplete.download(newBook)
        let afterBadRepair = try Data(contentsOf: brokenFile)
        precondition(afterBadRepair == brokenBytes && !incomplete.downloaded.contains(newBook.id))
        let repair = NasihatStore(root: root, catalogRoot: catalog, clock: { later }, fetchBookFiles: { _, directory in
            for (source, target) in [(book.pdf, newBook.pdf), (book.corpus, newBook.corpus)] {
                try FileManager.default.copyItem(at: pack.appendingPathComponent(source), to: directory.appendingPathComponent(target))
            }
        })
        await repair.download(newBook)
        precondition(repair.downloaded == [book.id, newBook.id] && repair.state.saved == [first.advice])
        let repaired = NasihatStore(root: root, catalogRoot: catalog, clock: { later })
        await repaired.waitUntilReady()
        precondition(repaired.downloaded == repair.downloaded && repaired.unread.count == 2)

        // Disabling freezes generation across a relaunch and resumes only in the future.
        let suspendedRoot = root.appendingPathComponent("module-suspension")
        var clock = now
        let suspended = NasihatStore(root: suspendedRoot, catalogRoot: catalog, clock: { clock }, fetchBookFiles: fetch)
        await suspended.download(book)
        var modulePreferences = AdvicePreferences()
        modulePreferences.selectedBooks = [book.id]
        modulePreferences.startMinute = 0; modulePreferences.endMinute = 0
        precondition(suspended.savePreferences(modulePreferences))
        suspended.setEnabled(false, disabledAt: now)
        precondition(suspended.state.queue.items.count == 1)
        let frozen = suspended.state.queue
        clock = later
        suspended.refresh()
        precondition(suspended.state.queue == frozen)
        let disabledLaunch = NasihatStore(root: suspendedRoot, catalogRoot: catalog, clock: { later }, enabled: false, disabledAt: now)
        precondition(disabledLaunch.state.queue == frozen && !disabledLaunch.isEnabled)
        precondition(disabledLaunch.downloaded.isEmpty, "Disabled launches must defer loading installed books")
        disabledLaunch.openNotification(id: frozen.items[0].id)
        precondition(disabledLaunch.notificationRoute == nil)
        disabledLaunch.setEnabled(true)
        disabledLaunch.openNotification(id: frozen.items[0].id)
        disabledLaunch.setEnabled(false, disabledAt: now)
        precondition(!disabledLaunch.isReady && disabledLaunch.state.queue == frozen)
        disabledLaunch.setEnabled(true)
        await disabledLaunch.waitUntilReady()
        precondition(disabledLaunch.notificationRoute == nil, "Disabling during load cancels a pending notification tap")
        precondition(disabledLaunch.isReady && disabledLaunch.downloaded == [book.id])
        precondition(disabledLaunch.unread.count == 1 && disabledLaunch.state.queue.items.count == 3)
        precondition(disabledLaunch.state.queue.items.dropFirst().allSatisfy { $0.dueAt > later })
        precondition(disabledLaunch.state.modulePausedAt == nil)
        let nextDelivery = disabledLaunch.state.queue.items.first { !$0.isDue(at: later) }!
        precondition(disabledLaunch.state.queue.nextRefresh(after: later) == nextDelivery.dueAt)
        let beforeDelivery = disabledLaunch.revision
        disabledLaunch.refresh(at: nextDelivery.dueAt)
        precondition(disabledLaunch.unread.count == 2 && disabledLaunch.latestUnread?.id == nextDelivery.id &&
                     disabledLaunch.revision > beforeDelivery,
                     "A scheduled wake must publish the newly delivered advice immediately")
        let afterDelivery = disabledLaunch.revision
        disabledLaunch.refresh(at: nextDelivery.dueAt.addingTimeInterval(15))
        precondition(disabledLaunch.revision == afterDelivery,
                     "Refreshing again between deliveries must not rewrite queue state")

        // Upgrade an existing queue containing the old preface and random reservations.
        let preface = AdvicePassage(id: "preface", text: "Muallif va kitob", pageStart: 1, pageEnd: 3, reference: "")
        var oldState = store.state
        oldState.queue.items.insert(AdviceDelivery(advice: SavedAdvice(book: book, passage: preface), dueAt: now, number: 0), at: 0)
        oldState.queue.usedPassageIDs.insert("\(book.id)/preface")
        var oldObject = try JSONSerialization.jsonObject(with: JSONEncoder().encode(oldState)) as! [String: Any]
        oldObject.removeValue(forKey: "hadithVersion")
        var oldPreferences = oldObject["preferences"] as! [String: Any]
        oldPreferences["order"] = "random"
        oldObject["preferences"] = oldPreferences
        try JSONSerialization.data(withJSONObject: oldObject).write(to: root.appendingPathComponent("state.json"))
        let migrated = NasihatStore(root: root, catalogRoot: catalog, clock: { now })
        await migrated.waitUntilReady()
        precondition(migrated.error == nil && migrated.state.preferences.order == .sequential)
        precondition(migrated.state.queue.items.map(\.advice.passage.reference) == ["1/1", "2/2", "3/3"])
        precondition(migrated.state.queue.items[0].id == first.id, "Already shown valid hadith keeps its identity")
        precondition(migrated.state.saved == [first.advice], "Upgrade must retain bookmarks")
        precondition(migrated.state.queue.items[1].dueAt == now.addingTimeInterval(selected.interval), "Migration preserves the next delivery time")
        let migratedAgain = NasihatStore(root: root, catalogRoot: catalog, clock: { now })
        await migratedAgain.waitUntilReady()
        precondition(migratedAgain.state.queue == migrated.state.queue, "Migration is idempotent")

        // Simulate an old installation: a single current excerpt and bookmarks.
        let full = try JSONDecoder().decode(AdviceCorpus.self, from: Data(contentsOf: pack.appendingPathComponent(book.corpus)))
        let original = full.passages[1]
        let prior = SavedAdvice(book: book, passage: original)
        let oldData = try JSONSerialization.jsonObject(with: JSONEncoder().encode(prior))
        let legacy: [String: Any] = [
            "preferences": ["hours": 4, "startMinute": 0, "endMinute": 0, "selectedBooks": [book.id]],
            "saved": [oldData], "current": oldData, "shownAt": now.timeIntervalSinceReferenceDate
        ]
        try JSONSerialization.data(withJSONObject: legacy).write(to: root.appendingPathComponent("state.json"))
        let longText = String(repeating: "To‘liq asl matn. ", count: 1000) + "OXIRI."
        let expanded = AdvicePassage(id: original.id, text: longText, pageStart: original.pageStart,
                                     pageEnd: original.pageEnd, reference: original.reference)
        let update = AdviceCorpus(title: full.title, author: full.author, translator: full.translator,
                                  passages: full.passages.map { $0.id == expanded.id ? expanded : $0 })
        try JSONEncoder().encode(update).write(to: root.appendingPathComponent(book.id).appendingPathComponent(book.corpus))
        let upgraded = NasihatStore(root: root, catalogRoot: catalog, clock: { later })
        await upgraded.waitUntilReady()
        precondition(upgraded.error == nil)
        precondition(upgraded.unread.count == 1 && upgraded.unread[0].advice.passage.text == longText)
        precondition(upgraded.state.saved.first?.id == prior.id && upgraded.state.saved.first?.passage.text == longText)
        precondition(upgraded.state.preferences.order == .sequential && upgraded.state.current == nil)
        let upgradedAgain = NasihatStore(root: root, catalogRoot: catalog, clock: { later })
        await upgradedAgain.waitUntilReady()
        precondition(upgradedAgain.state.queue == upgraded.state.queue)
        let packagedBooks = try JSONDecoder().decode([AdviceBook].self, from: Data(contentsOf: pack.appendingPathComponent("catalog.json")))
        let bukhari = packagedBooks.first { $0.id == "al-jomi-as-sahih-1" }!
        try await checkBukhari(book: bukhari, pack: pack, catalog: catalog, root: root, now: now)
        if CommandLine.arguments.contains("--live") {
            let liveRoot = root.appendingPathComponent("live-check")
            let live = NasihatStore(root: liveRoot, catalogRoot: catalog)
            await live.refreshCatalog()
            precondition(live.catalogError == nil && live.downloaded.isEmpty)
            let online = live.books.first { $0.id == book.id }!
            await live.download(online)
            precondition(live.error == nil && live.downloaded == [book.id], live.error ?? "Live book missing")
            let offline = NasihatStore(root: liveRoot, catalogRoot: catalog)
            await offline.waitUntilReady()
            precondition(offline.downloaded == [book.id] && offline.error == nil)
            let chapterBook = live.books.first { $0.id == "al-jomi-as-sahih-1" }!
            precondition(!live.downloaded.contains(chapterBook.id))
            await live.download(chapterBook)
            let library = NasihatStore(root: liveRoot, catalogRoot: catalog)
            await library.waitUntilReady()
            var preferences = AdvicePreferences()
            preferences.selectedBooks = [chapterBook.id]
            preferences.startMinute = 0
            preferences.endMinute = 0
            precondition(library.savePreferences(preferences))
            let first = library.latestUnread!.advice
            precondition(first.book.id == chapterBook.id && first.passage.chapter?.hasPrefix("1-bob.") == true)
            precondition(first.passage.pageStart == 1 && first.passage.reference.isEmpty)
            precondition(first.passage.text.hasPrefix("Yahyo") && first.passage.text.contains("niyatga"))
            print("PASS: production HTTPS catalog, selected book download and offline relaunch")
        }
        print("PASS: background library readiness, cancellation, queued notification taps, history protection, repairs and legacy migration")
    }

    @MainActor private static func checkBukhari(book: AdviceBook, pack: URL, catalog: URL, root: URL, now: Date) async throws {
        let library = root.appendingPathComponent("bukhari-migration")
        let installed = library.appendingPathComponent(book.id)
        try FileManager.default.createDirectory(at: installed, withIntermediateDirectories: true)
        let canonicalFile = pack.appendingPathComponent(book.corpus)
        let expected = try JSONDecoder().decode(AdviceCorpus.self, from: Data(contentsOf: canonicalFile))
        let installFile = CommandLine.arguments.drop(while: { $0 != "--legacy-corpus" }).dropFirst().first
            .map(URL.init(fileURLWithPath:)) ?? canonicalFile
        try FileManager.default.copyItem(at: installFile, to: installed.appendingPathComponent(book.corpus))
        try FileManager.default.copyItem(at: pack.appendingPathComponent(book.pdf), to: installed.appendingPathComponent(book.pdf))
        func old(_ id: String) -> SavedAdvice {
            SavedAdvice(book: book, passage: AdvicePassage(id: id, text: "Oldingi nusxa", pageStart: 1,
                        pageEnd: 1, reference: "", chapter: "Bob"))
        }
        let note = old("bux1-6.18"), report = old("bux1-169.10"), continuation = old("bux1-169.10-1")
        var state = AdviceState()
        state.preferences.selectedBooks = [book.id]
        state.preferences.startMinute = 0
        state.preferences.endMinute = 0
        // Force every saved snapshot through the offline loader and compare its full text and pages.
        state.saved = expected.passages.map { old($0.id) } + [continuation, note]
        state.queue.items = [AdviceDelivery(advice: note, dueAt: now, readAt: now, number: 1),
                             AdviceDelivery(advice: note, dueAt: now, number: 2),
                             AdviceDelivery(advice: continuation, dueAt: now, number: 3),
                             AdviceDelivery(advice: report, dueAt: now.addingTimeInterval(3600), number: 4)]
        state.queue.nextNumber = 5
        state.queue.nextDueAt = now.addingTimeInterval(7200)
        state.queue.usedPassageIDs = [note.id, continuation.id, report.id]
        try JSONEncoder().encode(state).write(to: library.appendingPathComponent("state.json"))
        let upgraded = NasihatStore(root: library, catalogRoot: catalog, clock: { now })
        await upgraded.waitUntilReady()
        precondition(upgraded.downloaded.contains(book.id))
        let saved = upgraded.state.saved.map(\.passage)
        precondition(saved.last == note.passage)
        let chapters = saved.dropLast()
        let originalIDs = Set(expected.passages.map(\.id))
        // Every previous narration bookmark resolves to its chapter, in source order.
        precondition(chapters.flatMap { ($0.legacyIDs ?? []).filter(originalIDs.contains) } == expected.passages.map(\.id))
        let first = chapters.first!
        precondition(first.isBookChapter && first.pageStart == 1 && first.pageEnd == 5)
        precondition(first.text == expected.passages.prefix(7).map(\.text).joined(separator: "\n\n"))
        let faith = chapters.dropFirst().first!
        precondition(faith.chapter == "1-bob. Iymon kitobi." && faith.text.contains("Sahoba Maoz"))
        precondition(faith.text.contains("5.Ramazon") && !faith.text.contains("2-bob."))
        precondition(upgraded.state.queue.readHistory.map(\.advice) == [note])
        precondition(upgraded.unread.count == 1)
        let pending = upgraded.unread[0].advice
        precondition(pending.passage.legacyIDs?.contains(report.passage.id) == true)
        precondition(upgraded.state.queue.usedPassageIDs.contains(pending.id))
        precondition(upgraded.unread[0].advice.passage.text.contains("javob berdim"))
        precondition(!upgraded.state.queue.usedPassageIDs.contains(note.id))
        precondition(!upgraded.state.queue.usedPassageIDs.contains(continuation.id))
        precondition(upgraded.state.queue.items.filter { $0.readAt == nil }.allSatisfy { $0.advice.passage.isBookChapter })
        let reopened = NasihatStore(root: library, catalogRoot: catalog, clock: { now })
        await reopened.waitUntilReady()
        precondition(reopened.state == upgraded.state)
        print("PASS: Bukhari chapter notes, complete reports, offline queue and bookmarks")
    }
}
