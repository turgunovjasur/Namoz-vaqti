import SwiftUI
import UIKit

struct LedgerEntryEditor: View {
    @EnvironmentObject private var store: LedgerStore
    @Environment(\.dismiss) private var dismiss
    let entry: LedgerEntry?
    let repaymentFor: LedgerEntry?
    @State private var linkedLoanID: UUID?
    @State private var dueDate: Date
    @State private var kind: LedgerKind
    @State private var amount: String
    @State private var categoryID: String
    @State private var note: String
    @State private var date: Date
    @State private var paymentDate = Date()
    @State private var planExpense: Bool
    @State private var chosenPayMonth: LedgerMonth?
    @State private var error: String?
    @State private var addingCategory = false
    @State private var choosingCategory = false
    @State private var confirmDelete = false
    @State private var initialized = false
    private enum Field { case amount, note }
    @FocusState private var focusedField: Field?

    init(entry: LedgerEntry?, repaymentFor: LedgerEntry? = nil) {
        self.repaymentFor = repaymentFor
        _linkedLoanID = State(initialValue: repaymentFor?.id ?? entry?.loanID)
        let initialDate = entry.flatMap { LedgerDate.date($0.day) } ?? Date()
        _chosenPayMonth = State(initialValue: entry?.salaryMonth.flatMap { LedgerDate.date($0 + "-01") }.map { LedgerMonth($0) })
        _dueDate = State(initialValue: entry?.dueDay.flatMap(LedgerDate.date) ?? initialDate)
        self.entry = entry
        _planExpense = State(initialValue: entry?.isPlanned == true)
        _kind = State(initialValue: entry?.kind ?? repaymentFor?.kind.opposite ?? .expense)
        _amount = State(initialValue: entry.map { LedgerMoney.text(Decimal($0.amount)) } ?? "")
        _categoryID = State(initialValue: entry?.categoryID ?? repaymentFor?.kind.opposite.loanCategoryID ?? "expense.food")
        _note = State(initialValue: entry?.note ?? repaymentFor?.note ?? "")
        _date = State(initialValue: max(initialDate, repaymentFor.flatMap { LedgerDate.date($0.day) } ?? initialDate))
    }
    private var isLoan: Bool { categoryID == kind.loanCategoryID }
    private var linkedLoan: LedgerEntry? {
        linkedLoanID.flatMap { id in store.state.entries.first { $0.id == id } }
    }
    private var fixedRepayment: Bool { repaymentFor != nil || entry?.loanID != nil }
    // While editing, put this payment back into the available principal.
    private var availablePrincipal: Int64? {
        guard let loan = linkedLoan else { return nil }
        return store.remaining(loan) + (entry?.loanID == loan.id ? entry?.amount ?? 0 : 0)
    }
    private var convertibleLoans: [LedgerEntry] {
        guard let entry, !entry.isLoan, isLoan else { return [] }
        return store.state.entries.filter {
            $0.isLoan && $0.loanID == nil && $0.kind != kind && $0.day <= LedgerDate.key(date) && store.remaining($0) > 0
        }
    }
    private var selectableCategories: [LedgerCategory] {
        store.categories(kind, includeArchived: true).filter {
            !$0.isArchived || ($0.id == entry?.categoryID && $0.kind == entry?.kind)
        }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.cardGap) {
                    if fixedRepayment, let loan = linkedLoan {
                        VStack(alignment: .leading, spacing: 6) {
                            Label(kind == .income ? "Menga qaytarilgan pul" : "Men qaytargan pul",
                                  systemImage: kind == .income ? "arrow.down.left" : "arrow.up.right")
                                .font(.subheadline.weight(.semibold)).foregroundStyle(HisobStyle.green)
                                .accessibilityIdentifier("hisob.repaymentDirection")
                            Label(loan.note.isEmpty ? loan.loanTitle : loan.note, systemImage: "person.crop.circle").font(.title2.bold())
                            if let availablePrincipal {
                                Text((entry == nil ? "Qarz qoldig‘i: " : "Qaytarish mumkin bo‘lgan summa: ") + LedgerMoney.text(Decimal(availablePrincipal)) + " so‘m")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(16)
                            .background(HisobStyle.mint, in: RoundedRectangle(cornerRadius: AppRadius.card))
                    } else if entry?.isPlanned != true {
                        LedgerSegments(title: "Yozuv turi", choices: [.expense, .income], selection: $kind) { $0.title }
                            .frame(minHeight: 36)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(fixedRepayment ? "Qaytarilgan summa" : "Summa").font(.subheadline).foregroundStyle(.secondary)
                            Spacer()
                            if let availablePrincipal {
                                Button("To‘liq summa") { amount = LedgerMoney.text(Decimal(availablePrincipal)) }
                                    .font(.subheadline.weight(.semibold)).frame(minHeight: AppControl.minimumHeight)
                                    .accessibilityLabel("Qolgan summani to‘liq kiritish")
                                    .accessibilityIdentifier("hisob.fullRepayment")
                            }
                        }
                        HStack(spacing: 8) {
                            LedgerAmountField(text: $amount, large: true, label: "Summa, so‘m", identifier: "hisob.amount")
                                .focused($focusedField, equals: .amount)
                                .frame(minHeight: AppControl.minimumHeight)
                            Text("so‘m").font(.headline).foregroundStyle(.secondary)
                        }
                    }.padding(16).background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                    VStack(spacing: 8) {
                        if !fixedRepayment {
                            Button {
                                dismissKeyboard()
                                choosingCategory = true
                            } label: {
                                HStack {
                                    LedgerFieldIcon(symbol: store.category(categoryID)?.symbol ?? "tag",
                                                    color: kind == .expense ? HisobStyle.red : HisobStyle.green)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Kategoriya").font(.caption).foregroundStyle(.secondary)
                                        Text(store.category(categoryID)?.displayName ?? "Tanlang").fontWeight(.medium)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                                }.frame(minHeight: AppControl.minimumHeight).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                                .accessibilityLabel("Kategoriya, " + (store.category(categoryID)?.displayName ?? "Tanlang"))
                                .accessibilityIdentifier("hisob.categoryPicker").ledgerFieldCard()
                        }
                        if !convertibleLoans.isEmpty {
                            Picker("Qaysi qarz uchun?", selection: $linkedLoanID) {
                                Text("Yangi qarz").tag(nil as UUID?)
                                ForEach(convertibleLoans) { loan in
                                    Text((loan.note.isEmpty ? loan.loanTitle : loan.note) + " · " + LedgerMoney.text(Decimal(store.remaining(loan))))
                                        .tag(Optional(loan.id))
                                }
                            }.frame(minHeight: AppControl.minimumHeight)
                                .simultaneousGesture(TapGesture().onEnded { dismissKeyboard() }).ledgerFieldCard()
                        }
                        if !fixedRepayment, let loan = linkedLoan {
                            Label((loan.note.isEmpty ? loan.loanTitle : loan.note) + " · " +
                                  LedgerMoney.text(Decimal(store.remaining(loan))) + " so‘m", systemImage: "link")
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 12)
                        }
                        if !fixedRepayment {
                            HStack(spacing: 10) {
                                LedgerFieldIcon(symbol: "pencil", color: HisobStyle.ink)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Izoh").font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
                                    TextField("Izoh yozing (ixtiyoriy)", text: $note, axis: .vertical)
                                        .keyboardType(.default)
                                        .focused($focusedField, equals: .note)
                                        .lineLimit(1...4).autocorrectionDisabled(isLoan).accessibilityLabel("Izoh")
                                }
                            }.frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 4)
                                .frame(minHeight: AppControl.minimumHeight)
                                .contentShape(Rectangle())
                                .simultaneousGesture(TapGesture().onEnded { focusedField = .note }).ledgerFieldCard()
                        }
                        if entry == nil && kind == .expense && !isLoan && !fixedRepayment {
                            Toggle(isOn: $planExpense) { Label("Rejalashtirish", systemImage: "calendar.badge.clock") }
                                .frame(minHeight: AppControl.minimumHeight)
                                .accessibilityIdentifier("hisob.plan").ledgerFieldCard()
                        }
                        LedgerDateRow(title: planExpense ? "Rejadagi sana" : "Sana", symbol: "calendar", date: $date,
                                      minimum: linkedLoan.flatMap { LedgerDate.date($0.day) } ?? LedgerDate.date("1900-01-01")!,
                                      dismissKeyboard: dismissKeyboard).ledgerFieldCard()
                        if planExpense && entry == nil { periodHint(for: date) }
                        if store.periodMode == .salary && categoryID == LedgerCategory.salaryID {
                            payMonthRow.ledgerFieldCard()
                        }
                        if isLoan && linkedLoanID == nil {
                            LedgerDateRow(title: "Qaytarish sanasi", symbol: "calendar.badge.clock", date: $dueDate,
                                          minimum: date, dismissKeyboard: dismissKeyboard).ledgerFieldCard()
                            Text("Eslatmalar yoqilgan bo‘lsa, shu kuni qolgan qarz haqida xabar olasiz.").font(.caption).foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 10)
                        }
                    }
                    if let availablePrincipal, let paid = try? LedgerMoney.parse(amount) {
                        let left = availablePrincipal - paid
                        let preview = left < 0 ? "To‘lov qolgan qarzdan ko‘p." : left == 0 ? "Bu to‘lov bilan qarz to‘liq qaytariladi." : "To‘lovdan keyingi qarz: " + LedgerMoney.text(Decimal(left)) + " so‘m"
                        Label(preview, systemImage: left < 0 ? "exclamationmark.circle" : left == 0 ? "checkmark.circle" : "arrow.turn.down.right")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(left < 0 ? HisobStyle.red : HisobStyle.green)
                            .accessibilityElement(children: .combine).accessibilityIdentifier("hisob.repaymentPreview")
                    }
                    if let entry, entry.isPlanned {
                        DatePicker("To‘langan sana", selection: $paymentDate, in: ...Date(), displayedComponents: .date)
                            .environment(\.locale, Locale(identifier: "uz_Latn_UZ"))
                            .padding(16).background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
                        periodHint(for: paymentDate)
                        Button("To‘landi") {
                            if store.confirmPlanned(entry.id, amount: amount, date: paymentDate, categoryID: categoryID, note: note) {
                                dismiss()
                            } else { error = store.error }
                        }.buttonStyle(AppPrimaryButtonStyle()).disabled(!canSave)
                            .accessibilityIdentifier("hisob.confirmPlanned")
                    }
                    if entry != nil {
                        Button(role: .destructive) { dismissKeyboard(); confirmDelete = true } label: {
                            Label(entry?.isPlanned == true ? "Rejani o‘chirish" : "Yozuvni o‘chirish", systemImage: "trash").frame(maxWidth: .infinity).padding(.vertical, 12)
                        }
                    }
                }.padding(AppSpacing.pageInset)
            }.accessibilityIdentifier("hisob.entryScroll").scrollDismissesKeyboard(.interactively).background(Palette.paper)
            .keyboardDismissBar(visible: focusedField != nil, identifier: "hisob.dismissKeyboard", dismiss: dismissKeyboard)
            .navigationDestination(isPresented: $choosingCategory) {
                List {
                    ForEach(selectableCategories.filter { entry?.isPlanned != true || !$0.isLoan }) { category in
                        Button {
                            categoryID = category.id
                            choosingCategory = false
                        } label: {
                            HStack {
                                Label(category.displayName, systemImage: category.symbol)
                                Spacer()
                                Image(systemName: category.id == categoryID ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(category.id == categoryID ? HisobStyle.green : Color.secondary)
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain)
                            .accessibilityLabel(category.displayName)
                            .accessibilityAddTraits(category.id == categoryID ? .isSelected : [])
                            .listRowBackground(category.id == categoryID ? HisobStyle.mint : Palette.card)
                    }
                    Button {
                        addingCategory = true
                    } label: {
                        Label("Kategoriya qo‘shish", systemImage: "plus.circle")
                    }.foregroundStyle(HisobStyle.green).listRowBackground(Palette.card)
                }.groupedPageSpacing().scrollContentBackground(.hidden).background(Palette.paper)
                    .menuHeader("Kategoriya")
                    .sheet(isPresented: $addingCategory) {
                        LedgerAddCategoryView(kind: kind) { id in
                            categoryID = id
                            choosingCategory = false
                        }
                    }
            }
            .formHeader(entry?.isPlanned == true ? "Chiqim rejasi" : repaymentFor != nil ? "Qarz to‘lovini kiritish" : entry == nil ? "Yangi yozuv" : "Yozuvni tahrirlash")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { LedgerCloseButton { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    FormToolbarButton("Saqlash", action: save).bold().disabled(!canSave).accessibilityIdentifier("hisob.save")
                }
            }
            .onAppear {
                guard !initialized else { return }
                if entry == nil && repaymentFor == nil { categoryID = store.defaultCategory(kind)?.id ?? "" }
                initialized = true
                if entry == nil { focusedField = .amount }
            }
            .onChange(of: date) { value in
                if LedgerDate.key(dueDate) < LedgerDate.key(value) { dueDate = value }
            }
            .onChange(of: categoryID) { _ in
                if !isLoan { linkedLoanID = nil } else { planExpense = false }
            }
            .onChange(of: kind) { value in
                dismissKeyboard()
                if value == .income { planExpense = false }
                let wasLoan = categoryID == value.opposite.loanCategoryID
                linkedLoanID = nil
                categoryID = wasLoan ? value.loanCategoryID : store.defaultCategory(value)?.id ?? ""
            }
            .onChange(of: store.state.categories) { _ in
                if !selectableCategories.contains(where: { $0.id == categoryID }) {
                    categoryID = store.defaultCategory(kind)?.id ?? ""
                }
            }
            .confirmationDialog("Yozuv o‘chirilsinmi?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("O‘chirish", role: .destructive) {
                    if let entry, store.deleteEntry(entry.id) { dismiss() } else { error = store.error }
                }
            } message: { Text("O‘chirilgan yozuvni 10 soniya ichida tiklashingiz mumkin.") }
            .ledgerAlert($error).tint(HisobStyle.green)
        }
    }
    private func periodHint(for day: Date) -> some View {
        let key = LedgerDate.key(day)
        let cycle = store.payCycles.last { $0.firstDay <= key }
        let caption = store.periodMode == .calendar ? LedgerMonth(day).title : (cycle?.title ?? "Birinchi oylikdan oldin")
        return Label("Hisob davri · " + caption, systemImage: "calendar")
            .font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
    }

    private func dismissKeyboard() {
        focusedField = nil
        InputKeyboard.dismiss()
    }

    private var payMonth: LedgerMonth { chosenPayMonth ?? LedgerMonth(date) }

    private var payMonthRow: some View {
        HStack {
            Text("Qaysi oy uchun?")
            Spacer()
            payMonthArrow(-1)
            Text(payMonth.title).font(.subheadline.weight(.medium))
            payMonthArrow(1)
        }
    }

    private func payMonthArrow(_ step: Int) -> some View {
        Button {
            dismissKeyboard()
            chosenPayMonth = payMonth.shifted(by: step)
        } label: {
            Image(systemName: step < 0 ? "chevron.left" : "chevron.right").appIconTarget()
        }
        .accessibilityLabel(step < 0 ? "Oldingi oylik oyi" : "Keyingi oylik oyi")
        .disabled(payMonth.shifted(by: step) == payMonth)
    }

    private var canSave: Bool {
        guard store.isAvailable, let value = try? LedgerMoney.parse(amount) else { return false }
        guard let loan = linkedLoan, let availablePrincipal else { return true }
        return value <= availablePrincipal && LedgerDate.key(date) >= loan.day
    }
    private func save() {
        if store.saveEntry(id: entry?.id, kind: kind, amount: amount, categoryID: categoryID, note: note, date: date,
                           dueDate: isLoan && linkedLoanID == nil ? dueDate : nil, loanID: linkedLoanID,
                           salaryMonth: categoryID == LedgerCategory.salaryID && store.periodMode == .salary ? payMonth.key : nil,
                           isPlanned: planExpense) {
            dismiss()
        } else { error = store.error }
    }

}

