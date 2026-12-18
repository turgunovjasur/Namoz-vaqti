import ActivityKit
import AppIntents

@available(iOS 18.0, *)
struct LedgerRecordingAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {}
    var recordingID: UUID
    var started: Date
}

@available(iOS 18.0, *)
struct ToggleLedgerRecording: AudioRecordingIntent, LiveActivityIntent {
    static var title: LocalizedStringResource = "Hisobga ovozli yozuv"
    static var description = IntentDescription("Ovoz yozishni boshlaydi. Yana bosilsa, yozuv bitta qoralama bo‘lib saqlanadi.")
    static var openAppWhenRun = false
    static var authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @MainActor func perform() async throws -> some IntentResult {
        #if !HISOB_WIDGET
        try await LedgerVoiceRecorder.shared.toggle()
        #endif
        return .result()
    }
}

/// A tap on an outdated start button must never stop an active recording.
@available(iOS 18.0, *)
struct StartLedgerRecording: AudioRecordingIntent, LiveActivityIntent {
    static var title: LocalizedStringResource = "Ovoz yozishni boshlash"
    static var isDiscoverable: Bool = false
    static var authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @MainActor func perform() async throws -> some IntentResult {
        #if !HISOB_WIDGET
        try await LedgerVoiceRecorder.shared.start()
        #endif
        return .result()
    }
}

/// iOS routes this intent to the app process, including from the widget's stop button.
@available(iOS 18.0, *)
struct StopLedgerRecording: AudioRecordingIntent, LiveActivityIntent {
    static var title: LocalizedStringResource = "Ovozli yozuvni tugatish"
    static var isDiscoverable: Bool = false
    static var authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed
    @Parameter(title: "Yozuv") var recordingID: String
    init() {}
    init(_ id: UUID) { recordingID = id.uuidString }
    @MainActor func perform() async throws -> some IntentResult {
        #if !HISOB_WIDGET
        if let id = UUID(uuidString: recordingID) { LedgerVoiceRecorder.shared.stop(id) }
        #endif
        return .result()
    }
}
