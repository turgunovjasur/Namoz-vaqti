import Foundation

// Run as two separately signed simulator processes using the app and extension entitlements.
private final class Transport: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var responseData: Data?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let data = Self.responseData else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)); return
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@main struct SharedPrayerCacheChecks {
    static func main() async throws {
        let args = CommandLine.arguments
        guard args.count == 3 else { fatalError("Usage: check write|read UNIQUE_SLUG") }
        let mode = args[1], slug = args[2]
        let date = PrayerClock.calendar.date(from: DateComponents(year: 2026, month: 11, day: 13))!
        let sharedDirectory = SharedDashboardStore.shared.directory!.appendingPathComponent(slug)
        let dashboard = SharedDashboardStore(directory: sharedDirectory)
        if mode == "write" {
            var preferences = MenuPreferences()
            preferences.setPrimary(.hisob)
            preferences.setEnabled(.namoz, false)
            try dashboard.savePreferences(preferences)
            try dashboard.select(.hisob)
            var snapshot = DashboardSnapshot()
            snapshot.reminders = [.init(id: "shared-reminder", title: "Kitob", note: "10 sahifa", due: date)]
            try dashboard.saveSnapshot(snapshot)
        } else {
            precondition(!dashboard.preferences().contains(.namoz))
            precondition(dashboard.selection() == .hisob)
            precondition(dashboard.snapshot().reminders.first?.note == "10 sahifa")
            try FileManager.default.removeItem(at: sharedDirectory)
            print("PASS: separate app/widget processes share menu policy and display-only reminder snapshot")
        }
        let cache = PrayerScheduleCache.shared
        guard let file = cache.fileURL(slug: slug, period: "2026-11") else {
            fatalError("Signed process could not resolve the shared App Group")
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [Transport.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let suite = "shared-prayer-probe." + mode + "." + slug
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        if mode == "write" {
            Transport.responseData = try JSONSerialization.data(withJSONObject: [
                "meta": ["region": ["slug": slug], "ym": "2026-11"],
                "period_table": [["date": "13.11.2026", "times": [
                    "bomdod": "05:47", "quyosh": "07:09", "peshin": "12:07",
                    "asr": "15:24", "shom": "17:10", "xufton": "18:27"]]]
            ])
        } else {
            precondition(mode == "read")
            precondition(defaults.dictionaryRepresentation().keys.filter { $0.hasPrefix("namoz.month.") }.isEmpty,
                         "Widget probe must have no private timetable cache")
        }
        let month = try await PrayerMonth.load(slug: slug, date: date, defaults: defaults,
                                               session: session, cache: cache, refreshAfter: 6 * 3600)
        let day = try month.day(date)
        precondition(day.times[.bomdod] == "05:47")
        print("PASS: \(mode) \(file.path)")
        if mode == "read" { try FileManager.default.removeItem(at: file) }
    }
}