private struct LedgerCloseButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) { Image(systemName: "xmark").appIconTarget() }.accessibilityLabel("Yopish")
    }
}

private struct LedgerFieldIcon: View {
    let symbol: String
    let color: Color
    var body: some View {
        Image(systemName: symbol).foregroundStyle(color).frame(width: 32, height: 32)
            .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 9))
            .accessibilityHidden(true)
    }
}

private extension View {
    func ledgerFieldCard() -> some View {
        padding(.horizontal, 12).padding(.vertical, 3)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: AppRadius.control))
    }
}

private struct LedgerDateRow: View {
    let title: String
    let symbol: String
    @Binding var date: Date
    let minimum: Date
    let dismissKeyboard: () -> Void
    @State private var showingCalendar = false
    @State private var draftDate = Date()

    var body: some View {
        Button {
            dismissKeyboard()
            draftDate = date
            showingCalendar = true
        } label: {
            HStack {
                LedgerFieldIcon(symbol: symbol, color: HisobStyle.ink)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.caption).foregroundStyle(.secondary)
                    Text(LedgerDate.label(LedgerDate.key(date))).fontWeight(.medium)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
            }.frame(minHeight: AppControl.minimumHeight).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel(title)
            .accessibilityValue(LedgerDate.label(LedgerDate.key(date)))
            .sheet(isPresented: $showingCalendar) {
                VStack(spacing: 4) {
                    HStack {
                        LedgerCloseButton { showingCalendar = false }
                        Spacer()
                        Text(title).font(.headline)
                        Spacer()
                        Color.clear.frame(width: AppControl.minimumHeight, height: 1)
                    }
                    LedgerDayPicker(date: draftDate, minimum: minimum) { draftDate = $0 }
                    Button("Tanlash") {
                        date = draftDate
                        showingCalendar = false
                    }.buttonStyle(AppPrimaryButtonStyle())
                }
                .padding()
                .presentationDetents([.height(485), .large])
                .presentationDragIndicator(.visible)
            }
    }
}

