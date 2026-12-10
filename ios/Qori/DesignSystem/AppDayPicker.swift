import SwiftUI
import UIKit

/// Shared day picker. Date selection commits to the presenting form, while closing discards browsing.
struct AppDayPicker: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var calendarHeight: CGFloat = 460
    let title: String
    let date: Date
    let calendar: Calendar
    var minimum: Date? = nil
    var maximum: Date? = nil
    var marked: (Date) -> Bool = { _ in false }
    var surface = Palette.paper
    let onSelect: (Date) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                AppCalendarGrid(date: date, calendar: calendar, minimum: minimum, maximum: maximum, marked: marked) { day in
                    onSelect(day)
                    dismiss()
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(AppSpacing.pageInset)
                .onGeometryChange(for: CGFloat.self) { ceil($0.size.height) } action: { calendarHeight = $0 }
            }
            .background(surface)
            .formHeader(title, hasTrailingAction: false)
            .toolbar { SheetCloseAction { dismiss() } }
        }
        .tint(Palette.green)
        .presentationDragIndicator(.visible)
        .presentationDetents(textSize.isAccessibilitySize ? [.large] : [.height(calendarHeight + 66), .large])
    }
}

struct AppCalendarGrid: UIViewRepresentable {
    let date: Date
    let calendar: Calendar
    var minimum: Date? = nil
    var maximum: Date? = nil
    var marked: (Date) -> Bool = { _ in false }
    var onSelect: ((Date) -> Void)? = nil

    private var bounds: DateInterval {
        let first = minimum ?? calendar.date(from: DateComponents(year: 1900, month: 1, day: 1))!
        let last = maximum ?? calendar.date(from: DateComponents(year: 9999, month: 12, day: 31))!
        return DateInterval(start: calendar.startOfDay(for: first), end: calendar.dateInterval(of: .day, for: last)!.end.addingTimeInterval(-1))
    }

    private var initialDay: Date {
        min(max(calendar.startOfDay(for: date), bounds.start), bounds.end)
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UICalendarView {
        let view = UICalendarView()
        view.calendar = calendar
        view.timeZone = calendar.timeZone
        view.locale = Locale(identifier: "uz_Latn_UZ")
        view.tintColor = UIColor(Palette.green)
        view.delegate = context.coordinator
        view.availableDateRange = bounds
        let components = calendar.dateComponents([.year, .month, .day], from: initialDay)
        view.visibleDateComponents = components
        if onSelect != nil {
            let selection = UICalendarSelectionSingleDate(delegate: context.coordinator)
            view.selectionBehavior = selection
            selection.setSelected(components, animated: false)
        }
        return view
    }

    func updateUIView(_ view: UICalendarView, context: Context) {
        context.coordinator.picker = self
    }

    final class Coordinator: NSObject, UICalendarSelectionSingleDateDelegate, UICalendarViewDelegate {
        var picker: AppCalendarGrid
        init(_ picker: AppCalendarGrid) { self.picker = picker }

        func dateSelection(_ selection: UICalendarSelectionSingleDate, canSelectDate components: DateComponents?) -> Bool {
            // Also allow deselection so tapping the highlighted day confirms it.
            true
        }

        func dateSelection(_ selection: UICalendarSelectionSingleDate, didSelectDate components: DateComponents?) {
            // UIKit sends nil when the already-selected day is tapped again.
            let day = components.flatMap { picker.calendar.date(from: $0) } ?? picker.initialDay
            picker.onSelect?(day)
        }

        func calendarView(_ calendarView: UICalendarView, decorationFor components: DateComponents) -> UICalendarView.Decoration? {
            guard let day = picker.calendar.date(from: components), picker.marked(day) else { return nil }
            return .default(color: UIColor(Palette.green), size: .medium)
        }
    }
}
