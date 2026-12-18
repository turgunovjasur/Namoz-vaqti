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
    @State private var dateSectionExpanded = false
    @State private var chosenPayMonth: LedgerMonth?
    @State private var error: String?
    @State private var choosingCategory = false
    @State private var confirmDelete = false
    @State private var initialized = false
    @FocusState private var focusedField: LedgerEditorField?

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
                                    .font(.subheadline).foregroundStyle(HisobStyle.secondaryInk)
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(16)
                            .background(HisobStyle.summaryCard, in: RoundedRectangle(cornerRadius: AppRadius.card))
                    } else if entry?.isPlanned != true {
                        LedgerSegments(title: "Yozuv turi", choices: [.expense, .income], selection: $kind) { $0.title }
                            .frame(minHeight: 36)
                    }
                    LedgerAmountCard(text: $amount, focus: $focusedField,
                                     title: fixedRepayment ? "Qaytarilgan summa" : "Summa", identifier: "hisob.amount") {
                        if let availablePrincipal {
                            Button("To‘liq summa") { amount = LedgerMoney.text(Decimal(availablePrincipal)) }
                                .font(.subheadline.weight(.semibold)).frame(minHeight: AppControl.minimumHeight)
                                .accessibilityLabel("Qolgan summani to‘liq kiritish")
                                .accessibilityIdentifier("hisob.fullRepayment")
                        }
                    }
                    VStack(spacing: 8) {
                        if !fixedRepayment {
                            LedgerCategoryButton(kind: kind, categoryID: categoryID) {
                                dismissKeyboard()
                                choosingCategory = true
                            }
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
                            LedgerNoteRow(note: $note, focus: $focusedField, isLoan: isLoan)
                        }
                        if entry == nil && kind == .expense && !isLoan && !fixedRepayment {
                            expenseDateSection.ledgerFieldCard()
                        } else {
                            LedgerDateRow(title: planExpense ? "Rejadagi sana" : "Sana", symbol: "calendar", date: $date,
                                          minimum: minimumEntryDate, dismissKeyboard: dismissKeyboard).ledgerFieldCard()
                        }
                        if store.periodMode == .salary && categoryID == LedgerCategory.salaryID {
                            payMonthRow.ledgerFieldCard()
                        }
                        if isLoan && linkedLoanID == nil {
                            LedgerDateRow(title: "Qaytarish sanasi", symbol: "calendar.badge.clock", date: $dueDate,
                                          minimum: date, dismissKeyboard: dismissKeyboard).ledgerFieldCard()
                            Text("Eslatmalar yoqilgan bo‘lsa, shu kuni qolgan qarz haqida xabar olasiz.").font(.caption).foregroundStyle(HisobStyle.secondaryInk)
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
                        LedgerDateRow(title: "To‘langan sana", symbol: "calendar", date: $paymentDate, maximum: Date(),
                                      dismissKeyboard: dismissKeyboard).ledgerFieldCard()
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
            }.accessibilityIdentifier("hisob.entryScroll").scrollDismissesKeyboard(.interactively).background(HisobStyle.surface)
            .keyboardDismissBar(visible: focusedField != nil, identifier: "hisob.dismissKeyboard", dismiss: dismissKeyboard)
            .navigationDestination(isPresented: $choosingCategory) {
                LedgerCategoryPicker(kind: kind, categories: selectableCategories.filter { entry?.isPlanned != true || !$0.isLoan },
                                     categoryID: categoryID) { id in
                    categoryID = id
                    choosingCategory = false
                }
            }
            .formHeader(entry?.isPlanned == true ? "Chiqim rejasi" : repaymentFor != nil ? "Qarz to‘lovini kiritish" : entry == nil ? "Yangi yozuv" : "Yozuvni tahrirlash")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { SheetCloseButton { dismiss() } }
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
                if isLoan {
                    planExpense = false
                    dateSectionExpanded = false
                } else { linkedLoanID = nil }
            }
            .onChange(of: kind) { value in
                dismissKeyboard()
                dateSectionExpanded = false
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

    private var minimumEntryDate: Date {
        linkedLoan.flatMap { LedgerDate.date($0.day) } ?? LedgerDate.date("1900-01-01")!
    }

    private var expenseDateSection: some View {
        let dateLabel = LedgerDate.label(LedgerDate.key(date))
        let plannedDateTitle = "Rejadagi to‘lov sanasi"
        let headerTitle = planExpense && !dateSectionExpanded ? plannedDateTitle : "Sana"
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                dismissKeyboard()
                dateSectionExpanded.toggle()
            } label: {
                HStack {
                    LedgerFieldIcon(symbol: "calendar", color: HisobStyle.ink)
                    if dateSectionExpanded {
                        Text("Sana").fontWeight(.medium)
                    } else {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(headerTitle).font(.caption).foregroundStyle(HisobStyle.secondaryInk)
                            Text(dateLabel).fontWeight(.medium)
                        }
                    }
                    Spacer()
                    Image(systemName: dateSectionExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption).foregroundStyle(HisobStyle.secondaryInk)
                }.frame(minHeight: AppControl.minimumHeight).contentShape(Rectangle())
            }.buttonStyle(.plain)
                .accessibilityLabel(headerTitle).accessibilityValue(dateLabel)
                .accessibilityIdentifier("hisob.expenseDateDisclosure")
            if dateSectionExpanded {
                Divider()
                Toggle("Rejalashtirish", isOn: $planExpense)
                    .frame(minHeight: AppControl.minimumHeight)
                    .accessibilityIdentifier("hisob.plan")
                Divider()
                LedgerDateRow(title: planExpense ? plannedDateTitle : "Chiqim sanasi", symbol: nil,
                              date: $date, minimum: minimumEntryDate, dismissKeyboard: dismissKeyboard)
                    .padding(.vertical, 4)
                if planExpense && store.periodMode == .salary {
                    periodHint(for: date).padding(.bottom, 6)
                }
            }
        }
    }

    private func periodHint(for day: Date) -> some View {
        let key = LedgerDate.key(day)
        let cycle = store.payCycles.last { $0.firstDay <= key }
        let caption = store.periodMode == .calendar ? LedgerMonth(day).title : (cycle?.title ?? "Birinchi oylikdan oldin")
        return Label("Hisob davri · " + caption, systemImage: "calendar")
            .font(.footnote).foregroundStyle(HisobStyle.secondaryInk).frame(maxWidth: .infinity, alignment: .leading)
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

enum LedgerEditorField { case amount, note }

struct LedgerAmountCard<Accessory: View>: View {
    @Binding var text: String
    let focus: FocusState<LedgerEditorField?>.Binding
    let title: String
    let identifier: String
    @ViewBuilder let accessory: () -> Accessory

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title).font(.subheadline).foregroundStyle(HisobStyle.secondaryInk)
                Spacer()
                accessory()
            }
            HStack(spacing: 8) {
                LedgerAmountField(text: $text, large: true, label: "Summa, so‘m", identifier: identifier)
                    .focused(focus, equals: .amount)
                    .frame(minHeight: AppControl.minimumHeight)
                Text("so‘m").font(.headline).foregroundStyle(HisobStyle.secondaryInk)
            }
        }.padding(16).background(HisobStyle.card, in: RoundedRectangle(cornerRadius: AppRadius.card))
    }
}