private struct LedgerDayPicker: UIViewRepresentable {
    let date: Date
    let minimum: Date
    let onSelect: (Date) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UICalendarView {
        let view = UICalendarView()
        let calendar = LedgerDate.calendar
        view.calendar = calendar
        view.locale = Locale(identifier: "uz_Latn_UZ")
        view.tintColor = UIColor(HisobStyle.green)
        view.availableDateRange = DateInterval(start: calendar.startOfDay(for: minimum), end: LedgerDate.date("9999-12-31")!)
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        view.visibleDateComponents = components
        let selection = UICalendarSelectionSingleDate(delegate: context.coordinator)
        view.selectionBehavior = selection
        selection.setSelected(components, animated: false)
        return view
    }

    func updateUIView(_ view: UICalendarView, context: Context) {
        context.coordinator.picker = self
    }

    final class Coordinator: NSObject, UICalendarSelectionSingleDateDelegate {
        var picker: LedgerDayPicker
        init(_ picker: LedgerDayPicker) { self.picker = picker }

        func dateSelection(_ selection: UICalendarSelectionSingleDate, canSelectDate dateComponents: DateComponents?) -> Bool {
            // UIKit passes nil when the user taps the highlighted day again.
            true
        }

        func dateSelection(_ selection: UICalendarSelectionSingleDate, didSelectDate dateComponents: DateComponents?) {
            picker.onSelect(dateComponents.flatMap { LedgerDate.calendar.date(from: $0) } ?? picker.date)
        }
    }
}

