import SwiftUI

extension Date {
    var startOfDay: Date { Calendar.current.startOfDay(for: self) }

    /// "Today" / "Yesterday" / "Thursday, Dec 3" / "Dec 3, 2025"
    var dayTitle: String {
        let cal = Calendar.current
        if cal.isDateInToday(self)     { return "Today" }
        if cal.isDateInYesterday(self) { return "Yesterday" }
        let thisYear = cal.isDate(self, equalTo: .now, toGranularity: .year)
        return formatted(thisYear
            ? .dateTime.weekday(.wide).month(.abbreviated).day()
            : .dateTime.month(.abbreviated).day().year())
    }
}

struct CalendarSheet: View {
    @Binding var selectedDate: Date
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Date

    init(selectedDate: Binding<Date>) {
        _selectedDate = selectedDate
        _draft = State(initialValue: selectedDate.wrappedValue)
    }

    var body: some View {
        NavigationStack {
            DatePicker("Select a day", selection: $draft, in: ...Date.now, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .tint(.green)
                .padding()
                .onChange(of: draft) { _, newValue in
                    selectedDate = newValue.startOfDay
                    dismiss()
                }
                .navigationTitle("Jump to Day")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Today") { selectedDate = Date.now.startOfDay; dismiss() }
                    }
                }
        }
    }
}
