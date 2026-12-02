import Foundation
@main struct MenuQueueChecks {
    static func main() throws {
        let off = Date(timeIntervalSince1970: 1700000000)
        let book = AdviceBook(id: "b", title: "Kitob", author: "", translator: "", description: "", pdf: "b.pdf", corpus: "b.json")
        let advice = SavedAdvice(book: book, passage: .init(id: "p", text: "Matn", pageStart: 1, pageEnd: 1, reference: "1"))
        var queue = AdviceQueue()
        queue.items = [AdviceDelivery(advice: advice, dueAt: off.addingTimeInterval(-60), number: 1),
                       AdviceDelivery(advice: advice, dueAt: off.addingTimeInterval(60), number: 2)]
        queue.usedPassageIDs = [advice.id]
        queue.suspend(at: off)
        precondition(queue.items.count == 1 && queue.items[0].activatedAt != nil)
        let resumed = off.addingTimeInterval(7 * 86400)
        queue.resume(at: resumed, preferences: AdvicePreferences())
        precondition(queue.nextDueAt! > resumed)
        precondition(queue.items.count == 1, "Keep delivered history; don't release missed reminders")
        print("PASS: suspended future queue, preserved history, future-only resumption after long disable")
    }
}