struct LedgerAddCategoryView: View {
    @EnvironmentObject private var store: LedgerStore
    @Environment(\.dismiss) private var dismiss
    let kind: LedgerKind
    var onSave: (String) -> Void = { _ in }
    @State private var name = ""
    @FocusState private var nameFocused: Bool
    @State private var error: String?
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Kategoriya nomi", text: $name).accessibilityLabel("Kategoriya nomi")
                        .focused($nameFocused)
                        .submitLabel(.done).onSubmit {
                            nameFocused = false
                            InputKeyboard.dismiss()
                        }
                        .padding(.horizontal, 12).frame(minHeight: AppControl.minimumHeight)
                        .overlay(RoundedRectangle(cornerRadius: AppRadius.control)
                            .strokeBorder(nameFocused ? HisobStyle.green : Color.secondary.opacity(0.4), lineWidth: 1.5))
                        .listRowInsets(EdgeInsets())
                } header: {
                    Text(kind.title + " kategoriyasi")
                } footer: {
                    Text("Ko‘pi bilan 30 belgi.")
                }
                .listRowBackground(Palette.card)
                LedgerCategorySection(kind: kind, title: "Mavjud kategoriyalar") { EmptyView() }
            }.scrollDismissesKeyboard(.interactively).groupedPageSpacing().scrollContentBackground(.hidden).background(Palette.paper)
                .formHeader("Yangi kategoriya")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { LedgerCloseButton { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        FormToolbarButton("Saqlash") {
                            if store.addCategory(name: name, kind: kind) {
                                onSave(store.state.categories.last!.id); dismiss()
                            } else { error = store.error }
                        }.bold().disabled(!(1...30).contains(name.trimmingCharacters(in: .whitespacesAndNewlines).count))
                    }
                }.ledgerAlert($error).tint(HisobStyle.green)
        }.onAppear { nameFocused = true }
            .presentationDetents([.large])
    }
}

