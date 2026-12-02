import SwiftUI

private enum ReminderPickerRoute: String, Identifiable {
    case when, time
    var id: String { rawValue }
}

struct ReminderEditor: View {
    @EnvironmentObject private var store: ReminderStore
    @EnvironmentObject private var prayers: ReminderPrayerTimes
    @EnvironmentObject private var notifications: ReminderNotifications
    @Environment(\.dismiss) private var dismiss
    private enum Field { case title, note }
    @FocusState private var focusedField: Field?
    @State private var draft: PersonalReminder
    @State private var picker: ReminderPickerRoute?
    @State private var saving = false
    @State private var deleting = false
    @State private var confirmingElapsedTime = false
    var onSaved: () -> Void
    private let isNew: Bool
    init(item: PersonalReminder?, onSaved: @escaping () -> Void = {}) {
        let initial = item ?? PersonalReminder.newDraft()
        _draft = State(initialValue: initial); isNew = item == nil; self.onSaved = onSaved
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Eslatma nomi", text: $draft.title, prompt: Text("Eslatma nomi").foregroundColor(Palette.mutedInk)).font(.headline)
                        .focused($focusedField, equals: .title)
                        .submitLabel(.next).onSubmit { focusedField = .note }
                        .accessibilityIdentifier("reminders.title")
                        .appInputRow()
                    TextField("Izoh (ixtiyoriy)", text: $draft.note, prompt: Text("Izoh (ixtiyoriy)").foregroundColor(Palette.mutedInk), axis: .vertical)
                        .focused($focusedField, equals: .note)
                        .lineLimit(1...5)
                        .accessibilityIdentifier("reminders.note")
                        .appInputRow()
                    if draft.title.trimmingCharacters(in: .whitespacesAndNewlines).count > PersonalReminder.titleLimit {
                        Text("Nom ko‘pi bilan \(PersonalReminder.titleLimit) belgidan iborat bo‘lsin.").font(.footnote)
                    }
                    if draft.note.count > PersonalReminder.noteLimit {
                        Text("Izoh ko‘pi bilan \(PersonalReminder.noteLimit) belgidan iborat bo‘lsin.").font(.footnote)
                    }
                }.listRowBackground(Palette.card)
                Section {
                    Button { openPicker(.when) } label: {
                        field("Qachon", value: draft.whenTitle(), icon: "calendar", detail: draft.whenSubtitle())
                    }.accessibilityIdentifier("reminders.when")
                    Button { openPicker(.time) } label: {
                        field("Vaqt", value: draft.timingLabel, icon: "clock")
                    }.accessibilityIdentifier("reminders.time")
                } header: {
                    Text("Jadval")
                } footer: {
                    Text("Toshkent vaqti bilan.")
                }
                .listRowBackground(Palette.card)
                if let error = store.error {
                    Label(error, systemImage: "exclamationmark.circle").foregroundStyle(.red)
                        .font(.footnote).listRowBackground(Palette.card)
                }
                if !isNew {
                    Section {
                        Button("Eslatmani o‘chirish", role: .destructive) { focusedField = nil; deleting = true }
                            .accessibilityIdentifier("reminders.editor.delete")
                    }.listRowBackground(Palette.card)
                }
            }.disabled(saving).scrollDismissesKeyboard(.interactively)
                .groupedPageSpacing().scrollContentBackground(.hidden).background(Palette.paper)
                .keyboardDismissBar(visible: focusedField != nil, identifier: "reminders.dismissKeyboard") { focusedField = nil }
                .formHeader(isNew ? "Yangi eslatma" : "Tahrirlash")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        FormToolbarButton("Yopish") { dismiss() }.disabled(saving).accessibilityIdentifier("reminders.editor.close")
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        FormToolbarButton("Saqlash") {
                            focusedField = nil
                            if isNew && draft.hasElapsedOnce(at: Date(), prayerTime: prayers.time) {
                                confirmingElapsedTime = true
                            } else { save() }
                        }.bold().disabled(saving || !valid)
                            .accessibilityIdentifier("reminders.save")
                    }
                }.interactiveDismissDisabled(saving)
                .sheet(item: $picker) { route in
                    switch route {
                    case .when: ReminderWhenPicker(initial: draft) { draft = $0 }
                    case .time: ReminderTimePicker(initial: draft) { draft = $0 }
                    }
                }
                .alert("Bu vaqt o‘tgan", isPresented: $confirmingElapsedTime) {
                    Button("Ertaga eslatish") {
                        draft.startDate = ReminderCalendar.adding(1, to: ReminderCalendar.start(Date()))
                        save()
                    }
                    Button("Vaqtni o‘zgartirish", role: .cancel) { openPicker(.time) }
                } message: { Text("Eslatma ertaga shu vaqtga saqlansinmi?") }
                .confirmationDialog("Eslatma o‘chirilsinmi?", isPresented: $deleting, titleVisibility: .visible) {
                    Button("O‘chirish", role: .destructive) { if store.delete(draft.id) { onSaved(); dismiss() } }
                    Button("Bekor qilish", role: .cancel) {}
                } message: { Text("Eslatma va uning kelgusi takrorlanishlari o‘chadi.") }
        }.tint(Palette.green)
            .onAppear { if isNew { focusedField = .title } }
    }
    private func openPicker(_ route: ReminderPickerRoute) {
        focusedField = nil
        picker = route
    }

    private var valid: Bool {
        draft.hasValidText &&
        (draft.repeatRule != .weekdays || !draft.weekdays.isEmpty) &&
        (draft.repeatRule != .dates || !(draft.selectedDates ?? []).isEmpty)
    }
    private func field(_ title: String, value: String, icon: String, detail: String? = nil) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).frame(width: 24).accessibilityHidden(true)
            Text(title).layoutPriority(1)
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 2) {
                Text(value).foregroundStyle(Palette.green)
                if let detail {
                    Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }.multilineTextAlignment(.trailing)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
        }
        .foregroundStyle(Palette.ink)
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
    private func save() {
        guard store.save(draft) else { return }
        saving = true
        Task {
            if store.state.notificationsEnabled { await notifications.requestPermission() }
            onSaved(); dismiss()
        }
    }
}

