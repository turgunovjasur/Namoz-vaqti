import Combine
import UIKit

enum LedgerVoicePreference {
    static let key = "hisob.voice.enabled"
    static let modeKey = "hisob.voice.mode"
    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: key) }
    static var mode: LedgerVoiceMode {
        guard let value = UserDefaults.standard.string(forKey: modeKey) else { return .automatic }
        // Unknown mode values should keep recordings on the device.
        return LedgerVoiceMode(rawValue: value) ?? .recordOnly
    }
}

@MainActor final class LedgerVoiceProcessor: ObservableObject {
    static let shared = LedgerVoiceProcessor(ledger: .shared)
    @Published private(set) var busy: Set<UUID> = []
    @Published private(set) var issues: [UUID: String] = [:]

    private struct Job {
        let id: UUID
        let automatic: Bool
    }
    private let ledger: LedgerStore
    private let analyze: (URL) async throws -> LedgerVoiceAnalysis
    private var waiting: [Job] = []
    private var current: Job?
    private var task: Task<Void, Never>?

    init(ledger: LedgerStore, analyze: @escaping (URL) async throws -> LedgerVoiceAnalysis = LedgerVoiceProcessor.upload) {
        self.ledger = ledger
        self.analyze = analyze
    }

    /// An explicit request from the draft editor or the selection in the list.
    func process(_ id: UUID) { enqueue(Job(id: id, automatic: false)) }

    func processAutomatically(_ id: UUID) { enqueue(Job(id: id, automatic: true)) }

    func resumeAutomaticDrafts() {
        guard LedgerVoicePreference.isEnabled, LedgerVoicePreference.mode == .automatic else { return }
        for draft in ledger.voiceDrafts.reversed() where issues[draft.id] == nil {
            processAutomatically(draft.id)
        }
    }

    private func eligible(_ job: Job) -> Bool {
        guard LedgerVoicePreference.isEnabled,
              let draft = ledger.voiceDrafts.first(where: { $0.id == job.id }), draft.analysis == nil else { return false }
        if #available(iOS 18, *), LedgerVoiceRecorder.shared.recordingID == job.id { return false }
        return !job.automatic || (LedgerVoicePreference.mode == .automatic && draft.captureMode != .recordOnly)
    }

    private func enqueue(_ job: Job) {
        guard !busy.contains(job.id), eligible(job) else { return }
        busy.insert(job.id)
        issues[job.id] = nil
        waiting.append(job)
        refreshWidget()
        startNext()
    }

    private func startNext() {
        guard task == nil else { return }
        while !waiting.isEmpty {
            let job = waiting.removeFirst()
            guard eligible(job) else { busy.remove(job.id); continue }
            current = job
            task = Task { await run(job) }
            return
        }
        refreshWidget()
    }

    private func run(_ job: Job) async {
        let background = UIApplication.shared.beginBackgroundTask(withName: "Hisob ovoz tahlili") { [weak self] in
            Task { @MainActor in
                guard let self, self.current?.id == job.id else { return }
                self.cancelAll()
            }
        }
        defer {
            if background != .invalid { UIApplication.shared.endBackgroundTask(background) }
            busy.remove(job.id)
            current = nil
            task = nil
            refreshWidget()
            startNext()
        }
        do {
            try Task.checkCancellation()
            guard eligible(job) else { return }
            let analysis = try await analyze(ledger.voiceFile(job.id))
            try Task.checkCancellation()
            guard eligible(job) else { return }
            try ledger.updateVoiceDraft(job.id) { $0.receive(analysis) }
        } catch {
            if !Task.isCancelled, ledger.voiceDrafts.contains(where: { $0.id == job.id }) {
                issues[job.id] = (error as? LedgerVoiceIssue)?.errorDescription ?? "Tahlil tugamadi. Asl audioni tinglang yoki qayta urinib ko‘ring."
            }
        }
    }

    private nonisolated static func upload(_ file: URL) async throws -> LedgerVoiceAnalysis {
        var request = URLRequest(url: URL(string: "https://qa-assistant.uz/yordamchi/voice/draft")!, timeoutInterval: 75)
        request.httpMethod = "POST"
        request.setValue("audio/mp4", forHTTPHeaderField: "Content-Type")
        // A selected batch can span the server's one-minute quota window.
        for attempt in 0...1 {
            try Task.checkCancellation()
            let (data, response) = try await URLSession.shared.upload(for: request, fromFile: file)
            guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
            if http.statusCode == 429 {
                let seconds = max(1, Int(http.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 60)
                if attempt == 0, seconds <= 60 {
                    try await Task.sleep(for: .seconds(seconds))
                    continue
                }
                throw LedgerVoiceIssue("So‘rovlar limiti tugadi. \(seconds) soniyadan keyin qayta urinib ko‘ring.")
            }
            guard http.statusCode == 200 else { throw URLError(.badServerResponse) }
            return try JSONDecoder().decode(LedgerVoiceAnalysis.self, from: data)
        }
        throw URLError(.badServerResponse)
    }

    func cancelAutomatic() {
        for job in waiting where job.automatic { busy.remove(job.id) }
        waiting.removeAll(where: { $0.automatic })
        if current?.automatic == true { task?.cancel() }
        refreshWidget()
    }

    func cancelAll() {
        for job in waiting { busy.remove(job.id) }
        waiting.removeAll()
        task?.cancel()
        issues.removeAll()
        refreshWidget()
    }

    func cancel(_ id: UUID) {
        waiting.removeAll(where: { $0.id == id })
        if current?.id == id { task?.cancel() } else { busy.remove(id) }
        issues[id] = nil
        refreshWidget()
    }

    private func refreshWidget() {
        if #available(iOS 18, *), ledger === LedgerStore.shared { LedgerVoiceRecorder.shared.refreshWidget() }
    }
}