struct LedgerCategoryButton: View {
    @EnvironmentObject private var store: LedgerStore
    @Environment(\.colorScheme) private var colorScheme
    let kind: LedgerKind
    let categoryID: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                LedgerFieldIcon(symbol: store.category(categoryID)?.symbol ?? "tag",
                                color: HisobStyle.categoryAccent(store.category(categoryID), in: store.state.categories,
                                                                 scheme: colorScheme, fallback: kind == .expense ? HisobStyle.expense : HisobStyle.green))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Kategoriya").font(.caption).foregroundStyle(HisobStyle.secondaryInk)
                    Text(store.category(categoryID)?.displayName ?? "Tanlang").fontWeight(.medium)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(HisobStyle.secondaryInk)
            }.frame(minHeight: AppControl.minimumHeight).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel("Kategoriya, " + (store.category(categoryID)?.displayName ?? "Tanlang"))
            .accessibilityIdentifier("hisob.categoryPicker").ledgerFieldCard()
    }
}

struct LedgerNoteRow: View {
    @Binding var note: String
    let focus: FocusState<LedgerEditorField?>.Binding
    var isLoan = false

    var body: some View {
        HStack(spacing: 10) {
            LedgerFieldIcon(symbol: "pencil", color: HisobStyle.ink)
            VStack(alignment: .leading, spacing: 2) {
                Text("Izoh").font(.caption).foregroundStyle(HisobStyle.secondaryInk).accessibilityHidden(true)
                TextField("Izoh", text: $note, prompt: Text("Izoh yozing (ixtiyoriy)").foregroundColor(HisobStyle.secondaryInk), axis: .vertical)
                    .foregroundStyle(HisobStyle.ink)
                    .keyboardType(.default)
                    .focused(focus, equals: .note)
                    .lineLimit(1...4).autocorrectionDisabled(isLoan).accessibilityLabel("Izoh")
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
            .frame(minHeight: AppControl.minimumHeight)
            .contentShape(Rectangle())
            .simultaneousGesture(TapGesture().onEnded { focus.wrappedValue = .note }).ledgerFieldCard()
    }
}

struct LedgerCategoryPicker: View {
    @EnvironmentObject private var store: LedgerStore
    @Environment(\.colorScheme) private var colorScheme
    @State private var addingCategory = false
    let kind: LedgerKind
    let categories: [LedgerCategory]
    let categoryID: String
    let select: (String) -> Void

    var body: some View {
        List {
            ForEach(categories) { category in
                let tint = HisobStyle.categoryAccent(category, in: store.state.categories, scheme: colorScheme, fallback: HisobStyle.green)
                Button {
                    select(category.id)
                } label: {
                    HStack {
                        Label {
                            Text(category.displayName).foregroundStyle(HisobStyle.ink)
                        } icon: {
                            Image(systemName: category.symbol).foregroundStyle(tint)
                        }
                        Spacer()
                        Image(systemName: category.id == categoryID ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(category.id == categoryID ? tint : HisobStyle.secondaryInk)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityLabel(category.displayName)
                    .accessibilityAddTraits(category.id == categoryID ? .isSelected : [])
                    .listRowBackground(category.id == categoryID ? HisobStyle.mint : HisobStyle.card)
            }
            Button {
                addingCategory = true
            } label: {
                Label("Kategoriya qo‘shish", systemImage: "plus.circle")
            }.foregroundStyle(HisobStyle.green).listRowBackground(HisobStyle.card)
        }.groupedPageSpacing().scrollContentBackground(.hidden).background(HisobStyle.surface)
            .menuHeader("Kategoriya")
            .sheet(isPresented: $addingCategory) {
                LedgerAddCategoryView(kind: kind) { id in
                    select(id)
                }
            }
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

extension View {
    func ledgerFieldCard() -> some View {
        padding(.horizontal, 12).padding(.vertical, 3)
            .foregroundStyle(HisobStyle.ink)
            .background(HisobStyle.card, in: RoundedRectangle(cornerRadius: AppRadius.control))
    }
}

struct LedgerDateRow: View {
    let title: String
    let symbol: String?
    @Binding var date: Date
    var minimum: Date? = nil
    var maximum: Date? = nil
    let dismissKeyboard: () -> Void
    @State private var showingCalendar = false

    var body: some View {
        Button {
            dismissKeyboard()
            showingCalendar = true
        } label: {
            HStack {
                if let symbol { LedgerFieldIcon(symbol: symbol, color: HisobStyle.ink) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.caption).foregroundStyle(HisobStyle.secondaryInk)
                    Text(LedgerDate.label(LedgerDate.key(date))).fontWeight(.medium)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(HisobStyle.secondaryInk)
            }.frame(minHeight: AppControl.minimumHeight).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel(title)
            .accessibilityValue(LedgerDate.label(LedgerDate.key(date)))
            .sheet(isPresented: $showingCalendar) {
                AppDayPicker(title: title, date: date, calendar: LedgerDate.calendar, minimum: minimum, maximum: maximum, surface: HisobStyle.surface) {
                    date = $0
                }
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
                            .strokeBorder(nameFocused ? HisobStyle.green : HisobStyle.secondaryInk.opacity(0.4), lineWidth: 1.5))
                        .listRowInsets(EdgeInsets())
                } header: {
                    Text(kind.title + " kategoriyasi")
                } footer: {
                    Text("Ko‘pi bilan 30 belgi.")
                }
                .listRowBackground(HisobStyle.card)
                LedgerCategorySection(kind: kind, title: "Mavjud kategoriyalar") { EmptyView() }
            }.scrollDismissesKeyboard(.interactively).groupedPageSpacing().scrollContentBackground(.hidden).background(HisobStyle.surface)
                .formHeader("Yangi kategoriya")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { SheetCloseButton { dismiss() } }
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
                if #available(iOS 18.0, *) {
                    LedgerVoiceSettings().listRowBackground(HisobStyle.card)
                }
                Section("Hisob davri") {
                    ForEach(LedgerPeriodMode.allCases, id: \.self) { mode in
                        Button {
                            openingFocused = false
                            periodMode = mode
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Label(mode.title, systemImage: mode == .calendar ? "calendar" : "arrow.triangle.2.circlepath")
                                    Text(mode.detail).font(.footnote).foregroundStyle(HisobStyle.secondaryInk)
                                }
                                Spacer()
                                Image(systemName: periodMode == mode ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(periodMode == mode ? HisobStyle.green : HisobStyle.secondaryInk)
                            }.frame(minHeight: AppControl.minimumHeight).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                            .accessibilityAddTraits(periodMode == mode ? .isSelected : [])
                            .accessibilityIdentifier("hisob.period." + mode.rawValue)
                    }
                }.listRowBackground(HisobStyle.card)
                Section {
                    HStack {
                        Text("Summa")
                        LedgerAmountField(text: $opening, large: false, label: "Boshlang‘ich qoldiq, so‘m", identifier: "hisob.opening", signed: true)
                            .focused($openingFocused)
                        Text("so‘m").foregroundStyle(HisobStyle.secondaryInk)
                    }
                    .appInputRow()
                    .contentShape(Rectangle())
                    .simultaneousGesture(TapGesture().onEnded { openingFocused = true })
                } header: { Text("Boshlang‘ich qoldiq") }
                  footer: {
                      Text("Hisobni boshlagan kuningizda qancha pul bor edi? Qoldiq manfiy bo‘lsa, summa oldiga minus qo‘ying.")
                  }
                  .listRowBackground(HisobStyle.card)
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
                }.listRowBackground(HisobStyle.card)
            }.groupedPageSpacing().scrollContentBackground(.hidden).background(HisobStyle.surface)
                .keyboardDismissBar(visible: openingFocused, identifier: "hisob.settings.dismissKeyboard") {
                    openingFocused = false
                    InputKeyboard.dismiss()
                }
                .formHeader("Hisob sozlamalari")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { SheetCloseButton { dismiss() } }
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
    @Environment(\.colorScheme) private var colorScheme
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
                            Label {
                                Text(category.name)
                            } icon: {
                                Image(systemName: category.symbol)
                                    .foregroundStyle(HisobStyle.categoryAccent(category, in: store.state.categories, scheme: colorScheme, fallback: HisobStyle.ink))
                            }
                            Spacer()
                            if store.defaultCategory(kind)?.id == category.id {
                                Label("Asosiy", systemImage: "star.fill").font(.caption.weight(.medium))
                                    .foregroundStyle(HisobStyle.weekend).padding(.horizontal, 7).padding(.vertical, 3)
                                    .background(HisobStyle.weekend.opacity(0.1), in: Capsule())
                            }
                            Image(systemName: "ellipsis").foregroundStyle(HisobStyle.secondaryInk)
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
        .listRowBackground(HisobStyle.card)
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
struct LedgerAmountField: UIViewRepresentable {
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
        field.textColor = UIColor(HisobStyle.ink)
        field.textAlignment = large ? .natural : .right
        field.attributedPlaceholder = NSAttributedString(string: "0", attributes: [.foregroundColor: UIColor(HisobStyle.secondaryInk)])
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
                                .font(.subheadline).foregroundStyle(HisobStyle.secondaryInk)
                            Text(LedgerMoney.text(Decimal(remaining == 0 ? loan.amount : remaining)) + " so‘m")
                                .font(.title.bold()).monospacedDigit().foregroundStyle(remaining == 0 ? HisobStyle.ink : HisobStyle.green)
                                .accessibilityIdentifier("hisob.loanSummaryAmount")
                        }.padding(.vertical, 6)
                    }.listRowBackground(HisobStyle.summaryCard)
                    Section {
                        LabeledContent(loan.loanTitle, value: LedgerMoney.text(Decimal(loan.amount)) + " so‘m")
                        if remaining < loan.amount {
                            LabeledContent("Qaytarilgan", value: LedgerMoney.text(Decimal(loan.amount - remaining)) + " so‘m")
                        }
                        LabeledContent("Qarz sanasi", value: LedgerDate.label(loan.day))
                        if let due = loan.dueDay { LabeledContent("Qaytarish sanasi", value: LedgerDate.label(due)) }
                    }.listRowBackground(HisobStyle.card)
                    if !payments.isEmpty {
                        Section("Qarz bo‘yicha to‘lovlar") {
                            ForEach(payments) { payment in
                                Button { editing = .init(entry: payment) } label: {
                                    LabeledContent(LedgerDate.label(payment.day), value: LedgerMoney.text(Decimal(payment.amount)) + " so‘m")
                                }
                            }
                        }.listRowBackground(HisobStyle.card)
                    }
                }.groupedPageSpacing().scrollContentBackground(.hidden).background(HisobStyle.surface)
                    .safeAreaInset(edge: .bottom) {
                        if remaining > 0 {
                            Button { paying = true } label: {
                                Label("Qarz to‘lovini kiritish", systemImage: "arrow.left.arrow.right")
                            }.buttonStyle(AppPrimaryButtonStyle()).accessibilityIdentifier("hisob.repay")
                                .padding(.horizontal, 20).padding(.vertical, 8).background(HisobStyle.surface)
                        }
                    }
                    .formHeader("Qarz")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { SheetCloseButton { dismiss() } }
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
