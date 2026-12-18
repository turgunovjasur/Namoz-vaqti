import AppIntents
import AVFoundation
import SwiftUI

@available(iOS 18.0, *)
struct LedgerVoiceSettings: View {
    @ObservedObject private var recorder = LedgerVoiceRecorder.shared
    @State private var permission = AVAudioApplication.shared.recordPermission
    @AppStorage(LedgerVoicePreference.key) private var enabled = false
    @AppStorage(LedgerVoicePreference.modeKey) private var mode: LedgerVoiceMode = .automatic
    @State private var status: String?

    var body: some View {
        Section("Ovozli yozuvlar") {
            Toggle("Ovoz orqali hisob qo‘shish", isOn: Binding(get: { enabled }, set: setEnabled))
                .accessibilityIdentifier("hisob.voice.enabled")
        }
        .task(id: enabled) {
            guard enabled, AVAudioApplication.shared.recordPermission == .undetermined else { return }
            _ = await AVAudioApplication.requestRecordPermission()
            permission = AVAudioApplication.shared.recordPermission
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            permission = AVAudioApplication.shared.recordPermission
        }

        if enabled {
            Section {
                modeOption(.automatic, title: "Avtomatik tahlil")
                modeOption(.recordOnly, title: "Faqat yozib olish")
            } footer: {
                Text(mode == .automatic
                     ? "Yozuv tugagach, audio tahlil uchun Gemini’ga yuboriladi. Asl audio qoralamada saqlanadi."
                     : "Audio telefonda saqlanadi. Gemini’ga faqat tahlil uchun o‘zingiz tanlagan yozuv yuboriladi.")
            }
            Section {
                ShortcutsLink()
                if permission == .denied {
                    Link("Sozlamalarda mikrofonga ruxsat berish", destination: URL(string: UIApplication.openSettingsURLString)!)
                }
                Button {
                    Task {
                        do { try await recorder.toggle(); status = nil }
                        catch { status = error.localizedDescription }
                    }
                } label: {
                    Label(recorder.recordingID == nil ? "Ovoz yozishni boshlash" : "Yozuvni tugatish",
                          systemImage: recorder.recordingID == nil ? "mic" : "stop.circle")
                }.disabled(permission != .granted)
                if let status { Text(status).font(.footnote) }
            } footer: {
                Text("Action Button uchun Sozlamalar → Action Button → Shortcut orqali «Hisobga ovozli yozuv»ni tanlang.")
            }
        }
    }

    private func modeOption(_ option: LedgerVoiceMode, title: String) -> some View {
        Button {
            mode = option
            if option == .recordOnly { LedgerVoiceProcessor.shared.cancelAutomatic() }
        } label: {
            HStack {
                Text(title)
                Spacer()
                if mode == option { Image(systemName: "checkmark").foregroundStyle(HisobStyle.green) }
            }.frame(minHeight: 32).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityAddTraits(mode == option ? .isSelected : [])
            .accessibilityIdentifier("hisob.voice.mode." + option.rawValue)
    }

    private func setEnabled(_ value: Bool) {
        enabled = value
        status = nil
        if !value {
            LedgerVoiceProcessor.shared.cancelAll()
            if let id = recorder.recordingID { recorder.stop(id) }
        }
    }
}

@available(iOS 18.0, *)
struct LedgerVoiceInbox: View {
    @Binding var openDraft: LedgerVoiceDraft?
    @EnvironmentObject private var ledger: LedgerStore
    @ObservedObject private var recorder = LedgerVoiceRecorder.shared
    @EnvironmentObject private var processor: LedgerVoiceProcessor
    @StateObject private var playback = LedgerVoicePlayback()
    @AppStorage(LedgerVoicePreference.key) private var voiceEnabled = false
    @Environment(\.dynamicTypeSize) private var typeSize
    private var selecting: Bool { !selection.isEmpty }
    @State private var selection = Set<UUID>()
    @State private var success: String?
    @State private var issue: String?

