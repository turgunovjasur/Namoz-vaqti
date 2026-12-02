import Foundation
import Darwin
#if os(iOS)
import WidgetKit
#endif

/// Atomic files are immediately visible to both processes; neither keeps an in-memory copy.
struct PrayerScheduleCache {
    static let groupIdentifier = "group.uz.namozvaqti.Qori"
    static let widgetKind = "QoriNextPrayer"
    static let shared: Self = {
        #if os(iOS)
        let root = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupIdentifier)
        return Self(directory: root?.appendingPathComponent("Library/Application Support/PrayerSchedules", isDirectory: true)) {
            // Extensions must not repeatedly request their own timeline reloads.
            if Bundle.main.object(forInfoDictionaryKey: "CFBundlePackageType") as? String == "APPL" {
                WidgetCenter.shared.reloadTimelines(ofKind: widgetKind)
            }
        }
        #else
        return Self(directory: nil)
        #endif
    }()

    let directory: URL?
    private let didChange: () -> Void

    init(directory: URL?, didChange: @escaping () -> Void = {}) {
        self.directory = directory
        self.didChange = didChange
    }

    func fileURL(slug: String, period: String) -> URL? {
        // Encode both components so even unexpected input cannot escape this directory.
        let key = Data((slug + "\n" + period).utf8).map { String(format: "%02x", $0) }.joined()
        return directory?.appendingPathComponent(key + ".json")
    }

    func data(slug: String, period: String) -> Data? {
        guard let file = fileURL(slug: slug, period: period) else { return nil }
        return try? Data(contentsOf: file)
    }

    func needsRefresh(slug: String, period: String, after age: TimeInterval, now: Date = Date()) -> Bool {
        guard let file = fileURL(slug: slug, period: period),
              let attributes = try? FileManager.default.attributesOfItem(atPath: file.path),
              let updated = attributes[.modificationDate] as? Date else { return true }
        return now.timeIntervalSince(updated) >= age
    }

    /// Read, merge and replace under one lock shared by the app and its extensions.
    func update(slug: String, period: String, renew: Bool,
                merging: (Data?) throws -> Data) throws -> Data {
        let result: (Data, Bool) = try withWriteLock {
            guard let file = fileURL(slug: slug, period: period) else { throw CocoaError(.fileNoSuchFile) }
            let current = FileManager.default.fileExists(atPath: file.path) ? try Data(contentsOf: file) : nil
            let merged = try merging(current)
            if current == merged {
                if renew {
                    try FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)
                }
                return (merged, false)
            }
            // Importing legacy rows must not reset the online refresh age of a shared file.
            let previousDate = (!renew && current != nil)
                ? (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date : nil
            #if os(iOS)
            try merged.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            #else
            try merged.write(to: file, options: .atomic)
            #endif
            if let previousDate {
                try? FileManager.default.setAttributes([.modificationDate: previousDate], ofItemAtPath: file.path)
            }
            return (merged, true)
        }
        if result.1 { didChange() }
        return result.0
    }

    private func withWriteLock<T>(_ action: () throws -> T) throws -> T {
        guard let directory else { throw CocoaError(.fileNoSuchFile) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let lockURL = directory.appendingPathComponent(".write-lock")
        let descriptor = open(lockURL.path, O_CREAT | O_RDWR | O_CLOEXEC, S_IRUSR | S_IWUSR)
        guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { close(descriptor) }
        while flock(descriptor, LOCK_EX) != 0 {
            if errno != EINTR { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        }
        defer { flock(descriptor, LOCK_UN) }
        return try action()
    }

}
