import Foundation
import Combine

@MainActor
final class ReminderStore: ObservableObject {
    @Published private(set) var state = ReminderState()
    @Published private(set) var isAvailable = true
    @Published var error: String?
    private let file: URL

    init(directory: URL? = nil) {
        let directory = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Eslatmalar", isDirectory: true)
        file = directory.appendingPathComponent("reminders.json")
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: file.path) {
                let loaded = try JSONDecoder().decode(ReminderState.self, from: Data(contentsOf: file))
                try Self.validate(loaded)
                state = loaded
            }
        } catch { isAvailable = false; self.error = ReminderError.unavailable.localizedDescription }
    }
    static func validate(_ state: ReminderState) throws {
        guard state.version == 1, Set(state.items.map(\.id)).count == state.items.count,
              Set(state.history.map(\.id)).count == state.history.count else { throw ReminderError.unavailable }
        guard Set(state.lists.map(\.id)).count == state.lists.count else { throw ReminderError.invalid }
        for list in state.lists {
            guard !list.name.isEmpty, Set(list.products.map(\.id)).count == list.products.count,
                  list.products.allSatisfy({ !$0.name.isEmpty }) else { throw ReminderError.invalid }
        }
        let prayers = ["Bomdod", "Quyosh", "Peshin", "Asr", "Shom", "Xufton"]
        for item in state.items {
            guard item.hasValidText, (0...23).contains(item.hour), (0...59).contains(item.minute),
                  (-180...180).contains(item.offsetMinutes), prayers.contains(item.prayer),
                  (2000...2100).contains(ReminderCalendar.calendar.component(.year, from: item.startDate)),
                  item.weekdays.allSatisfy({ (1...7).contains($0) }),
                  item.repeatRule != .weekdays || !item.weekdays.isEmpty,
                  item.repeatRule != .dates || !(item.selectedDates ?? []).isEmpty,
                  (item.selectedDates ?? []).allSatisfy({ key in
                      guard let date = ReminderCalendar.date(key) else { return false }
                      return (2000...2100).contains(ReminderCalendar.calendar.component(.year, from: date))
                  }),
                  item.snoozes.allSatisfy({ ReminderCalendar.date($0.key) != nil && $0.value.timeIntervalSince1970.isFinite })
            else { throw ReminderError.invalid }
        }
    }
    private func commit(_ next: ReminderState) throws {
        guard isAvailable else { throw ReminderError.unavailable }
        try Self.validate(next)
        let data = try JSONEncoder().encode(next)
        #if os(iOS)
        try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try data.write(to: file, options: .atomic)
        #endif
        state = next; error = nil
    }
    private func perform(_ action: () throws -> Void) -> Bool {
        do { try action(); return true }
        catch { self.error = error.localizedDescription; return false }
    }
    private func upsert(_ reminder: PersonalReminder, in next: inout ReminderState) {
        var value = reminder
        value.title = value.title.trimmingCharacters(in: .whitespacesAndNewlines)
        value.note = value.note.trimmingCharacters(in: .whitespacesAndNewlines)
        if let index = next.items.firstIndex(where: { $0.id == value.id }) {
            // A changed schedule intentionally replaces pending snoozes, not completion history.
            let old = next.items[index]
            if old.startDate != value.startDate || old.hour != value.hour || old.minute != value.minute ||
                old.timeKind != value.timeKind || old.prayer != value.prayer || old.offsetMinutes != value.offsetMinutes ||
                old.repeatRule != value.repeatRule || old.weekdays != value.weekdays ||
                (value.repeatRule == .dates && old.selectedDates != value.selectedDates) { value.snoozes = [:] }
            next.items[index] = value
        } else { next.items.append(value) }
    }

    @discardableResult func save(_ value: PersonalReminder) -> Bool {
        perform {
            var next = state
            upsert(value, in: &next)
            try commit(next)
        }
    }

    func saveList(id: UUID, name: String, products: [ChecklistProduct], reminder: PersonalReminder?) -> Bool {
        perform {
            var next = state
            let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { throw ReminderError.invalid }
            let existing = next.checklist(id)?.products ?? []
            let checked = Dictionary(uniqueKeysWithValues: existing.map { ($0.id, $0.isChecked) })
            let cleaned = products.compactMap { product -> ChecklistProduct? in
                let title = product.name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !title.isEmpty else { return nil }
                return ChecklistProduct(id: product.id, name: title, isChecked: checked[product.id] ?? product.isChecked)
            }
            let list = ReminderChecklist(id: id, name: name, products: cleaned)
            if let index = next.lists.firstIndex(where: { $0.id == id }) {
                next.lists[index] = list
            } else {
                next.lists.append(list)
            }
            if var reminder {
                reminder.id = id
                reminder.title = name
                upsert(reminder, in: &next)
            } else {
                next.items.removeAll { $0.id == id }
            }
            try commit(next)
        }
    }

    func updateProducts(in id: UUID, _ change: (inout [ChecklistProduct]) -> Void) -> Bool {
        perform {
            var next = state
            guard let index = next.lists.firstIndex(where: { $0.id == id }) else { throw ReminderError.missing }
            change(&next.lists[index].products)
            try commit(next)
        }
    }

    func deleteList(_ id: UUID) -> Bool {
        perform {
            var next = state
            next.lists.removeAll { $0.id == id }
            next.items.removeAll { $0.id == id }
            try commit(next)
        }
    }
    @discardableResult func delete(_ id: UUID) -> Bool {
        perform {
            guard state.items.contains(where: { $0.id == id }) else { throw ReminderError.missing }
            var next = state; next.items.removeAll { $0.id == id }; try commit(next)
        }
    }
    @discardableResult func settings(notifications: Bool, sound: Bool) -> Bool {
        perform {
            var next = state; next.notificationsEnabled = notifications; next.soundEnabled = sound
            try commit(next)
        }
    }
}