struct ReminderTimePicker: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("namoz.region") private var regionID = "Toshkent"
    @State private var draft: PersonalReminder
    @State private var before: Bool
    let onSelect: (PersonalReminder) -> Void
    init(initial: PersonalReminder, onSelect: @escaping (PersonalReminder) -> Void) {
        _draft = State(initialValue: initial); _before = State(initialValue: initial.offsetMinutes < 0)
        self.onSelect = onSelect
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Vaqt turi", selection: $draft.timeKind) {
                        Text("Aniq vaqt").tag(ReminderTimeKind.fixed)
                        Text("Namozga bog‘lash").tag(ReminderTimeKind.prayer)
                    }.pickerStyle(.segmented).accessibilityIdentifier("reminders.timeKind")
                }.listRowBackground(Palette.card)
                if draft.timeKind == .fixed {
                    Section("Toshkent vaqti") {
                        HStack(spacing: 0) {
                            VStack {
                                Text("Soat").font(.caption).foregroundStyle(.secondary)
                                Picker("Soat", selection: $draft.hour) {
                                    ForEach(0..<24, id: \.self) { Text(String(format: "%02d", $0)).tag($0) }
                                }.pickerStyle(.wheel).accessibilityIdentifier("reminders.hour")
                            }
                            Text(":").font(.title2.bold())
                            VStack {
                                Text("Daqiqa").font(.caption).foregroundStyle(.secondary)
                                Picker("Daqiqa", selection: $draft.minute) {
                                    ForEach(0..<60, id: \.self) { Text(String(format: "%02d", $0)).tag($0) }
                                }.pickerStyle(.wheel).accessibilityIdentifier("reminders.minute")
                            }
                        }.frame(height: 190)
                    }.listRowBackground(Palette.card)
                } else {
                    Section {
                        Picker("Namoz", selection: $draft.prayer) {
                            ForEach(Prayer.allCases.filter { $0 != .quyosh }) { Text($0.rawValue).tag($0.rawValue) }
                        }.pickerStyle(.menu).accessibilityIdentifier("reminders.prayer")
                    } footer: {
                        Text("Namoz vaqtlari \(regionName) hududi uchun olinadi.")
                    }
                    .listRowBackground(Palette.card)
                    Section {
                        Picker("Qachon", selection: $before) {
                            Text("Oldin").tag(true); Text("Keyin").tag(false)
                        }.pickerStyle(.segmented).onChange(of: before) { value in
                            draft.offsetMinutes = abs(draft.offsetMinutes) * (value ? -1 : 1)
                        }
                        Stepper("\(abs(draft.offsetMinutes)) daqiqa", value: Binding(get: { abs(draft.offsetMinutes) }, set: {
                            draft.offsetMinutes = $0 * (before ? -1 : 1)
                        }), in: 0...180, step: 5)
                    } header: {
                        Text("Eslatish vaqti")
                    } footer: {
                        Text(draft.timingLabel)
                    }
                    .listRowBackground(Palette.card)
                }
            }.groupedPageSpacing().scrollContentBackground(.hidden).background(Palette.paper)
                .menuHeader("Vaqt")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Bekor qilish") { dismiss() }.accessibilityIdentifier("reminders.picker.close") }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Tanlash") { onSelect(draft); dismiss() }.bold().accessibilityIdentifier("reminders.picker.select")
                    }
                }
        }.tint(Palette.green)
    }
    private var regionName: String { PrayerGroup.catalog.flatMap(\.regions).first { $0.id == regionID }?.name ?? regionID }
}

