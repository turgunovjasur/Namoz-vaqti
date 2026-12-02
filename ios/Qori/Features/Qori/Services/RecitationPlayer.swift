import AVFoundation
import Combine

/// The CAF exists while a player or its one-verse replay cache is using it.
final class RecitationAudioFile: Sendable {
    let url: URL
    let byteCount: Int?
    init(_ url: URL) {
        self.url = url
        byteCount = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize
    }
    deinit { try? FileManager.default.removeItem(at: url) }
}

struct RecitationReplay {
    static let sourceLimit = 2 * 1024 * 1024
    static let headphoneLimit = 16 * 1024 * 1024
    let url: URL
    let source: Data
    let headphones: RecitationAudioFile?

    func matching(_ requestedURL: URL) -> Self? { requestedURL == url ? self : nil }

    init?(url: URL, source: Data, headphones: RecitationAudioFile?) {
        guard source.count <= Self.sourceLimit else { return nil }
        self.url = url
        self.source = source
        if let size = headphones?.byteCount, size <= Self.headphoneLimit {
            self.headphones = headphones
        } else {
            self.headphones = nil
        }
    }
}

@MainActor
final class RecitationPlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private var activeVerse: Int?
    private var activeSurah: Int?
    @Published private(set) var isLoading = false
    @Published var failed = false
    private var player: AVAudioPlayer?
    private var loading: Task<Void, Never>?
    private var sessionActive = false
    private var playbackFile: RecitationAudioFile?
    private var replay: RecitationReplay?

    func isActive(surah: Int, verse: Int) -> Bool {
        activeSurah == surah && activeVerse == verse
    }

    func toggle(surah: Int, verse: Int, reciter: Reciter) {
        let cancel = isActive(surah: surah, verse: verse)
        stop()
        guard !cancel else { return }
        failed = false
        activeSurah = surah
        activeVerse = verse
        isLoading = true
        let url = reciter.audioURL(surah: surah, verse: verse)
        loading = Task {
            do {
                let cached = replay?.matching(url)
                let data: Data
                if let cached {
                    data = cached.source
                } else {
                    let (download, response) = try await URLSession.shared.data(from: url)
                    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode)
                    else { throw URLError(.badServerResponse) }
                    data = download
                }
                try Task.checkCancellation()
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.playback, mode: .spokenAudio)
                try session.setActive(true)
                sessionActive = true
                let audio: AVAudioPlayer
                if Self.needsLeadIn(session.currentRoute.outputs.map(\.portType)) {
                    let file: RecitationAudioFile
                    if let prepared = cached?.headphones {
                        file = prepared
                    } else {
                        file = try await Self.makeHeadphoneAudio(data)
                    }
                    try Task.checkCancellation()
                    playbackFile = file
                    audio = try AVAudioPlayer(contentsOf: file.url)
                } else {
                    audio = try AVAudioPlayer(data: data)
                }
                player = audio
                audio.delegate = self
                audio.currentTime = 0
                guard audio.prepareToPlay(), audio.play() else { throw URLError(.cannotDecodeContentData) }
                replay = RecitationReplay(url: url, source: data, headphones: playbackFile ?? cached?.headphones)
                isLoading = false
            } catch {
                guard !Task.isCancelled else { return }
                if replay?.url == url { replay = nil }
                stop()
                failed = true
            }
        }
    }

    static func needsLeadIn(_ ports: [AVAudioSession.Port]) -> Bool {
        ports.contains { [.headphones, .bluetoothA2DP, .bluetoothHFP, .bluetoothLE, .usbAudio].contains($0) }
    }

    // Silence must reach the headphones through the same stream as the verse:
    // waiting before play() would leave a sleeping audio output idle.
    nonisolated static func makeHeadphoneAudio(_ data: Data) async throws -> RecitationAudioFile {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let source = base.appendingPathExtension("mp3")
        let output = base.appendingPathExtension("caf")
        defer { try? FileManager.default.removeItem(at: source) }
        do {
            try Task.checkCancellation()
            try data.write(to: source)
            try writeHeadphoneAudio(source: source, output: output)
            return RecitationAudioFile(output)
        } catch {
            try? FileManager.default.removeItem(at: output)
            throw error
        }
    }

    nonisolated private static func writeHeadphoneAudio(source: URL, output: URL) throws {
        let input = try AVAudioFile(forReading: source, commonFormat: .pcmFormatFloat32, interleaved: false)
        let format = input.processingFormat
        var diskFormat = format.settings
        diskFormat[AVLinearPCMIsNonInterleaved] = false
        let result = try AVAudioFile(forWriting: output, settings: diskFormat,
                                     commonFormat: .pcmFormatFloat32, interleaved: false)
        let frames = AVAudioFrameCount((format.sampleRate * 1.2).rounded())
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: max(frames, 8192)),
              let channels = buffer.floatChannelData else { throw URLError(.cannotDecodeContentData) }
        buffer.frameLength = frames
        for channel in 0..<Int(format.channelCount) {
            memset(channels[channel], 0, Int(frames) * MemoryLayout<Float>.size)
        }
        try result.write(from: buffer)
        while input.framePosition < input.length {
            try Task.checkCancellation()
            let count = AVAudioFrameCount(min(8192, input.length - input.framePosition))
            try input.read(into: buffer, frameCount: count)
            if buffer.frameLength == 0 { break }
            try result.write(from: buffer)
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ audio: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            guard self.player === audio else { return }
            if !flag { self.replay = nil }
            self.stop()
            self.failed = !flag
        }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ audio: AVAudioPlayer, error: Error?) {
        audioPlayerDidFinishPlaying(audio, successfully: false)
    }

    nonisolated func audioPlayerBeginInterruption(_ audio: AVAudioPlayer) {
        audioPlayerDidFinishPlaying(audio, successfully: true)
    }

    func stop() {
        loading?.cancel()
        loading = nil
        player?.stop()
        player = nil
        playbackFile = nil
        if sessionActive {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            sessionActive = false
        }
        activeVerse = nil
        activeSurah = nil
        isLoading = false
    }
}