struct LedgerSettingsView: View {
    @EnvironmentObject private var store: LedgerStore
    @Environment(\.dismiss) private var dismiss
    @State private var opening = ""
    @State private var periodMode = LedgerPeriodMode.calendar
    @FocusState private var openingFocused: Bool
    @State private var error: String?
    @State private var loaded = false
    @State private var kind: LedgerKind = .expense
    @State private var addingCategory = false
    var body: some View {
        NavigationStack {
            Form {
                Section("Hisob davri") {
                    ForEach(LedgerPeriodMode.allCases, id: \.self) { mode in
                        Button {
                            openingFocused = false
                            periodMode = mode
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Label(mode.title, systemImage: mode == .calendar ? "calendar" : "arrow.triangle.2.circlepath")
                                    Text(mode.detail).font(.footnote).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: periodMode == mode ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(periodMode == mode ? HisobStyle.green : Color.secondary)
                            }.frame(minHeight: AppControl.minimumHeight).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                            .accessibilityAddTraits(periodMode == mode ? .isSelected : [])
                            .accessibilityIdentifier("hisob.period." + mode.rawValue)
                    }
                }.listRowBackground(Palette.card)
                Section {
                    HStack {
                        Text("Summa")
                        LedgerAmountField(text: $opening, large: false, label: "Boshlang‘ich qoldiq, so‘m", identifier: "hisob.opening", signed: true)
                            .focused($openingFocused)
                        Text("so‘m").foregroundStyle(.secondary)
                    }
                    .appInputRow()
                    .contentShape(Rectangle())
                    .simultaneousGesture(TapGesture().onEnded { openingFocused = true })
                } header: { Text("Boshlang‘ich qoldiq") }
                  footer: {
                      Text("Hisobni boshlagan kuningizda qancha pul bor edi? Qoldiq manfiy bo‘lsa, summa oldiga minus qo‘ying.")
                  }
                  .listRowBackground(Palette.card)
                LedgerCategorySection(kind: kind, title: "Kategoriyalar") {
                    LedgerSegments(title: "Turi", choices: [.expense, .income], selection: $kind) { $0.title }
                        .frame(minHeight: 36).onChange(of: kind) { _ in InputKeyboard.dismiss() }
                }
                Section {
                    Button {
                        openingFocused = false
                        InputKeyboard.dismiss()
                        addingCategory = true
                    } label: { Label("Kategoriya qo‘shish", systemImage: "plus.circle") }
                }
            }.groupedPageSpacing().scrollContentBackground(.hidden).background(Palette.paper)
                .keyboardDismissBar(visible: openingFocused, identifier: "hisob.settings.dismissKeyboard") {
                    openingFocused = false
                    InputKeyboard.dismiss()
                }
                .formHeader("Hisob sozlamalari")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { LedgerCloseButton { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        FormToolbarButton("Saqlash") {
                            if store.setOpeningBalance(opening.isEmpty ? "0" : opening, periodMode: periodMode) { dismiss() }
                            else { error = store.error }
                        }.bold().disabled(!loaded || !store.isAvailable)
                    }
                }
                .disabled(!store.isAvailable)
                .onAppear {
                    if !loaded {
                        let balance = store.state.openingBalance
                        periodMode = store.periodMode
                        opening = balance == 0 ? "" : LedgerMoney.text(Decimal(balance))
                        loaded = true
                    }
                }
                .scrollDismissesKeyboard(.interactively)
                .sheet(isPresented: $addingCategory) { LedgerAddCategoryView(kind: kind) }
                .ledgerAlert($error)
                .tint(HisobStyle.green)
        }
    }
}