private enum ReminderWhenPage { case date, weekdays }

struct ReminderWhenPicker: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var draft: PersonalReminder
    @State private var page: ReminderWhenPage?
    @State private var beforePage: PersonalReminder?
    @State private var daily = false
    private var manualDates: Set<String> { draft.selectedDates ?? [ReminderCalendar.key(Date())] }
    private var firstManualDay: Date {
        manualDates.min().flatMap(ReminderCalendar.date) ?? Date()
    }
    private var dailyStart: Date {
        draft.repeatRule == .daily ? ReminderCalendar.start(draft.startDate) : ReminderCalendar.start(Date())
    }
    let onSelect: (PersonalReminder) -> Void
    init(initial: PersonalReminder, onSelect: @escaping (PersonalReminder) -> Void) {
        _draft = State(initialValue: initial); self.onSelect = onSelect
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.cardGap) {
                    if let page {
                        switch page {
                        case .weekdays:
                            VStack(spacing: 0) {
                                ForEach(ReminderCalendar.weekdays, id: \.0) { day, label in
                                    Toggle(label, isOn: Binding(get: { draft.weekdays.contains(day) }, set: {
                                        if $0 { draft.weekdays.insert(day) } else { draft.weekdays.remove(day) }
                                    })).padding(14)
                                    if day != ReminderCalendar.weekdays.last?.0 { Divider().padding(.horizontal, 14) }
                                }
                            }.background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                        case .date:
                            Toggle("Har kuni", isOn: $daily)
                                .padding(16).background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                                .accessibilityIdentifier("reminders.when.daily")
                            ReminderMonthGrid(initial: daily ? max(Date(), dailyStart) : firstManualDay,
                                              selected: manualDates, dailyFrom: daily ? dailyStart : nil) { key in
                                var dates = manualDates
                                if dates.contains(key) { dates.remove(key) } else { dates.insert(key) }
                                draft.selectedDates = dates
                            }
                            .id(daily)
                            let dates = manualDates.sorted()
                            if daily {
                                Text(ReminderCalendar.calendar.isDateInToday(dailyStart)
                                     ? "Bugundan boshlab har kuni" : ReminderMonthGrid.dateLabel(dailyStart) + " dan boshlab har kuni")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            } else if !dates.isEmpty {
                                Text("Tanlangan sanalar (\(dates.count))").font(.subheadline.weight(.semibold))
                                    .accessibilityAddTraits(.isHeader)
                                VStack(spacing: 0) {
                                    ForEach(dates, id: \.self) { key in
                                        if let date = ReminderCalendar.date(key) {
                                            let label = ReminderMonthGrid.dateLabel(date)
                                            HStack {
                                                Text(label)
                                                Spacer()
                                                Button { draft.selectedDates = manualDates.subtracting([key]) } label: {
                                                    Image(systemName: "minus.circle").appIconTarget()
                                                }.accessibilityLabel(label + " sanasini olib tashlash")
                                            }.padding(.leading, 16).padding(.trailing, 4)
                                        }
                                        if key != dates.last { Divider().padding(.leading, 16) }
                                    }
                                }.background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                            }
                        }
                    } else {
                        options
                    }
                }.padding(AppSpacing.pageInset)
            }.background(Palette.paper).foregroundStyle(Palette.ink)
                .menuHeader(pageTitle)
                .toolbar {
                    if page != nil {
                        ToolbarItem(placement: .cancellationAction) {
                            Button { cancelPage() } label: { Label("Orqaga", systemImage: "chevron.left") }
                                .accessibilityIdentifier("reminders.when.back")
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        if page != nil {
                            Button("Tanlash") { apply() }.bold()
                                .disabled(page == .weekdays ? draft.weekdays.isEmpty : (!daily && manualDates.isEmpty))
                                .accessibilityIdentifier("reminders.picker.select")
                        } else {
                            Button { dismiss() } label: { Image(systemName: "xmark") }
                                .accessibilityLabel("Yopish").accessibilityIdentifier("reminders.picker.close")
                        }
                    }
                }
        }.tint(Palette.green)
            .presentationDetents(dynamicTypeSize.isAccessibilitySize || page != nil ? [.large] : [.height(275), .large])
            .presentationDragIndicator(.visible)
    }
    private var pageTitle: String {
        switch page {
        case .date: return "Sana tanlash"
        case .weekdays: return "Hafta kunlari"
        case nil: return "Qachon eslatilsin?"
        }
    }
    private var options: some View {
        VStack(spacing: 0) {
            let usesWeekdays = draft.repeatRule == .weekdays || draft.repeatRule == .weekly
            option("Sana tanlash", subtitle: usesWeekdays ? "Bitta yoki bir nechta sana" :
                       (draft.repeatRule == .once ? draft.whenSubtitle() : draft.whenTitle()),
                   icon: "calendar", id: "date", selected: !usesWeekdays) {
                open(.date)
            }
            Divider().padding(.leading, 52)
            option("Hafta kunlari", subtitle: usesWeekdays ? draft.whenSubtitle() : "Tanlangan kunlarda takrorlanadi",
                   icon: "calendar", id: "weekdays", selected: usesWeekdays) {
                open(.weekdays)
            }
        }.background(Palette.card).clipShape(RoundedRectangle(cornerRadius: AppRadius.card))
    }
    private func option(_ title: String, subtitle: String, icon: String, id: String,
                        selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.title3).frame(width: 26).foregroundStyle(Palette.green)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline)
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading)
                if selected { Image(systemName: "checkmark").font(.headline).foregroundStyle(Palette.green) }
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
            }.padding(.horizontal, 16).padding(.vertical, 14).contentShape(Rectangle())
                .background(selected ? Palette.green.opacity(0.07) : .clear)
        }.buttonStyle(.plain).accessibilityIdentifier("reminders.when." + id)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
    private func open(_ destination: ReminderWhenPage) {
        beforePage = draft
        switch destination {
        case .date:
            daily = draft.repeatRule == .daily
            if !daily { draft.selectSchedule(.dates) }
        case .weekdays:
            if draft.repeatRule == .weekly {
                draft.weekdays = [ReminderCalendar.calendar.component(.weekday, from: draft.startDate)]
                draft.repeatRule = .weekdays
            } else { draft.selectSchedule(.weekdays) }
        }
        page = destination
    }
    private func cancelPage() {
        if let beforePage { draft = beforePage }
        beforePage = nil
        page = nil
    }
    private func apply() {
        if page == .date && daily {
            if draft.repeatRule != .daily { draft.startDate = ReminderCalendar.start(Date()) }
            draft.repeatRule = .daily
        } else if page == .date {
            let dates = manualDates
            guard let first = dates.sorted().first, let day = ReminderCalendar.date(first) else { return }
            draft.startDate = day
            draft.repeatRule = dates.count == 1 ? .once : .dates
            draft.selectedDates = dates.count == 1 ? nil : dates
        }
        onSelect(draft); dismiss()
    }
}

