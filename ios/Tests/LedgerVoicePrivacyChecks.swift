import Foundation

@main struct LedgerVoicePrivacyChecks {
    @MainActor static func main() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let defaults = UserDefaults.standard
        let previousEnabled = defaults.object(forKey: LedgerVoicePreference.key)
        let previousMode = defaults.object(forKey: LedgerVoicePreference.modeKey)
        defer {
            defaults.set(previousEnabled, forKey: LedgerVoicePreference.key)
            defaults.set(previousMode, forKey: LedgerVoicePreference.modeKey)
            try? FileManager.default.removeItem(at: directory)
        }
        defaults.set(true, forKey: LedgerVoicePreference.key)
        defaults.set(LedgerVoiceMode.recordOnly.rawValue, forKey: LedgerVoicePreference.modeKey)
        let store = LedgerStore(directory: directory)
        var sent: [UUID] = []
        func processor(for ledger: LedgerStore) -> LedgerVoiceProcessor {
            LedgerVoiceProcessor(ledger: ledger) { file in
                let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent)!
                let bytes = try Data(contentsOf: file)
                precondition(bytes == Data(id.uuidString.utf8))
                sent.append(id)
                return .init(transcript: "Sinov", items: [.init(label: "Choy", amount: "20", kind: .expense, categoryID: "expense.food")])
            }
        }
        func record(in ledger: LedgerStore) throws -> UUID {
            let id = UUID()
            let file = ledger.voiceFile(id)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(id.uuidString.utf8).write(to: file)
            try ledger.registerRecording(id, mode: LedgerVoicePreference.mode)
            return id
        }
        func drain(_ processor: LedgerVoiceProcessor) async throws {
            let deadline = ContinuousClock.now.advanced(by: .seconds(5))
            while !processor.busy.isEmpty && ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(5))
            }
            precondition(processor.busy.isEmpty && processor.issues.isEmpty, "Processor failed to finish")
        }

        let first = processor(for: store)
        let retained = try (0..<4).map { _ in try record(in: store) }
        // This is the automatic entry point called after recording stops.
        for id in retained { first.processAutomatically(id) }
        first.resumeAutomaticDrafts()
        try await drain(first)
        precondition(sent.isEmpty, "Stopping or resuming record-only captures must keep all audio local")

        defaults.set(LedgerVoiceMode.automatic.rawValue, forKey: LedgerVoicePreference.modeKey)
        let reopened = LedgerStore(directory: directory)
        let resumed = processor(for: reopened)
        resumed.resumeAutomaticDrafts()
        try await drain(resumed)
        precondition(sent.isEmpty, "Switching modes after relaunch must respect each capture's original mode")

        let automatic = try record(in: reopened)
        resumed.processAutomatically(automatic)
        resumed.resumeAutomaticDrafts()
        try await drain(resumed)
        resumed.resumeAutomaticDrafts()
        try await drain(resumed)
        precondition(sent == [automatic], "A completed automatic recording must be submitted exactly once")

        defaults.set(LedgerVoiceMode.recordOnly.rawValue, forKey: LedgerVoicePreference.modeKey)
        let selected = [retained[1], retained[3]]
        for id in selected { resumed.process(id) }
        resumed.resumeAutomaticDrafts()
        try await drain(resumed)
        precondition(sent == [automatic] + selected, "Manual analysis must send exactly the selected two of four files")
        let analyzed = reopened.voiceDrafts.filter { $0.analysis != nil }.map(\.id)
        precondition(Set(analyzed) == Set(sent) && reopened.state.entries.isEmpty)
        print("PASS: voice privacy after stop, relaunch, mode changes, automatic deduplication and two-of-four selection")
    }
}