private struct LedgerCategorySection<Controls: View>: View {
    @EnvironmentObject private var store: LedgerStore
    let kind: LedgerKind
    let title: String
    @ViewBuilder let controls: () -> Controls
    @State private var deleting: LedgerCategory?
    @State private var error: String?

    var body: some View {
        Section {
            controls()
            ForEach(store.categories(kind)) { category in
                if category.isLoan {
                    Label("Qarz", systemImage: category.symbol)
                } else {
                    Menu {
                        Button {
                            if !store.setDefaultCategory(category.id) { error = store.error }
                        } label: { Label("Asosiy qilish", systemImage: "star") }
                        if !category.isFallback && !(store.periodMode == .salary && category.id == LedgerCategory.salaryID) {
                            let archives = store.categoryHasHistory(category.id)
                            Button(role: archives ? nil : .destructive) { deleting = category } label: {
                                Label(archives ? "Arxivlash" : "O‘chirish", systemImage: archives ? "archivebox" : "trash")
                            }
                        }
                    } label: {
                        HStack {
                            Label(category.name, systemImage: category.symbol)
                            Spacer()
                            if store.defaultCategory(kind)?.id == category.id {
                                Label("Asosiy", systemImage: "star.fill").font(.caption.weight(.medium))
                                    .foregroundStyle(HisobStyle.weekend).padding(.horizontal, 7).padding(.vertical, 3)
                                    .background(HisobStyle.weekend.opacity(0.1), in: Capsule())
                            }
                            Image(systemName: "ellipsis").foregroundStyle(.secondary)
                        }.foregroundStyle(HisobStyle.ink)
                    }.simultaneousGesture(TapGesture().onEnded { InputKeyboard.dismiss() })
                        .accessibilityIdentifier("hisob.category." + category.id)
                }
            }
        } header: {
            Text(title)
        } footer: {
            Text("Yangi yozuv ochilganda asosiy kategoriya avtomatik tanlanadi.")
        }
        .listRowBackground(Palette.card)
        .confirmationDialog(categoryActionTitle,
                            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible, presenting: deleting) { category in
            let archives = store.categoryHasHistory(category.id)
            Button(archives ? "Arxivlash" : "O‘chirish", role: archives ? nil : .destructive) {
                if !store.deleteCategory(category.id) { error = store.error }
                deleting = nil
            }
            Button("Bekor qilish", role: .cancel) { deleting = nil }
        } message: { category in
            if store.categoryHasHistory(category.id) {
                Text("Bu kategoriya arxivlanadi. \(store.categoryUsageCount(category.id)) ta yozuvdagi nomi va summalari saqlanadi, yangi yozuvlarda ko‘rinmaydi.")
            } else {
                Text("Kategoriya ishlatilmagan va butunlay o‘chiriladi.")
            }
        }.ledgerAlert($error)
    }