    private var selectedDrafts: [LedgerVoiceDraft] { ledger.voiceDrafts.filter { selection.contains($0.id) } }
    private var pendingAnalysis: [LedgerVoiceDraft] {
        selectedDrafts.filter { $0.analysis == nil && !processor.busy.contains($0.id) }
    }
    private var canConfirm: Bool {
        !selection.isEmpty && selection.isDisjoint(with: processor.busy)
            && selectedDrafts.allSatisfy { $0.analysis != nil && ledger.canConfirmVoiceDraft($0) }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                if let success {
                    Label(success, systemImage: "checkmark.circle.fill")
                        .foregroundStyle(HisobStyle.green).font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, alignment: .leading).padding(14)
                        .background(HisobStyle.mint, in: RoundedRectangle(cornerRadius: AppRadius.control))
                        .accessibilityIdentifier("hisob.voice.success")
                }
                if ledger.voiceDrafts.isEmpty {
                    LedgerEmptyView(title: "Qoralamalar yo‘q", message: "Saqlangan ovozli yozuvlar shu yerda ko‘rinadi.")
                }
                ForEach(ledger.voiceDrafts) { draft in
                    row(draft)
                }
            }.padding(AppSpacing.pageInset)
        }.background(HisobStyle.surface)
            .menuHeader("Qoralamalar")
            .toolbar {
                if selecting {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Bekor qilish") { selection.removeAll() }
                    }
                }
            }
            .toolbar(.hidden, for: .tabBar)
            .safeAreaInset(edge: .bottom) {
                if selecting && !selection.isEmpty { batchActions }
            }
            .sheet(item: $openDraft) { draft in
                LedgerVoiceReview(id: draft.id, playback: playback) {
                    success = "1 ta yozuv hisobga qo‘shildi"
                }
            }
            .onChange(of: ledger.voiceDrafts.map(\.id)) { _, ids in
                selection.formIntersection(ids)
            }
            .onChange(of: recorder.recordingID) { _, id in if id != nil { playback.stop() } }
            .onDisappear { playback.stop() }
            .ledgerAlert($issue)
    }

    private func row(_ draft: LedgerVoiceDraft) -> some View {
        let recording = draft.id == recorder.recordingID
        let selected = selection.contains(draft.id)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                if !selecting && !recording {
                    VoiceAudioControl(id: draft.id, url: ledger.voiceFile(draft.id), playback: playback, compact: true)
                        .fixedSize(horizontal: true, vertical: false)
                        .disabled(recorder.recordingID != nil)
                }
                HStack(spacing: 10) {
                    if selecting || recording {
                        Image(systemName: recording ? "mic.fill" : selected ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(recording ? HisobStyle.red : HisobStyle.green)
                            .font(.title2).frame(width: 40).accessibilityHidden(true)
                    }
                    rowSummary(draft, recording: recording)
                }
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .contentShape(Rectangle())
                .gesture(LongPressGesture().exclusively(before: TapGesture()).onEnded { gesture in
                    switch gesture {
                    case .first: beginSelection(draft.id)
                    case .second: activate(draft)
                    }
                })
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityAction { activate(draft) }
                .accessibilityAction(named: "Tanlash") { beginSelection(draft.id) }
                .accessibilityIdentifier("hisob.voice.row." + draft.id.uuidString)
                .disabled(recording)
            }
            if let problem = processor.issues[draft.id] {
                Text(problem).font(.footnote).foregroundStyle(HisobStyle.red)
                if voiceEnabled {
                    Button("Qayta tahlil qilish") { processor.process(draft.id) }
                        .font(.subheadline.weight(.semibold))
                }
            }
        }.padding(12)
            .background(HisobStyle.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
    }

    private func rowSummary(_ draft: LedgerVoiceDraft, recording: Bool) -> some View {
        let analysis = draft.analysis
        let labels = analysis?.items.map(\.label).filter { !$0.isEmpty }.joined(separator: ", ") ?? ""
        let amount = draft.fields.amount
        let labelsIncludePrice = labels.range(of: #"(?i)\b(?:so[‘’ʻʼ']?m(?:ga|dan|lik)?|ming|million)\b"#,
                                               options: .regularExpression) != nil
        let separatePrice = !labels.isEmpty && !labelsIncludePrice && !labels.contains(where: \.isNumber)
        let editedPrice = draft.edits != nil && amount != analysis?.proposal(day: draft.day).amount
        let description = separatePrice ? labels : (analysis?.transcript ?? "")
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 3))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        return VStack(alignment: .leading, spacing: 5) {
            layout {
                Text(Self.timestamp(draft.createdAt)).font(.caption).foregroundStyle(HisobStyle.secondaryInk)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if analysis != nil && !amount.isEmpty && (separatePrice || editedPrice) {
                    Text(amount + " so‘m").font(.subheadline.weight(.semibold))
                        .monospacedDigit().foregroundStyle(HisobStyle.green)
                        .fixedSize(horizontal: false, vertical: true).layoutPriority(1)
                }
            }
            if recording {
                Text("Ovoz yozilmoqda")
            } else if processor.busy.contains(draft.id) {
                HStack { ProgressView().controlSize(.small); Text("Tahlil qilinmoqda…") }
            } else if analysis != nil {
                Text(description.isEmpty ? (labels.isEmpty ? "Nutq aniqlanmadi." : labels) : description)
                    .lineLimit(3)
            } else {
                Text("Audio saqlandi")
            }
        }.font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func beginSelection(_ id: UUID) {
        playback.stop()
        success = nil
        selection.insert(id)
    }

    private func activate(_ draft: LedgerVoiceDraft) {
        if selecting {
            if selection.contains(draft.id) { selection.remove(draft.id) }
            else { selection.insert(draft.id) }
        } else {
            playback.stop()
            success = nil
            openDraft = draft
        }
    }

    private static func timestamp(_ date: Date) -> String {
        let calendar = LedgerDate.calendar
        let day = calendar.isDateInToday(date) ? "Bugun" : calendar.isDateInYesterday(date)
            ? "Kecha" : LedgerDate.shortLabel(LedgerDate.key(date), includeYear: !calendar.isDate(date, equalTo: .now, toGranularity: .year))
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return day + String(format: ", %02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    private var batchActions: some View {
        VStack(alignment: .leading, spacing: 8) {
            if canConfirm {
                ForEach(LedgerKind.allCases) { kind in
                    let drafts = selectedDrafts.filter { $0.fields.kind == kind }
                    if !drafts.isEmpty {
                        let amount = drafts.compactMap { try? LedgerMoney.parse($0.fields.amount) }.reduce(Decimal.zero) { $0 + Decimal($1) }
                        Text("\(drafts.count) ta \(kind.title.lowercased()) · " + LedgerMoney.text(amount) + " so‘m")
                            .font(.subheadline.weight(.semibold))
                    }
                }
                Button("Tasdiqlash (\(selection.count))", action: confirmSelection)
                    .buttonStyle(AppPrimaryButtonStyle()).accessibilityIdentifier("hisob.voice.confirmSelected")
            }
            if voiceEnabled && !pendingAnalysis.isEmpty {
                Button("AI bilan tahlil qilish (\(pendingAnalysis.count))") {
                    for draft in pendingAnalysis { processor.process(draft.id) }
                }.buttonStyle(AppPrimaryButtonStyle()).accessibilityIdentifier("hisob.voice.analyzeSelected")
            } else if !selection.isDisjoint(with: processor.busy) {
                ProgressView("Tahlil qilinmoqda…")
            } else if !canConfirm {
                Text("Tasdiqlash uchun qoralamani ochib, summa va kategoriyani tekshiring.").font(.footnote)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, AppSpacing.pageInset).padding(.vertical, 8).background(HisobStyle.surface)
    }

    private func confirmSelection() {
        let ids = selection
        do {
            try ledger.confirmVoiceDrafts(ids)
            if let activeID = playback.activeID, ids.contains(activeID) { playback.stop() }
            for id in ids { processor.cancel(id) }
            success = "\(ids.count) ta yozuv hisobga qo‘shildi"
            selection.removeAll()
        } catch { issue = error.localizedDescription }
    }
}

@available(iOS 18.0, *)
private struct LedgerVoiceReview: View {
    let id: UUID
    @ObservedObject var playback: LedgerVoicePlayback
    let didConfirm: () -> Void
    @AppStorage(LedgerVoicePreference.key) private var voiceEnabled = false
    @EnvironmentObject private var ledger: LedgerStore
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var processor: LedgerVoiceProcessor
    @ObservedObject private var recorder = LedgerVoiceRecorder.shared
    @FocusState private var focused: LedgerEditorField?
    @State private var choosingCategory = false
    @State private var issue: String?
    @State private var deleting = false

    private var draft: LedgerVoiceDraft? { ledger.voiceDrafts.first { $0.id == id } }

    private func field<T>(_ path: WritableKeyPath<LedgerVoiceFields, T>, initial: T) -> Binding<T> {
        Binding(get: { draft?.fields[keyPath: path] ?? initial }, set: { value in
            do {
                try ledger.updateVoiceDraft(id) { item in
                    var updated = item.fields
                    updated[keyPath: path] = value
                    if updated.kind != item.fields.kind { updated.categoryID = "" }
                    item.edits = updated
                }
            } catch { issue = error.localizedDescription }
        })
    }

    var body: some View {
        NavigationStack {
            if let draft {
                ScrollView {
                    VStack(alignment: .leading, spacing: AppSpacing.cardGap) {
                        if draft.analysis != nil {
                            LedgerSegments(title: "Yozuv turi", choices: [.expense, .income],
                                           selection: field(\.kind, initial: .expense)) { $0.title }.frame(minHeight: 36)
                            LedgerAmountCard(text: field(\.amount, initial: ""), focus: $focused,
                                             title: "Summa", identifier: "hisob.voice.amount") { EmptyView() }
                            VStack(spacing: 8) {
                                LedgerCategoryButton(kind: draft.fields.kind, categoryID: draft.fields.categoryID) {
                                    dismissKeyboard()
                                    choosingCategory = true
                                }
                                LedgerNoteRow(note: field(\.note, initial: ""), focus: $focused)
                                LedgerDateRow(title: "Sana", symbol: "calendar",
                                    date: Binding(get: { LedgerDate.date(draft.fields.day) ?? draft.createdAt },
                                                  set: { field(\.day, initial: draft.day).wrappedValue = LedgerDate.key($0) }),
                                    dismissKeyboard: dismissKeyboard).ledgerFieldCard()
                            }
                        }
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Asl audio").font(.headline)
                            VoiceAudioControl(id: id, url: ledger.voiceFile(id), playback: playback, compact: false)
                                .disabled(recorder.recordingID != nil)
                            analysisSection(draft)
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(16)
                            .background(HisobStyle.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                        Button(role: .destructive) { deleting = true } label: {
                            Label("Qoralamani o‘chirish", systemImage: "trash")
                                .frame(maxWidth: .infinity).padding(.vertical, 8)
                        }
                    }.padding(AppSpacing.pageInset)
                }.scrollDismissesKeyboard(.interactively).background(HisobStyle.surface)
                    .keyboardDismissBar(visible: focused != nil, identifier: "hisob.dismissKeyboard", dismiss: dismissKeyboard)
                    .formHeader("Yangi yozuv")
                    .navigationDestination(isPresented: $choosingCategory) {
                        LedgerCategoryPicker(kind: draft.fields.kind, categories: ledger.categories(draft.fields.kind).filter { !$0.isLoan },
                                             categoryID: draft.fields.categoryID) {
                            field(\.categoryID, initial: "").wrappedValue = $0
                            choosingCategory = false
                        }
                    }
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { SheetCloseButton { dismiss() } }
                        if draft.analysis != nil {
                            ToolbarItem(placement: .confirmationAction) {
                                FormToolbarButton("Tasdiqlash") { finish(true) }
                                    .disabled(!ledger.canConfirmVoiceDraft(draft) || processor.busy.contains(id) || recorder.recordingID == id)
                                    .accessibilityIdentifier("hisob.voice.confirm")
                            }
                        }
                    }
            }
        }
        .onDisappear { playback.stop() }
        .confirmationDialog("Qoralama va asl audio o‘chirilsinmi?", isPresented: $deleting, titleVisibility: .visible) {
            Button("O‘chirish", role: .destructive) { finish(false) }
        }
        .ledgerAlert($issue)
        .tint(HisobStyle.green)
    }

    @ViewBuilder private func analysisSection(_ draft: LedgerVoiceDraft) -> some View {
        if let analysis = draft.analysis {
            VStack(alignment: .leading, spacing: 6) {
                Label("AI natijasi", systemImage: "sparkles").font(.subheadline.weight(.semibold))
                    .foregroundStyle(HisobStyle.green)
                Text(analysis.transcript.isEmpty ? "Nutq aniqlanmadi." : analysis.transcript)
                    .font(.subheadline).textSelection(.enabled)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(12)
                .background(HisobStyle.mint, in: RoundedRectangle(cornerRadius: AppRadius.control))
        } else if processor.busy.contains(id) {
            ProgressView("Tahlil qilinmoqda…")
        } else if voiceEnabled {
            if let problem = processor.issues[id] { Text(problem).font(.footnote).foregroundStyle(HisobStyle.red) }
            Button { dismissKeyboard(); processor.process(id) } label: {
                Label(processor.issues[id] == nil ? "AI bilan tahlil qilish" : "Qayta tahlil qilish", systemImage: "sparkles")
                    .frame(maxWidth: .infinity)
            }.buttonStyle(.bordered).controlSize(.large).accessibilityIdentifier("hisob.voice.analyze")
        } else {
            Text("AI bilan tahlil qilish uchun Hisob sozlamalarida «Ovoz orqali hisob qo‘shish»ni yoqing.")
                .font(.footnote).foregroundStyle(HisobStyle.secondaryInk)
        }
    }

    private func dismissKeyboard() {
        focused = nil
        InputKeyboard.dismiss()
    }

    private func finish(_ confirm: Bool) {
        do {
            try ledger.finishVoiceDraft(id, confirm: confirm)
            processor.cancel(id)
            playback.stop()
            if confirm { didConfirm() }
            dismiss()
        } catch { issue = error.localizedDescription }
    }
}

@available(iOS 18.0, *)
@MainActor private final class LedgerVoicePlayback: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var activeID: UUID?
    @Published private(set) var playing = false
    @Published private(set) var errorID: UUID?
    private var player: AVAudioPlayer?
    private var ownsSession = false
    var position: TimeInterval { player?.currentTime ?? 0 }

    private func prepare(_ id: UUID, url: URL) throws -> AVAudioPlayer {
        if activeID == id, let player { return player }
        stop()
        let next = try AVAudioPlayer(contentsOf: url)
        next.delegate = self
        player = next
        activeID = id
        return next
    }

    func toggle(_ id: UUID, url: URL) {
        guard LedgerVoiceRecorder.shared.recordingID == nil else { return }
        errorID = nil
        do {
            let audio = try prepare(id, url: url)
            if audio.isPlaying {
                audio.pause()
                playing = false
                releaseSession()
            } else {
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.playback)
                try session.setActive(true)
                ownsSession = true
                guard audio.play() else { throw LedgerVoiceIssue("Audioni ijro etib bo‘lmadi.") }
                playing = true
            }
        } catch {
            stop()
            errorID = id
        }
    }

    func seek(_ time: TimeInterval, id: UUID, url: URL) {
        guard LedgerVoiceRecorder.shared.recordingID == nil else { return }
        do {
            let audio = try prepare(id, url: url)
            objectWillChange.send()
            audio.currentTime = time
        } catch { errorID = id }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            guard self.player === player else { return }
            self.stop()
        }
    }

    func stop() {
        player?.stop()
        player = nil
        activeID = nil
        playing = false
        releaseSession()
    }

    private func releaseSession() {
        if ownsSession, LedgerVoiceRecorder.shared.recordingID == nil {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
        ownsSession = false
    }
}

