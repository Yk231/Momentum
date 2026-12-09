import SwiftUI
import SwiftData
import Charts

/// Pushed from the Home body-weight card (no NavigationStack of its own).
struct WeightHistoryScreen: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \WeightEntry.date, order: .reverse) private var entries: [WeightEntry]
    @AppStorage("weightUnit") private var unit: WeightUnit = .lb
    @State private var showingAdd = false

    var body: some View {
        List {
            if entries.count >= 2 {
                Section("Trend") {
                    WeightChart(entries: entries, unit: unit)
                        .frame(height: 220)
                        .padding(.vertical, 8)
                }
            }

            Section("Weigh-ins") {
                if entries.isEmpty {
                    ContentUnavailableView("No weigh-ins yet", systemImage: "scalemass",
                                           description: Text("Tap + to log your first one."))
                }
                ForEach(entries) { entry in
                    HStack {
                        Text(entry.date, format: .dateTime.month(.abbreviated).day().year())
                        Spacer()
                        Text("\(unit.fromKg(entry.weightKg), format: .number.precision(.fractionLength(1))) \(unit.rawValue)")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
                .onDelete { offsets in
                    for index in offsets { context.delete(entries[index]) }
                }
            }
        }
        .navigationTitle("Body weight")
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Unit", selection: $unit) {
                    ForEach(WeightUnit.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .fixedSize()
            }
            ToolbarItem(placement: .primaryAction) {
                Button { showingAdd = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Log weight")
            }
        }
        .sheet(isPresented: $showingAdd) {
            AddWeightSheet()
        }
    }
}

struct WeightChart: View {
    let entries: [WeightEntry]
    let unit: WeightUnit

    var body: some View {
        Chart(entries.sorted { $0.date < $1.date }) { entry in
            LineMark(x: .value("Date", entry.date, unit: .day),
                     y: .value("Weight", unit.fromKg(entry.weightKg)))
                .interpolationMethod(.catmullRom)
            PointMark(x: .value("Date", entry.date, unit: .day),
                      y: .value("Weight", unit.fromKg(entry.weightKg)))
                .symbolSize(30)
        }
        .foregroundStyle(.green)
        .chartYScale(domain: .automatic(includesZero: false))
        .chartYAxisLabel(unit.rawValue)
    }
}

struct AddWeightSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage("weightUnit") private var unit: WeightUnit = .lb
    
    @State private var weight: Double?
    @State private var date: Date
    
    @Query private var entries: [WeightEntry]
    private var existingEntry: WeightEntry? {
        entries.first { Calendar.current.isDate($0.date, inSameDayAs: date) }
    }
    
    private var dateTitle: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInYesterday(date) { return "Yesterday" }
        return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }
    
    private func shiftDay(by days: Int) {
        guard let newDate = Calendar.current.date(byAdding: .day, value: days, to: date) else { return }
        date = newDate
    }
    
    init(date: Date = .now) {
        _date = State(initialValue: min(date, .now))
    }
    
    private var isValid: Bool {
        guard let weight else { return false }
        return weight > 0 && weight < 1000
    }
    
    var body: some View {
        NavigationStack {
            Form {
                TextField("Weight (\(unit.rawValue))", value: $weight, format: .number)
                    .keyboardType(.decimalPad)
                HStack {
                    Text("Date")
                    Spacer()
                    Button { shiftDay(by: -1) } label: {
                        Image(systemName: "chevron.left")
                    }
                    .accessibilityLabel("Previous day")
                    
                    Text(dateTitle)
                        .monospacedDigit()
                        .frame(minWidth: 100)
                    
                    Button { shiftDay(by: 1) } label: {
                        Image(systemName: "chevron.right")
                    }
                    .disabled(Calendar.current.isDateInToday(date))
                    .accessibilityLabel("Next day")
                }
                .buttonStyle(.borderless)
            }
            .navigationTitle(existingEntry == nil ? "Log Weight" : "Update Weight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).disabled(!isValid) }
            }
            .onChange(of: date, initial: true) {
                if let existingEntry {
                    weight = (unit.fromKg(existingEntry.weightKg) * 10).rounded() / 10
                } else {
                    weight = nil
                }
            }
        }
        .presentationDetents([.medium])
    }
    
    private func save() {
        guard let weight, isValid else { return }
        let kg = unit.toKg(weight)
        
        if let existingEntry {
            existingEntry.weightKg = kg
        } else {
            let entryDate = Calendar.current.isDateInToday(date)
            ? Date.now
            : Calendar.current.startOfDay(for: date).addingTimeInterval(8 * 3600)
            context.insert(WeightEntry(date: entryDate, weightKg: kg))
        }
        dismiss()
    }
}
