import AVFoundation
import ActivityKit
import AppIntents
import UIKit
import WidgetKit

@available(iOS 18.0, *)
struct LedgerVoiceShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: ToggleLedgerRecording(), phrases: ["\(.applicationName) hisobiga ovozli yozuv"],
                    shortTitle: "Hisobga ovozli yozuv", systemImageName: "waveform")
    }
}

struct LedgerVoiceIssue: LocalizedError {
    var errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

@available(iOS 18.0, *)
@MainActor final class LedgerVoiceRecorder: NSObject, ObservableObject, AVAudioRecorderDelegate {
    static let shared = LedgerVoiceRecorder()
    @Published private(set) var recordingID: UUID?
    private var recorder: AVAudioRecorder?
    private var activity: Activity<LedgerRecordingAttributes>?
    private var starting = false
    private var startFailed = false
    private var confirmation: (draftID: UUID, until: Date)?
    private var interruption: NSObjectProtocol?

    override init() {
        super.init()
        interruption = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(), queue: .main) { [weak self] notification in
                guard notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue else { return }
                Task { @MainActor in
                    if let id = self?.recordingID { self?.stop(id) }
                }
            }
    }

    func toggle() async throws {
        if let id = recordingID { stop(id); return }
        try await start()
    }

    func start() async throws {
        guard !starting, recordingID == nil else { return }
        starting = true
        defer { starting = false }
        do {
            confirmation = nil
            try await beginRecording()
            startFailed = false
            refreshWidget()
        } catch {
            startFailed = true
            refreshWidget()
            throw error
        }
    }

    private func beginRecording() async throws {
        try requireEnabled()
        let store = LedgerStore.shared
        guard store.isAvailable else { throw LedgerError.unavailable }
        guard AVAudioApplication.shared.recordPermission == .granted else {
            throw LedgerVoiceIssue("Hisob sozlamalaridagi «Ovoz orqali hisob qo‘shish» uchun mikrofonga ruxsat bering.")
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            throw LedgerVoiceIssue("iPhone sozlamalarida Yordamchi uchun Live Activities’ni yoqing.")
        }
        // A terminated process cannot still be recording. Remove only its stale recording indicators.
        for old in Activity<LedgerRecordingAttributes>.activities { await old.end(nil, dismissalPolicy: .immediate) }
        try requireEnabled()
        let id = UUID()
        let url = store.voiceFile(id)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        let session = AVAudioSession.sharedInstance()
        do {
            activity = try Activity.request(attributes: LedgerRecordingAttributes(recordingID: id, started: Date()),
                                            content: .init(state: .init(), staleDate: nil), pushType: nil)
            // A widget or shortcut starts in the background and cannot interrupt other audio.
            try session.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker])
            try session.setActive(true)
            let audio = try AVAudioRecorder(url: url, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 24_000, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 64_000])
            audio.delegate = self
            guard audio.prepareToRecord() else { throw LedgerVoiceIssue("Ovoz yozish faylini yaratib bo‘lmadi.") }
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: url.path)
            guard audio.record(forDuration: LedgerWidgetVoiceState.recordingLimit) else { throw LedgerVoiceIssue("Mikrofon yozishni boshlay olmadi.") }
            recorder = audio
            recordingID = id
            try store.registerRecording(id, mode: LedgerVoicePreference.mode)
        } catch {
            recorder?.stop()
            clearSession()
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }

    private func requireEnabled() throws {
        guard LedgerVoicePreference.isEnabled else {
            throw LedgerVoiceIssue("Hisob sozlamalarida «Ovoz orqali hisob qo‘shish»ni yoqing.")
        }
    }

    func stop(_ id: UUID) {
        guard recordingID == id else { return }
        recorder?.stop()
        clearSession()
        let until = Date().addingTimeInterval(LedgerWidgetVoiceState.confirmationDuration)
        confirmation = (id, until)
        Task {
            try? await Task.sleep(for: .seconds(LedgerWidgetVoiceState.confirmationDuration))
            guard confirmation?.draftID == id else { return }
            confirmation = nil
            refreshWidget()
        }
        LedgerVoiceProcessor.shared.processAutomatically(id)
        refreshWidget()
    }

    func widgetState() -> LedgerWidgetVoiceState? {
        if let id = recordingID, let started = activity?.attributes.started {
            return .recording(id, started: started)
        }
        if startFailed { return .startFailed }
        guard let draft = LedgerStore.shared.voiceDrafts.first else { return nil }
        if draft.analysis != nil { return .ready(draft.id) }
        let processor = LedgerVoiceProcessor.shared
        if processor.busy.contains(draft.id) { return .saved(draft.id, analyzing: true) }
        if processor.issues[draft.id] != nil { return .analysisFailed(draft.id) }
        if draft.effectiveCaptureMode == .recordOnly || LedgerVoicePreference.mode == .recordOnly { return .audioOnly(draft.id) }
        return .saved(draft.id, analyzing: false)
    }

    func updateWidgetSnapshot(_ snapshot: inout DashboardSnapshot, enabled: Bool) {
        snapshot.voiceEnabled = enabled
        snapshot.voiceRecordOnly = enabled && LedgerVoicePreference.mode == .recordOnly
        snapshot.voiceConfirmationUntil = enabled ? confirmation?.until : nil
        snapshot.voiceConfirmationDraftID = enabled ? confirmation?.draftID : nil
        snapshot.voiceState = enabled ? widgetState() : nil
        snapshot.recentVoiceDrafts = enabled ? LedgerStore.shared.voiceDrafts.lazy
            .filter { $0.id != self.recordingID }.prefix(confirmation == nil ? 2 : 3)
            .map { .init(id: $0.id, createdAt: $0.createdAt) } : []
    }

    func refreshWidget() {
        let store = SharedDashboardStore.shared
        let enabled = LedgerVoicePreference.isEnabled && store.preferences().contains(.hisob)
        let changed = try? store.updateSnapshot {
            updateWidgetSnapshot(&$0, enabled: enabled)
        }
        if changed == true { WidgetCenter.shared.reloadTimelines(ofKind: WidgetCatalog.kind(for: .hisob)) }
    }

    private func clearSession() {
        recorder?.delegate = nil
        recorder = nil
        recordingID = nil
        if let activity { Task { await activity.end(nil, dismissalPolicy: .immediate) } }
        activity = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        let url = recorder.url
        Task { @MainActor in
            if self.recorder?.url == url, let id = self.recordingID { self.stop(id) }
        }
    }
    nonisolated func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        audioRecorderDidFinishRecording(recorder, successfully: false)
    }
}