struct ReminderMonthGrid: View {
    @State private var month: Date
    let selected: Set<String>
    let dailyFrom: Date?
    let onSelect: (String) -> Void
    init(initial: Date, selected: Set<String>, dailyFrom: Date? = nil, onSelect: @escaping (String) -> Void) {
        _month = State(initialValue: ReminderCalendar.calendar.date(from: ReminderCalendar.calendar.dateComponents([.year, .month], from: initial))!)
        self.dailyFrom = dailyFrom
        self.selected = selected; self.onSelect = onSelect
    }
    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Button { move(-1) } label: { Image(systemName: "chevron.left").appIconTarget() }
                    .accessibilityIdentifier("reminders.calendar.previous").accessibilityLabel("Oldingi oy")
                    .disabled(ReminderCalendar.key(month).hasPrefix("2000-01"))
                Spacer(); Text(monthTitle).font(.headline); Spacer()
                Button { move(1) } label: { Image(systemName: "chevron.right").appIconTarget() }
                    .accessibilityIdentifier("reminders.calendar.next").accessibilityLabel("Keyingi oy")
                    .disabled(ReminderCalendar.key(month).hasPrefix("2100-12"))
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 4) {
                ForEach(ReminderCalendar.weekdays, id: \.0) { _, label in Text(label).font(.caption).foregroundStyle(.secondary) }
                ForEach(0..<cellCount, id: \.self) { index in
                    if index < offset { Color.clear.frame(height: AppControl.minimumHeight) }
                    else {
                        let day = ReminderCalendar.adding(index - offset, to: month)
                        let key = ReminderCalendar.key(day)
                        let isToday = ReminderCalendar.calendar.isDateInToday(day)
                        let isSelected = dailyFrom.map { day >= $0 } ?? selected.contains(key)
                        let number = Text("\(index - offset + 1)").font(.body.weight(isSelected ? .bold : .regular))
                            .frame(maxWidth: .infinity, minHeight: AppControl.minimumHeight)
                            .foregroundStyle(isSelected ? Color.white : (isToday ? Palette.green : Palette.ink))
                            .background(isSelected ? Palette.buttonGreen : (isToday ? Palette.upcoming : .clear),
                                        in: RoundedRectangle(cornerRadius: AppRadius.control))
                        Group {
                            if dailyFrom == nil {
                                Button { onSelect(key) } label: { number }.buttonStyle(.plain)
                            } else {
                                number
                            }
                        }
                        .accessibilityIdentifier("reminders.day." + key)
                        .accessibilityLabel((isToday ? "Bugun, " : "") + Self.dateLabel(day))
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
            }
        }.padding(12).background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
    }
    private var offset: Int { (ReminderCalendar.calendar.component(.weekday, from: month) + 5) % 7 }
    private var cellCount: Int { offset + ReminderCalendar.calendar.range(of: .day, in: .month, for: month)!.count }
    static func dateLabel(_ date: Date) -> String {
        "\(ReminderCalendar.dayAndMonth(date)) \(ReminderCalendar.calendar.component(.year, from: date))"
    }
    private var monthTitle: String {
        let f = DateFormatter(); f.locale = Locale(identifier: "uz_Latn_UZ"); f.timeZone = ReminderCalendar.calendar.timeZone; f.dateFormat = "LLLL yyyy"
        return f.string(from: month).capitalized
    }
    private func move(_ value: Int) { month = ReminderCalendar.calendar.date(byAdding: .month, value: value, to: month)! }
}
