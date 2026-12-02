import AVFoundation

@main struct RecitationReplayChecks {
    // Four 8 kHz MP3 frames of a generated 440 Hz tone.
    private static let source = Data(base64Encoded: """
        /+MYxAAK+I7FuUMAAqoFKLbQHd3d3P4iIifu7u//1wMDA3NQQOIg+D78EHXf4Y4D
        fpDHLv5zp93SJoc4WcQ3/GVEJRyhC3+D/+MYxA8QmUKQAZRQAG8H6ge5ABlxEnAP
        iYDmR1gd6mHvgGgCQCorCKC6//IR6KpEPh8ab//5CgNCUJA1/4lOg1UIAO22gD//
        /+MYxAcOyI7FudAYAer61Mms+UDoXSHGXkA1JPZIEFkcgaGA4CGBAcBhA4sjkLJJ
        yKSYsjkLLXZ1M1uzS12daa2qEGvwJQiH/+MYxAYMgJKY8ABMQY1pAoETGgISQWVR
        TFUMpJLKVRTFWZSSXdkU1mdkku7IprM7u3uzGrM7u3/8TEFNRTMuMTAwqqqqqqqq
        """, options: .ignoreUnknownCharacters)!

    static func main() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let sampleURL = root.appendingPathComponent("sample.mp3")
        try source.write(to: sampleURL)
        let original = try AVAudioFile(forReading: sampleURL)
        let url = Reciter.allCases[0].audioURL(surah: 1, verse: 1)
        let other = Reciter.allCases[0].audioURL(surah: 1, verse: 2)
        let otherReciter = Reciter.allCases[1].audioURL(surah: 1, verse: 1)
        var prepared: RecitationAudioFile? = try await RecitationPlayer.makeHeadphoneAudio(source)
        let caf = prepared!.url
        let audio = try AVAudioFile(forReading: caf)
        precondition(audio.length == 9600 + original.length, "Headphone audio must retain the 1.2 second lead-in")
        var replay = RecitationReplay(url: url, source: source, headphones: prepared)
        precondition(replay?.matching(url)?.source == source && replay?.matching(url)?.headphones === prepared)
        precondition(replay?.matching(other) == nil && replay?.matching(otherReciter) == nil)
        prepared = nil
        precondition(FileManager.default.fileExists(atPath: caf.path))
        replay = RecitationReplay(url: other, source: source, headphones: nil)
        precondition(!FileManager.default.fileExists(atPath: caf.path), "Evicting the last owner must clean the CAF")
        let large = Data(count: RecitationReplay.sourceLimit + 1)
        precondition(RecitationReplay(url: url, source: large, headphones: nil) == nil)
        let oversized = root.appendingPathComponent("large.caf")
        try Data().write(to: oversized)
        let handle = try FileHandle(forWritingTo: oversized)
        try handle.truncate(atOffset: UInt64(RecitationReplay.headphoneLimit + 1))
        try handle.close()
        let limited = RecitationReplay(url: url, source: source, headphones: RecitationAudioFile(oversized))
        precondition(limited?.source == source && limited?.headphones == nil)
        precondition(!FileManager.default.fileExists(atPath: oversized.path))
        let cancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            _ = try await RecitationPlayer.makeHeadphoneAudio(source)
        }
        do { try await cancelled.value; preconditionFailure("Cancelled preparation must stop") }
        catch is CancellationError {}
        print("PASS: recitation replay keys, headphone lead-in, bounded storage, cancellation and file cleanup")
    }
}
