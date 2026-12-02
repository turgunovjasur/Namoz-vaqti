import Foundation

struct PrayerRegion: Decodable, Identifiable {
    let id, name, slug: String
}

struct PrayerGroup: Decodable {
    let name: String
    let regions: [PrayerRegion]

    static let catalog: [Self] = {
        guard let url = Bundle.main.url(forResource: "prayer-regions", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([Self].self, from: data)) ?? []
    }()
}

enum Prayer: String, CaseIterable, Identifiable {
    case bomdod = "Bomdod", quyosh = "Quyosh", peshin = "Peshin", asr = "Asr", shom = "Shom", xufton = "Xufton"
    var id: Self { self }
    var icon: String {
        switch self {
        case .bomdod: return "sun.haze"
        case .quyosh: return "sunrise"
        case .peshin: return "sun.max"
        case .asr: return "sun.min"
        case .shom: return "sunset"
        case .xufton: return "moon.stars"
        }
    }
}

enum PrayerClock {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tashkent")!
        return calendar
    }()
    static func month(_ date: Date) -> String {
        String(format: "%04d-%02d", calendar.component(.year, from: date), calendar.component(.month, from: date))
    }
    static func day(_ date: Date) -> String {
        String(format: "%02d.%02d.%04d", calendar.component(.day, from: date),
               calendar.component(.month, from: date), calendar.component(.year, from: date))
    }
    static func tomorrow(_ date: Date) -> Date { calendar.date(byAdding: .day, value: 1, to: date)! }
}

struct PrayerDay {
    let times: [Prayer: String]
    init(_ data: [String: String]) throws {
        var result: [Prayer: String] = [:]
        var previous = -1
        for prayer in Prayer.allCases {
            guard let text = data[prayer.rawValue.lowercased()],
                  text.range(of: #"^([01][0-9]|2[0-3]):[0-5][0-9]$"#, options: .regularExpression) != nil,
                  let hour = Int(text.prefix(2)), let minute = Int(text.suffix(2)), hour * 60 + minute > previous
            else { throw URLError(.cannotParseResponse) }
            previous = hour * 60 + minute
            result[prayer] = text
        }
        times = result
    }

    func next(at date: Date) -> Prayer? {
        let now = String(format: "%02d:%02d", PrayerClock.calendar.component(.hour, from: date),
                         PrayerClock.calendar.component(.minute, from: date))
        return Prayer.allCases.first { $0 != .quyosh && (times[$0] ?? "") > now }
    }
}

struct PrayerMonth: Codable, Equatable {
    struct Meta: Codable, Equatable {
        struct Region: Codable, Equatable { let slug: String }
        let region: Region
        let ym: String
    }
    struct Row: Codable, Equatable { let date: String; let times: [String: String] }
    let meta: Meta
    let period_table: [Row]

    func day(_ date: Date) throws -> PrayerDay {
        let key = PrayerClock.day(date)
        guard let row = period_table.first(where: { $0.date == key })
        else { throw URLError(.cannotParseResponse) }
        return try PrayerDay(row.times)
    }

    /// Old caches may contain good dates alongside invalid or ambiguous rows.
    /// An online response must validate in full before it can correct any saved date.
    private static func decode(_ data: Data, slug: String, date: Date, online: Bool = false) throws -> Self {
        let value = try JSONDecoder().decode(Self.self, from: data)
        let period = PrayerClock.month(date)
        guard value.meta.region.slug == slug, value.meta.ym == period else { throw URLError(.badServerResponse) }
        let days = PrayerClock.calendar.range(of: .day, in: .month, for: date)!
        let suffix = "." + period.suffix(2) + "." + period.prefix(4)
        let allowed = Set(days.map { String(format: "%02d", $0) + suffix })
        let grouped = Dictionary(grouping: value.period_table, by: \.date)
        var valid: [Row] = []
        for (key, rows) in grouped {
            guard allowed.contains(key), rows.count == 1, (try? PrayerDay(rows[0].times)) != nil else {
                if online { throw URLError(.cannotParseResponse) }
                continue
            }
            valid.append(rows[0])
        }
        guard !valid.isEmpty else { throw URLError(.cannotParseResponse) }
        return Self(meta: value.meta, period_table: valid.sorted { $0.date < $1.date })
    }

    private func merged(with existing: Self?, online: Bool) -> Self {
        guard let existing else { return self }
        var rows = Dictionary(uniqueKeysWithValues: existing.period_table.map { ($0.date, $0) })
        for row in period_table where online || rows[row.date] == nil { rows[row.date] = row }
        return Self(meta: meta, period_table: rows.values.sorted { $0.date < $1.date })
    }