    private var categoryActionTitle: String {
        guard let category = deleting else { return "" }
        let action = store.categoryHasHistory(category.id) ? "arxivlansinmi" : "o‘chirilsinmi"
        return "«\(category.name)» kategoriyasi \(action)?"
    }
}

// Format synchronously in the native input delegate so fast typing cannot be
// overwritten by a later SwiftUI onChange, and preserve the caret when spaces move.
private struct LedgerAmountField: UIViewRepresentable {
    @Binding var text: String
    let large: Bool
    let label: String
    let identifier: String
    var signed = false

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> UITextField {
        let field = UITextField()
        field.delegate = context.coordinator
        field.keyboardType = signed ? .numbersAndPunctuation : .decimalPad
        field.textAlignment = large ? .natural : .right
        field.attributedPlaceholder = NSAttributedString(string: "0", attributes: [.foregroundColor: UIColor(Palette.mutedInk)])
        field.font = UIFontMetrics(forTextStyle: large ? .largeTitle : .body)
            .scaledFont(for: .systemFont(ofSize: large ? 42 : 17, weight: large ? .semibold : .regular))
        field.adjustsFontForContentSizeCategory = true
        field.adjustsFontSizeToFitWidth = true
        field.minimumFontSize = large ? 20 : 12
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.accessibilityLabel = label
        field.accessibilityIdentifier = identifier
        return field
    }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextField, context: Context) -> CGSize? {
        guard let width = proposal.width else { return nil }
        return CGSize(width: width, height: uiView.intrinsicContentSize.height)
    }

    func updateUIView(_ field: UITextField, context: Context) {
        context.coordinator.parent = self
        field.accessibilityLabel = label
        if field.text != text { field.text = text }
    }
    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: LedgerAmountField
        init(_ parent: LedgerAmountField) { self.parent = parent }
        func textField(_ field: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
            let current = (field.text ?? "") as NSString
            guard range.location + range.length <= current.length else { return false }
            var editRange = range
            // Backspacing over an inserted space also removes the preceding digit.
            if string.isEmpty, range.length == 1, range.location > 0, current.substring(with: range) == " " {
                editRange = NSRange(location: range.location - 1, length: 2)
            }
            let proposed = current.replacingCharacters(in: editRange, with: string)
            let prefix = (proposed as NSString).substring(to: editRange.location + (string as NSString).length)
            let significantCount = prefix.filter { !$0.isWhitespace }.count
            let formatted = LedgerMoney.groupedInput(proposed, signed: parent.signed)
            field.text = formatted
            parent.text = formatted
            var offset = 0
            var significant = 0
            for character in formatted {
                if significant >= significantCount { break }
                offset += String(character).utf16.count
                if !character.isWhitespace { significant += 1 }
            }
            if let position = field.position(from: field.beginningOfDocument, offset: offset) {
                field.selectedTextRange = field.textRange(from: position, to: position)
            }
            return false
        }
    }
}

