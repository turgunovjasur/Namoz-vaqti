import Foundation

// Replace only transport; exercise real decoding, cache keys and fallback behavior.
final class PrayerFixtureProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var requests = 0
    nonisolated(unsafe) static var payload: Data?
    nonisolated(unsafe) static var delay: TimeInterval = 0
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.requests += 1
        if Self.delay > 0 { Thread.sleep(forTimeInterval: Self.delay) }
        guard let data = Self.payload else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)); return
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

final class InterleavingPrayerDefaults: UserDefaults {
    var beforeRead: (() -> Void)?
    override func data(forKey key: String) -> Data? {
        let action = beforeRead
        beforeRead = nil
        action?()
        return super.data(forKey: key)
    }
}

@main struct PrayerOfflineChecks {
    static func main() async throws {
        let args = CommandLine.arguments
        if args.count == 4 && args[1] == "--write-day" {
            let number = Int(args[3])!
            let date = PrayerClock.calendar.date(from: DateComponents(year: 2026, month: 12, day: number))!
            let config = URLSessionConfiguration.ephemeral
            config.protocolClasses = [PrayerFixtureProtocol.self]
            let session = URLSession(configuration: config)
            defer { session.invalidateAndCancel() }
            PrayerFixtureProtocol.payload = try JSONSerialization.data(withJSONObject: [
                "meta": ["region": ["slug": "parallel"], "ym": "2026-12"],
                "period_table": [["date": PrayerClock.day(date), "times": [
                    "bomdod": "05:00", "quyosh": "07:00", "peshin": "12:00",
                    "asr": "15:00", "shom": "17:00", "xufton": "19:00"]]]
            ])
            let cache = PrayerScheduleCache(directory: URL(fileURLWithPath: args[2], isDirectory: true))
            _ = try await PrayerMonth.load(slug: "parallel", date: date, refresh: true, session: session, cache: cache)
            return
        }
        let suite = "prayer-offline-tests-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer { try? FileManager.default.removeItem(at: root) }
        var changes = 0
        let cache = PrayerScheduleCache(directory: root) { changes += 1 }
        let widgetCache = PrayerScheduleCache(directory: root)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [PrayerFixtureProtocol.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let date = PrayerClock.calendar.date(from: DateComponents(year: 2026, month: 12, day: 31))!
        let next = PrayerClock.tomorrow(date)
        func fixture(_ date: Date, slug: String = "toshkent", bomdod: String = "05:45") throws -> Data {
            try JSONSerialization.data(withJSONObject: [
                "meta": ["region": ["slug": slug], "ym": PrayerClock.month(date)],
                "period_table": [["date": PrayerClock.day(date), "times": [
                    "bomdod": bomdod, "quyosh": "07:06", "peshin": "12:07",
                    "asr": "15:26", "shom": "17:12", "xufton": "18:29"]]]
            ])
        }
        func load(_ day: Date = date, refresh: Bool = false, slug: String = "toshkent") async throws -> PrayerMonth {
            try await PrayerMonth.load(slug: slug, date: day, refresh: refresh, defaults: defaults, session: session, cache: cache)
        }
        func checkTime(_ month: PrayerMonth, date: Date, expected: String) throws {
            let day = try month.day(date)
            precondition(day.times[.bomdod] == expected, "Expected Bomdod \(expected), got \(day.times[.bomdod] ?? "nil")")
        }
        // Existing installs: legacy cache is accepted immediately without network.
        defaults.set(try fixture(date), forKey: "namoz.month.toshkent.12")
        try checkTime(try await load(), date: date, expected: "05:45")
        precondition(PrayerFixtureProtocol.requests == 0, "Cache hit must not wait for network")
        // Explicit refresh writes the full year-month key and supersedes legacy cache.
        PrayerFixtureProtocol.payload = try fixture(date, bomdod: "05:46")
        try checkTime(try await load(refresh: true), date: date, expected: "05:46")
        precondition(cache.data(slug: "toshkent", period: "2026-12") != nil)
        precondition(changes == 2, "Migration and changed online data notify readers")
        PrayerFixtureProtocol.payload = nil
        try checkTime(try await load(refresh: true), date: date, expected: "05:46")
        // A widget has separate preferences but must see the app's downloaded schedule.
        let widgetSuite = suite + ".widget"
        let widgetDefaults = UserDefaults(suiteName: widgetSuite)!
        defer { widgetDefaults.removePersistentDomain(forName: widgetSuite) }
        widgetDefaults.set(try fixture(date, bomdod: "05:40"), forKey: "namoz.month.toshkent.2026-12")
        let beforeWidgetRead = PrayerFixtureProtocol.requests
        do {
            let widgetMonth = try await PrayerMonth.load(slug: "toshkent", date: date,
                                                        defaults: widgetDefaults, session: session, cache: widgetCache, refreshAfter: 6 * 3600)
            try checkTime(widgetMonth, date: date, expected: "05:46")
        } catch { preconditionFailure("Widget cannot read the app schedule offline: \(error)") }
        precondition(PrayerFixtureProtocol.requests == beforeWidgetRead, "Fresh shared cache avoids network in widget")
        precondition(changes == 2, "A stale private cache must not overwrite shared data or trigger reload")
        // Malformed online data cannot destroy the known-good saved timetable.
        PrayerFixtureProtocol.payload = Data("broken".utf8)
        try checkTime(try await load(refresh: true), date: date, expected: "05:46")
        PrayerFixtureProtocol.payload = try fixture(date, slug: "wrong-region")
        try checkTime(try await load(refresh: true), date: date, expected: "05:46")
        PrayerFixtureProtocol.payload = nil
        // A new year/month has no implied coverage until downloaded.
        do { _ = try await load(next); preconditionFailure("Uncached next month must fail offline") } catch {}
        PrayerFixtureProtocol.payload = try fixture(next, bomdod: "05:47")
        try checkTime(try await load(next), date: next, expected: "05:47")
        PrayerFixtureProtocol.payload = nil
        let beforeOffline = PrayerFixtureProtocol.requests
        try checkTime(try await load(next), date: next, expected: "05:47")
        precondition(PrayerFixtureProtocol.requests == beforeOffline, "Prefetched next month works without network")
        precondition(widgetCache.data(slug: "toshkent", period: "2027-01") != nil)
        // Neither a different city nor an absent day may borrow today's times.
        do { _ = try await load(slug: "samarqand"); preconditionFailure("Wrong city") } catch {}
        do { _ = try await load(PrayerClock.tomorrow(next)); preconditionFailure("Missing date") } catch {}
        let nextYear = PrayerClock.calendar.date(from: DateComponents(year: 2027, month: 12, day: 31))!
        do { _ = try await load(nextYear); preconditionFailure("Legacy cache from previous year") } catch {}
        // Periodic widget refresh can get corrections, and offline refresh retains saved data.
        let currentFile = cache.fileURL(slug: "toshkent", period: "2026-12")!
        let oldDate = Date().addingTimeInterval(-7 * 3600)
        try FileManager.default.setAttributes([.modificationDate: oldDate], ofItemAtPath: currentFile.path)
        PrayerFixtureProtocol.payload = try fixture(date, bomdod: "05:48")
        let corrected = try await PrayerMonth.load(slug: "toshkent", date: date, defaults: widgetDefaults,
                                                   session: session, cache: cache, refreshAfter: 6 * 3600)
        try checkTime(corrected, date: date, expected: "05:48")
        let afterCorrection = changes
        try FileManager.default.setAttributes([.modificationDate: oldDate], ofItemAtPath: currentFile.path)
        _ = try await PrayerMonth.load(slug: "toshkent", date: date, defaults: widgetDefaults,
                                       session: session, cache: cache, refreshAfter: 6 * 3600)
        precondition(changes == afterCorrection, "Unchanged successful responses do not loop widget reloads")
        precondition(!cache.needsRefresh(slug: "toshkent", period: "2026-12", after: 6 * 3600))
        try FileManager.default.setAttributes([.modificationDate: oldDate], ofItemAtPath: currentFile.path)
        PrayerFixtureProtocol.payload = nil
        let offlineStale = try await PrayerMonth.load(slug: "toshkent", date: date, defaults: widgetDefaults,
                                                      session: session, cache: widgetCache, refreshAfter: 6 * 3600)
        try checkTime(offlineStale, date: date, expected: "05:48")
        // A corrupt shared file can be repaired from a validated private cache.
        try Data("broken".utf8).write(to: currentFile)
        try checkTime(try await load(), date: date, expected: "05:45")
        // A failed write cannot claim a changed cache or notify the widget.
        let blockedPath = root.appendingPathComponent("blocked")
        try Data("not a directory".utf8).write(to: blockedPath)
        let blocked = PrayerScheduleCache(directory: blockedPath) { preconditionFailure("Failed write notified") }
        do { _ = try blocked.update(slug: "toshkent", period: "2026-12", renew: true) { _ in try fixture(date) }; preconditionFailure("Expected write failure") } catch {}
        try checkTime(try await load(), date: date, expected: "05:45")
        precondition(cache.fileURL(slug: "../../escape", period: "../2026-12")!.deletingLastPathComponent().standardizedFileURL.path == root.standardizedFileURL.path,
                     "File keys cannot escape the shared schedule directory")
        try Data("broken".utf8).write(to: cache.fileURL(slug: "toshkent", period: "2027-01")!)
        do { _ = try await load(next); preconditionFailure("Corrupt cache") } catch {}
        let cancellation = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await load()
        }
        do { _ = try await cancellation.value; preconditionFailure("Cancelled load") } catch is CancellationError {}
        // Interleave a corrected shared write between the initial cache check and migration.
        let raceSuite = suite + ".race"
        let raceDefaults = InterleavingPrayerDefaults(suiteName: raceSuite)!
        defer { raceDefaults.removePersistentDomain(forName: raceSuite) }
        let raceSlug = "race-town"
        raceDefaults.set(try fixture(date, slug: raceSlug, bomdod: "05:40"), forKey: "namoz.month." + raceSlug + ".2026-12")
        let newerData = try fixture(date, slug: raceSlug, bomdod: "05:49")
        raceDefaults.beforeRead = { _ = try! widgetCache.update(slug: raceSlug, period: "2026-12", renew: true) { _ in newerData } }
        let migrated = PrayerMonth.cached(slug: raceSlug, date: date, defaults: raceDefaults, cache: cache)!
        try checkTime(migrated, date: date, expected: "05:49")
        precondition(cache.data(slug: raceSlug, period: "2026-12") == newerData,
                     "Migration must not overwrite a corrected schedule written by the other process")
        // Online reading remains possible if persisting the response fails.
        PrayerFixtureProtocol.payload = try fixture(date, bomdod: "06:00")
        let unsaved = try await PrayerMonth.load(slug: "toshkent", date: date, refresh: true, defaults: widgetDefaults,
                                                 session: session, cache: blocked)
        try checkTime(unsaved, date: date, expected: "06:00")
        let partialSlug = "partial"
        let previousDay = PrayerClock.calendar.date(byAdding: .day, value: -1, to: date)!
        func rows(_ entries: [(String, String)]) throws -> Data {
            try JSONSerialization.data(withJSONObject: [
                "meta": ["region": ["slug": partialSlug], "ym": "2026-12"],
                "period_table": entries.map { ["date": $0.0, "times": [
                    "bomdod": $0.1, "quyosh": "07:06", "peshin": "12:07",
                    "asr": "15:26", "shom": "17:12", "xufton": "18:29"]] }
            ])
        }
        PrayerFixtureProtocol.payload = try rows([("30.12.2026", "05:42"), ("31.12.2026", "05:43")])
        _ = try await load(refresh: true, slug: partialSlug)
        PrayerFixtureProtocol.payload = try rows([("31.12.2026", "05:44")])
        let partial = try await load(refresh: true, slug: partialSlug)
        precondition((try? partial.day(previousDay))?.times[.bomdod] == "05:42",
                     "A short online response erased an already downloaded day")
        for badRow in [("30.12.2026", "99:00"), ("31.12.2026", "05:59"), ("01.01.2027", "05:00"),
                       ("32.12.2026", "05:00"), ("1.12.2026", "05:00")] {
            let before = cache.data(slug: partialSlug, period: "2026-12")
            PrayerFixtureProtocol.payload = try rows([("31.12.2026", "05:50"), badRow])
            _ = try await load(refresh: true, slug: partialSlug)
            precondition(cache.data(slug: partialSlug, period: "2026-12") == before,
                         "An invalid monthly response changed the offline copy")
        }
        defaults.set(try rows([("29.12.2026", "05:41"), ("30.12.2026", "05:00")]),
                     forKey: "namoz.month.partial.2026-12")
        let legacyDay = PrayerClock.calendar.date(byAdding: .day, value: -2, to: date)!
        let mergedLegacy = try await load(legacyDay, slug: partialSlug)
        try checkTime(mergedLegacy, date: previousDay, expected: "05:42")
        try checkTime(mergedLegacy, date: date, expected: "05:44")
        try checkTime(mergedLegacy, date: legacyDay, expected: "05:41")
        PrayerFixtureProtocol.payload = try rows([("30.12.2026", "05:41"), ("31.12.2026", "05:45")])
        PrayerFixtureProtocol.delay = 0.25
        let total = PrayerFixtureProtocol.requests
        let canceled = Task { try await load(refresh: true, slug: partialSlug) }
        let waiting = Task { try await load(previousDay, refresh: true, slug: partialSlug) }
        try await Task.sleep(nanoseconds: 60_000_000)
        canceled.cancel()
        do { _ = try await canceled.value; preconditionFailure("Cancelled subscriber returned a timetable") }
        catch is CancellationError {}
        try checkTime(try await waiting.value, date: previousDay, expected: "05:41")
        precondition(PrayerFixtureProtocol.requests == total + 1,
                     "Two consumers of one monthly endpoint downloaded it twice")
        PrayerFixtureProtocol.delay = 0
        let stale = cache.fileURL(slug: partialSlug, period: "2026-12")!
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-86400)], ofItemAtPath: stale.path)
        PrayerFixtureProtocol.payload = try rows([("31.12.2026", "05:46")])
        try checkTime(try await load(slug: partialSlug), date: date, expected: "05:46")
        let fresh = PrayerFixtureProtocol.requests
        _ = try await load(slug: partialSlug)
        precondition(PrayerFixtureProtocol.requests == fresh, "A recently refreshed month should be reused")
        let firstOfMonth = PrayerClock.calendar.date(from: DateComponents(year: 2026, month: 12, day: 1))!
        let available = try await PrayerMonth.load(slug: partialSlug, date: firstOfMonth, defaults: defaults,
                                                   session: session, cache: cache, requiringDay: false)
        try checkTime(available, date: date, expected: "05:46")
        precondition((try? available.day(firstOfMonth)) == nil, "The alert planner must see the true gap")
        defaults.set(try rows([("20.12.2026", "05:38"), ("31.12.2026", "05:30")]),
                     forKey: "namoz.month.partial.12")
        let supplemented = PrayerMonth.cached(slug: partialSlug, date: firstOfMonth, defaults: defaults,
                                              cache: cache, requiringDay: false)!
        let legacyOnly = PrayerClock.calendar.date(from: DateComponents(year: 2026, month: 12, day: 20))!
        precondition((try? supplemented.day(legacyOnly))?.times[.bomdod] == "05:38",
                     "A month-level reader lost complementary legacy dates")
        try checkTime(supplemented, date: date, expected: "05:46")
        PrayerFixtureProtocol.payload = try rows([("30.12.2026", "05:53")])
        let kept = try await load(date, refresh: true, slug: partialSlug)
        try checkTime(kept, date: date, expected: "05:46")
        precondition((try? kept.day(previousDay))?.times[.bomdod] == "05:53",
                     "A cached requested day must be returned with new rows from a partial response")
        PrayerFixtureProtocol.payload = try rows([("30.12.2026", "05:54")])
        do {
            _ = try await load(firstOfMonth, refresh: true, slug: partialSlug)
            preconditionFailure("The missing requested day must still fail")
        } catch {}
        let persisted = PrayerMonth.cached(slug: partialSlug, date: previousDay, defaults: defaults, cache: cache)!
        try checkTime(persisted, date: previousDay, expected: "05:54")
        let children = try (1...8).map { number in
            let child = Process()
            child.executableURL = URL(fileURLWithPath: args[0])
            child.arguments = ["--write-day", root.path, String(number)]
            try child.run()
            return child
        }
        for child in children { child.waitUntilExit(); precondition(child.terminationStatus == 0) }
        let parallel = PrayerMonth.cached(slug: "parallel", date: firstOfMonth, defaults: defaults, cache: cache)!
        precondition(parallel.period_table.count == 8, "Concurrent processes lost a downloaded day")
        print("PASS: shared app/widget cache, legacy migration priority, online persistence, partial month merging, invalid and duplicate row rejection, cross-process writers, offline fallback, freshness, shared in-flight cancellation, failed writes")
    }
}