    private func save(slug: String, date: Date, cache: PrayerScheduleCache, online: Bool) -> Self {
        let period = meta.ym
        do {
            let result = try cache.update(slug: slug, period: period, renew: online) { current in
                let existing = current.flatMap { try? Self.decode($0, slug: slug, date: date) }
                let combined = merged(with: existing, online: online)
                if let current, combined == existing { return current }
                let encoder = JSONEncoder()
                encoder.outputFormatting = .sortedKeys
                return try encoder.encode(combined)
            }
            return try Self.decode(result, slug: slug, date: date)
        } catch {
            // A valid response remains usable if the shared container is read-only or unavailable.
            let current = cache.data(slug: slug, period: period).flatMap { try? Self.decode($0, slug: slug, date: date) }
            return merged(with: current, online: online)
        }
    }

    static func cached(slug: String, date: Date, defaults: UserDefaults = .standard,
                       cache: PrayerScheduleCache = .shared, requiringDay: Bool = true) -> Self? {
        let period = PrayerClock.month(date)
        var current = cache.data(slug: slug, period: period).flatMap { try? decode($0, slug: slug, date: date) }
        let totalDays = PrayerClock.calendar.range(of: .day, in: .month, for: date)!.count
        for suffix in [period, String(period.suffix(2))] {
            if let current, current.period_table.count == totalDays || (requiringDay && (try? current.day(date)) != nil) {
                return current
            }
            guard let data = defaults.data(forKey: "namoz.month." + slug + "." + suffix),
                  let legacy = try? decode(data, slug: slug, date: date) else { continue }
            let combined = legacy.merged(with: current, online: false)
            if combined != current { current = combined.save(slug: slug, date: date, cache: cache, online: false) }
        }
        guard let current, !requiringDay || (try? current.day(date)) != nil else { return nil }
        return current
    }

    static let refreshInterval: TimeInterval = 3600

    static func load(slug: String, date: Date, refresh: Bool = false,
                     defaults: UserDefaults = .standard, session: URLSession = .shared,
                     cache: PrayerScheduleCache = .shared, refreshAfter: TimeInterval = refreshInterval,
                     requiringDay: Bool = true) async throws -> Self {
        try Task.checkCancellation()
        let period = PrayerClock.month(date)
        if !refresh, let value = cached(slug: slug, date: date, defaults: defaults, cache: cache, requiringDay: requiringDay),
           !cache.needsRefresh(slug: slug, period: period, after: refreshAfter) { return value }
        var url = URLComponents(string: "https://namoz-vaqti.uz/")!
        url.queryItems = [URLQueryItem(name: "region", value: slug), URLQueryItem(name: "lang", value: "lotin"),
                          URLQueryItem(name: "period", value: period), URLQueryItem(name: "format", value: "json")]
        do {
            let data = try await PrayerMonthDownloads.shared.data(url: url.url!, session: session)
            let value = try decode(data, slug: slug, date: date, online: true)
            try Task.checkCancellation()
            let merged = value.save(slug: slug, date: date, cache: cache, online: true)
            if requiringDay { _ = try merged.day(date) }
            return merged
        } catch {
            try Task.checkCancellation()
            if let value = cached(slug: slug, date: date, defaults: defaults, cache: cache, requiringDay: requiringDay) { return value }
            throw error
        }
    }
}

/// Multiple screens and schedulers use the same monthly endpoint. Each subscriber
/// can leave independently, and the last one cancels the underlying URLSession task.
private actor PrayerMonthDownloads {
    static let shared = PrayerMonthDownloads()
    private struct Key: Hashable { let url: URL; let session: ObjectIdentifier }
    private struct Download {
        let id: UUID
        let worker: Task<Void, Never>
        var subscribers: [UUID: CheckedContinuation<Data, Error>]
    }
    private var active: [Key: Download] = [:]

    func data(url: URL, session: URLSession) async throws -> Data {
        let key = Key(url: url, session: ObjectIdentifier(session))
        let subscriber = UUID()
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                if active[key] != nil {
                    active[key]?.subscribers[subscriber] = continuation
                    return
                }
                let id = UUID()
                let worker = Task {
                    let result: Result<Data, Error>
                    do {
                        let (data, response) = try await session.data(for: URLRequest(url: url, timeoutInterval: 12))
                        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
                        result = .success(data)
                    } catch { result = .failure(error) }
                    guard active[key]?.id == id, let download = active.removeValue(forKey: key) else { return }
                    for waiter in download.subscribers.values { waiter.resume(with: result) }
                }
                active[key] = Download(id: id, worker: worker, subscribers: [subscriber: continuation])
            }
        } onCancel: {
            Task { await self.cancel(subscriber, key: key) }
        }
    }

    private func cancel(_ subscriber: UUID, key: Key) {
        guard let waiter = active[key]?.subscribers.removeValue(forKey: subscriber) else { return }
        waiter.resume(throwing: CancellationError())
        if active[key]?.subscribers.isEmpty == true {
            active.removeValue(forKey: key)?.worker.cancel()
        }
    }
}