@available(iOS 18.0, *)
private struct VoiceAudioControl: View {
    let id: UUID
    let url: URL
    @ObservedObject var playback: LedgerVoicePlayback
    let compact: Bool
    @State private var duration: TimeInterval?
    @State private var waveform: [Float] = []
    private var active: Bool { playback.activeID == id }

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.25, paused: !(active && playback.playing))) { _ in
            let position = active ? playback.position : 0
            let playing = active && playback.playing
            let play = Button { playback.toggle(id, url: url) } label: {
                Image(systemName: playing ? "pause.fill" : "play.fill")
                    .foregroundStyle(HisobStyle.green)
                    .frame(width: 40, height: 40)
                    .background(HisobStyle.mint, in: Circle())
            }.buttonStyle(.plain)
                .accessibilityLabel(playing ? "Pauza" : "Asl audioni tinglash")
                .accessibilityIdentifier(compact ? "hisob.voice.play." + id.uuidString : "hisob.voice.originalAudio")
            if compact {
                VStack(spacing: 3) {
                    play
                    if let duration {
                        Text(time(active ? position : duration))
                            .font(.caption2.monospacedDigit()).foregroundStyle(HisobStyle.secondaryInk)
                    }
                    if playback.errorID == id { Image(systemName: "exclamationmark.triangle").accessibilityLabel("Audio ochilmadi") }
                }
            } else {
                VStack(alignment: .leading) {
                    HStack {
                        play
                        seekControl(position)
                        Text(time(position) + " / " + (duration.map(time) ?? "–:––")).font(.caption.monospacedDigit())
                    }
                    if playback.errorID == id {
                        Text("Asl audio faylini ijro etib bo‘lmadi.").font(.footnote).foregroundStyle(HisobStyle.red)
                    }
                }
            }
        }
        .task(id: url) {
            if let seconds = try? await AVURLAsset(url: url).load(.duration).seconds, seconds.isFinite, seconds > 0 {
                duration = seconds
                if !compact {
                    let samples = await Task.detached(priority: .utility) { Self.audioPeaks(url) }.value
                    if !Task.isCancelled { waveform = samples }
                }
            }
        }
    }

    @ViewBuilder private func seekControl(_ position: TimeInterval) -> some View {
        let slider = Slider(value: Binding(get: { min(position, duration ?? 0) },
                                           set: { playback.seek($0, id: id, url: url) }),
                            in: 0...max(0.01, duration ?? 0)).disabled(duration == nil)
            .accessibilityLabel("Audio vaqti")
        if waveform.isEmpty || duration == nil {
            slider
        } else if let duration {
            GeometryReader { area in
                HStack(spacing: 2) {
                    ForEach(waveform.indices, id: \.self) { i in
                        Capsule().fill(Double(i) / Double(waveform.count) < position / duration
                                       ? HisobStyle.green : HisobStyle.secondaryInk.opacity(0.5))
                            .frame(height: max(3, CGFloat(waveform[i]) * 28))
                    }
                }.frame(maxHeight: .infinity).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onChanged {
                        let ratio = min(1, max(0, $0.location.x / max(1, area.size.width)))
                        playback.seek(duration * ratio, id: id, url: url)
                    })
            }.frame(height: 44).accessibilityRepresentation { slider }
        }
    }

    nonisolated private static func audioPeaks(_ url: URL) -> [Float] {
        guard let file = try? AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false),
              file.length > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 1024) else { return [] }
        let count = min(40, Int(file.length))
        var peaks: [Float] = []
        for i in 0..<count {
            file.framePosition = file.length * Int64(i) / Int64(count)
            let frames = AVAudioFrameCount(min(1024, file.length - file.framePosition))
            guard (try? file.read(into: buffer, frameCount: frames)) != nil,
                  let samples = buffer.floatChannelData?[0] else { return [] }
            peaks.append(UnsafeBufferPointer(start: samples, count: Int(buffer.frameLength)).reduce(0) { max($0, abs($1)) })
        }
        let scale = max(peaks.max() ?? 0, 0.001)
        return peaks.map { sqrt($0 / scale) }
    }

    private func time(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds.rounded(.down)).formatted(.time(pattern: .minuteSecond))
    }
}