/// Opening a loan in history keeps all repayments attached to its original entry.
struct LedgerEntrySheet: View {
    @EnvironmentObject private var store: LedgerStore
    let entry: LedgerEntry?
    var body: some View {
        if let entry, let loan = store.loan(for: entry) {
            LedgerLoanDetail(loanID: loan.id)
        } else {
            LedgerEntryEditor(entry: entry)
        }
    }
}

private struct LedgerLoanDetail: View {
    @EnvironmentObject private var store: LedgerStore
    @Environment(\.dismiss) private var dismiss
    let loanID: UUID
    @State private var editing: LedgerEditorRoute?
    @State private var paying = false

    var body: some View {
        NavigationStack {
            if let loan = store.state.entries.first(where: { $0.id == loanID }) {
                let remaining = store.remaining(loan)
                let payments = store.state.entries.filter { $0.loanID == loanID }
                    .sorted { ($0.day, $0.createdAt) > ($1.day, $1.createdAt) }
                List {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Label(loan.note.isEmpty ? loan.loanTitle : loan.note, systemImage: "person.crop.circle")
                                    .font(.headline)
                                Spacer()
                                LedgerLoanStatus(state: .init(amount: loan.amount, remaining: remaining))
                            }
                            Divider().padding(.vertical, 4)
                            Text(remaining == 0 ? loan.loanTitle : (loan.kind == .expense ? "Menga qaytarilishi qolgan summa" : "Qaytarishim qolgan summa"))
                                .font(.subheadline).foregroundStyle(.secondary)
                            Text(LedgerMoney.text(Decimal(remaining == 0 ? loan.amount : remaining)) + " so‘m")
                                .font(.title.bold()).monospacedDigit().foregroundStyle(remaining == 0 ? HisobStyle.ink : HisobStyle.green)
                                .accessibilityIdentifier("hisob.loanSummaryAmount")
                        }.padding(.vertical, 6)
                    }.listRowBackground(HisobStyle.mint)
                    Section {
                        LabeledContent(loan.loanTitle, value: LedgerMoney.text(Decimal(loan.amount)) + " so‘m")
                        if remaining < loan.amount {
                            LabeledContent("Qaytarilgan", value: LedgerMoney.text(Decimal(loan.amount - remaining)) + " so‘m")
                        }
                        LabeledContent("Qarz sanasi", value: LedgerDate.label(loan.day))
                        if let due = loan.dueDay { LabeledContent("Qaytarish sanasi", value: LedgerDate.label(due)) }
                    }.listRowBackground(Palette.card)
                    if !payments.isEmpty {
                        Section("Qarz bo‘yicha to‘lovlar") {
                            ForEach(payments) { payment in
                                Button { editing = .init(entry: payment) } label: {
                                    LabeledContent(LedgerDate.label(payment.day), value: LedgerMoney.text(Decimal(payment.amount)) + " so‘m")
                                }
                            }
                        }.listRowBackground(Palette.card)
                    }
                }.groupedPageSpacing().scrollContentBackground(.hidden).background(Palette.paper)
                    .safeAreaInset(edge: .bottom) {
                        if remaining > 0 {
                            Button { paying = true } label: {
                                Label("Qarz to‘lovini kiritish", systemImage: "arrow.left.arrow.right")
                            }.buttonStyle(AppPrimaryButtonStyle()).accessibilityIdentifier("hisob.repay")
                                .padding(.horizontal, 20).padding(.vertical, 8).background(Palette.paper)
                        }
                    }
                    .formHeader("Qarz")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { LedgerCloseButton { dismiss() } }
                        ToolbarItem(placement: .confirmationAction) { FormToolbarButton("Tahrirlash") { editing = .init(entry: loan) } }
                    }
                    .sheet(isPresented: $paying) { LedgerEntryEditor(entry: nil, repaymentFor: loan) }
                    .sheet(item: $editing) { LedgerEntryEditor(entry: $0.entry) }
            } else {
                Color.clear.onAppear { dismiss() }
            }
        }.tint(HisobStyle.green)
    }
}
